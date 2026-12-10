import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("DesktopCoordinatorRecoveryTests")
struct DesktopCoordinatorRecoveryTests {
    @Test("An interrupted collapse is conservatively rolled back from its journal")
    func interruptedCollapseRollsBack() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let journal = OperationJournal(
            snapshotID: fixture.snapshot.id,
            kind: .collapse,
            itemProgress: [
                ItemMutationProgress(itemID: fixture.snapshot.items[0].id, markerWritten: true, hiddenChanged: true),
                ItemMutationProgress(itemID: fixture.snapshot.items[1].id, markerWritten: true, hiddenChanged: false)
            ],
            startedAt: Date()
        )
        let markerController = FakeManagedMarkerController(
            recorder: recorder,
            markersByURL: markerMap(for: fixture)
        )
        let store = FakeStateStore(
            recorder: recorder,
            stableState: .expanded,
            snapshot: fixture.snapshot,
            journal: journal
        )
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["One.txt"]
            ),
            markerController: markerController,
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory
        )

        try await coordinator.recoverIfNeeded()

        #expect(await coordinator.currentState() == .expanded)
        #expect(await store.persistedState() == .expanded)
        let calls = await recorder.values()
        #expect(Array(calls.suffix(5)) == [
            "marker:remove:Two.txt",
            "hidden:false:One.txt",
            "marker:remove:One.txt",
            "state:expanded",
            "journal:clear"
        ])
    }

    @Test("Recovery uses the valid backup when the primary snapshot is corrupt")
    func corruptPrimaryUsesBackup() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let stateDirectory = fixture.directory.appending(path: "State", directoryHint: .isDirectory)
        let store = FileStateStore(directoryURL: stateDirectory)
        try await store.saveSnapshot(fixture.snapshot)
        let replacement = LayoutSnapshot(version: 1, id: UUID(), createdAt: Date(), displays: [], items: [])
        try await store.saveSnapshot(replacement)
        try Data("corrupt".utf8).write(to: stateDirectory.appending(path: "snapshot.json"))
        try await store.saveJournal(
            OperationJournal(
                snapshotID: fixture.snapshot.id,
                kind: .collapse,
                itemProgress: [
                    ItemMutationProgress(
                        itemID: fixture.snapshot.items[0].id,
                        markerWritten: true,
                        hiddenChanged: true
                    )
                ],
                startedAt: Date()
            )
        )
        let recorder = CallRecorder()
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["One.txt"]
            ),
            markerController: FakeManagedMarkerController(
                recorder: recorder,
                markersByURL: markerMap(for: fixture)
            ),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory
        )

        try await coordinator.recoverIfNeeded()

        #expect(await coordinator.currentState() == .expanded)
        #expect((try await store.loadJournal()) == nil)
        #expect((try await store.loadStableState()) == .expanded)
    }

    @Test("When both snapshots are corrupt, managed markers still make every item visible")
    func corruptSnapshotsFallBackToManagedMarkers() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let stateDirectory = fixture.directory.appending(path: "BrokenState", directoryHint: .isDirectory)
        let store = FileStateStore(directoryURL: stateDirectory)
        try await store.saveSnapshot(fixture.snapshot)
        try await store.saveSnapshot(
            LayoutSnapshot(version: 1, id: UUID(), createdAt: Date(), displays: [], items: [])
        )
        try Data("bad-primary".utf8).write(to: stateDirectory.appending(path: "snapshot.json"))
        try Data("bad-backup".utf8).write(to: stateDirectory.appending(path: "snapshot.backup.json"))
        try await store.saveJournal(
            OperationJournal(
                snapshotID: fixture.snapshot.id,
                kind: .collapse,
                itemProgress: [],
                startedAt: Date()
            )
        )
        let recorder = CallRecorder()
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["One.txt", "Two.txt"]
            ),
            markerController: FakeManagedMarkerController(
                recorder: recorder,
                markersByURL: markerMap(for: fixture)
            ),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory
        )

        try await coordinator.recoverIfNeeded()

        let calls = await recorder.values()
        #expect(calls.contains("hidden:false:One.txt"))
        #expect(calls.contains("hidden:false:Two.txt"))
        #expect(calls.contains("marker:remove:One.txt"))
        #expect(calls.contains("marker:remove:Two.txt"))
        #expect(await coordinator.currentState() == .recoveryRequired)
        #expect((try await store.loadJournal()) == nil)
        #expect((try await store.loadStableState()) == .recoveryRequired)
    }

    private func makeFixture() throws -> (directory: URL, urls: [URL], snapshot: LayoutSnapshot) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Recovery-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let urls = ["One.txt", "Two.txt"].map { directory.appending(path: $0) }
        for url in urls { try Data(url.lastPathComponent.utf8).write(to: url) }
        let snapshotID = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
        let items = try urls.enumerated().map { index, url in
            DesktopItemRecord(
                id: UUID(uuid: (UInt8(index + 1), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)),
                originalPath: url.path,
                bookmarkData: try url.bookmarkData(options: [.withSecurityScope]),
                displayUUID: "primary",
                x: 0,
                y: 0,
                originallyHidden: false
            )
        }
        return (directory, urls, LayoutSnapshot(version: 1, id: snapshotID, createdAt: Date(), displays: [], items: items))
    }

    private func markerMap(
        for fixture: (directory: URL, urls: [URL], snapshot: LayoutSnapshot)
    ) -> [URL: ManagedMarker] {
        Dictionary(uniqueKeysWithValues: zip(fixture.urls, fixture.snapshot.items).map { url, item in
            (url, ManagedMarker(snapshotID: fixture.snapshot.id, itemID: item.id))
        })
    }
}
