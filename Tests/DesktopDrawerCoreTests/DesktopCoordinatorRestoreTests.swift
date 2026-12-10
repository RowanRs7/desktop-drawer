import CoreGraphics
import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("DesktopCoordinatorRestoreTests")
struct DesktopCoordinatorRestoreTests {
    @Test("Restore resolves bookmarks, reveals items, restores positions, and removes markers")
    @MainActor
    func restoresInSafeOrder() async throws {
        let fixture = try makeFixture(names: ["One.txt", "Two.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let markers = markerMap(for: fixture)
        let presentation = RevealProbe()
        let store = FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: fixture.snapshot)
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["One.txt", "Two.txt"]
            ),
            markerController: FakeManagedMarkerController(recorder: recorder, markersByURL: markers),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory,
            initialState: .collapsed,
            presentation: presentation
        )

        try await coordinator.restore()

        #expect(await coordinator.currentState() == .expanded)
        #expect(presentation.positions == [CGPoint(x: 10, y: 20), CGPoint(x: 30, y: 40)])
        #expect(presentation.finished)
        #expect(await store.persistedState() == .expanded)
        let calls = await recorder.values()
        #expect(calls.first == "journal:restore:0:false")
        #expect(calls.contains("hidden:false:One.txt"))
        #expect(calls.contains("restorePosition:One.txt"))
        #expect(calls.contains("marker:remove:One.txt"))
        #expect(calls.firstIndex(of: "hidden:false:One.txt")! < calls.firstIndex(of: "restorePosition:One.txt")!)
        #expect(calls.firstIndex(of: "hidden:false:Two.txt")! < calls.firstIndex(of: "restorePosition:One.txt")!)
        #expect(calls.firstIndex(of: "restorePosition:One.txt")! < calls.firstIndex(of: "marker:remove:One.txt")!)
    }

    @Test("Missing items are skipped and a pre-existing hidden item stays hidden")
    func skipsMissingAndPreservesOriginallyHidden() async throws {
        let fixture = try makeFixture(names: ["Missing.txt", "Private.txt"], originallyHiddenNames: ["Private.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try FileManager.default.removeItem(at: fixture.urls[0])
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: fixture.snapshot)
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["Private.txt"]
            ),
            markerController: FakeManagedMarkerController(
                recorder: recorder,
                markersByURL: markerMap(for: fixture)
            ),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory,
            initialState: .collapsed
        )

        try await coordinator.restore()

        let calls = await recorder.values()
        #expect(!calls.contains("hidden:false:Private.txt"))
        #expect(calls.contains("marker:remove:Private.txt"))
        #expect(await coordinator.currentState() == .expanded)
    }

    @Test("One failed item does not prevent later items from restoring")
    func continuesAfterFailure() async throws {
        let fixture = try makeFixture(names: ["Broken.txt", "Healthy.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: fixture.snapshot)
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                failWhenUnhidingName: "Broken.txt",
                initiallyHiddenNames: ["Broken.txt", "Healthy.txt"]
            ),
            markerController: FakeManagedMarkerController(
                recorder: recorder,
                markersByURL: markerMap(for: fixture)
            ),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory,
            initialState: .collapsed
        )

        do {
            try await coordinator.restore()
            Issue.record("Expected an incomplete restore")
        } catch let error as CoordinatorError {
            #expect(error == .restoreIncomplete(failedPaths: [fixture.urls[0].path]))
        }

        let calls = await recorder.values()
        #expect(calls.contains("hidden:false:Healthy.txt"))
        #expect(calls.contains("restorePosition:Healthy.txt"))
        #expect(calls.contains("marker:remove:Healthy.txt"))
        #expect(await coordinator.currentState() == .recoveryRequired)
    }

    @Test("A foreign marker is never used to reveal an item")
    func rejectsMismatchedMarker() async throws {
        let fixture = try makeFixture(names: ["Foreign.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let wrongMarker = ManagedMarker(snapshotID: UUID(), itemID: UUID())
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["Foreign.txt"]
            ),
            markerController: FakeManagedMarkerController(
                recorder: recorder,
                markersByURL: [fixture.urls[0]: wrongMarker]
            ),
            store: FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: fixture.snapshot),
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory,
            initialState: .collapsed
        )

        do {
            try await coordinator.restore()
            Issue.record("Expected a mismatched marker to require recovery")
        } catch let error as CoordinatorError {
            #expect(error == .restoreIncomplete(failedPaths: [fixture.urls[0].path]))
        }

        let calls = await recorder.values()
        #expect(!calls.contains("hidden:false:Foreign.txt"))
        #expect(!calls.contains("marker:remove:Foreign.txt"))
    }

    @Test("Restore maps a saved position into the current display geometry")
    func mapsPositionForChangedDisplay() async throws {
        let base = try makeFixture(names: ["Scaled.txt"])
        defer { try? FileManager.default.removeItem(at: base.directory) }
        let oldDisplay = DisplayRecord(
            uuid: "main",
            frame: RectRecord(x: 0, y: 0, width: 1000, height: 800),
            visibleFrame: RectRecord(x: 0, y: 0, width: 1000, height: 800),
            scaleFactor: 1
        )
        let item = DesktopItemRecord(
            id: base.snapshot.items[0].id,
            originalPath: base.snapshot.items[0].originalPath,
            bookmarkData: base.snapshot.items[0].bookmarkData,
            displayUUID: "main",
            x: 250,
            y: 200,
            originallyHidden: false
        )
        let snapshot = LayoutSnapshot(
            version: 1,
            id: base.snapshot.id,
            createdAt: base.snapshot.createdAt,
            displays: [oldDisplay],
            items: [item]
        )
        let currentDisplay = DisplayRecord(
            uuid: "main",
            frame: RectRecord(x: 0, y: 0, width: 2000, height: 1600),
            visibleFrame: RectRecord(x: 0, y: 0, width: 2000, height: 1600),
            scaleFactor: 2
        )
        let recorder = CallRecorder()
        let positions = RecordingPositionProvider()
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: [], recorder: recorder),
            hiddenController: FakeHiddenAttributeController(
                recorder: recorder,
                initiallyHiddenNames: ["Scaled.txt"]
            ),
            markerController: FakeManagedMarkerController(
                recorder: recorder,
                markersByURL: [base.urls[0]: ManagedMarker(snapshotID: snapshot.id, itemID: item.id)]
            ),
            store: FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: snapshot),
            positionProvider: positions,
            desktopURL: base.directory,
            topologyProvider: StaticTopologyProvider(
                topology: DisplayTopology(displays: [currentDisplay], primaryDisplayUUID: "main")
            ),
            initialState: .collapsed
        )

        try await coordinator.restore()

        #expect(await positions.restoredPosition() == CGPoint(x: 500, y: 400))
    }

    private func makeFixture(
        names: [String],
        originallyHiddenNames: Set<String> = []
    ) throws -> (directory: URL, urls: [URL], snapshot: LayoutSnapshot) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Restore-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let urls = try names.map { name -> URL in
            let url = directory.appending(path: name)
            try Data(name.utf8).write(to: url)
            return url
        }
        let snapshotID = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
        let items = try urls.enumerated().map { index, url in
            DesktopItemRecord(
                id: UUID(uuid: (UInt8(index + 1), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
                originalPath: url.path,
                bookmarkData: try url.bookmarkData(options: [.withSecurityScope]),
                displayUUID: "primary",
                x: Double(index * 20 + 10),
                y: Double(index * 20 + 20),
                originallyHidden: originallyHiddenNames.contains(url.lastPathComponent)
            )
        }
        return (
            directory,
            urls,
            LayoutSnapshot(version: 1, id: snapshotID, createdAt: Date(), displays: [], items: items)
        )
    }

    private func markerMap(
        for fixture: (directory: URL, urls: [URL], snapshot: LayoutSnapshot)
    ) -> [URL: ManagedMarker] {
        Dictionary(uniqueKeysWithValues: zip(fixture.urls, fixture.snapshot.items).map { url, item in
            (url, ManagedMarker(snapshotID: fixture.snapshot.id, itemID: item.id))
        })
    }
}

@MainActor
private final class RevealProbe: DesktopRevealPresenting {
    var positions: [CGPoint] = []
    var finished = false

    func prepare(at positions: [CGPoint]) -> Bool {
        self.positions = positions
        return true
    }

    func finish() async { finished = true }
}

private struct StaticTopologyProvider: DisplayTopologyProviding {
    let topology: DisplayTopology

    func currentTopology() async -> DisplayTopology {
        topology
    }
}

private actor RecordingPositionProvider: DesktopPositionProviding {
    private var position: CGPoint?

    func capturePosition(itemName: String) async throws -> CGPoint {
        .zero
    }

    func restorePosition(itemName: String, position: CGPoint) async throws {
        self.position = position
    }

    func restoredPosition() -> CGPoint? {
        position
    }
}
