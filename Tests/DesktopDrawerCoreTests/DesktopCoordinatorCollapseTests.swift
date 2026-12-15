import CoreGraphics
import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("DesktopCoordinatorCollapseTests")
struct DesktopCoordinatorCollapseTests {
    @Test("Read-only files are included in the same collapse as writable files")
    func includesReadOnlyFile() async throws {
        let fixture = try makeFixture(names: ["One.txt", "Two.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: fixture.urls[0].path)
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder)
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: fixture.candidates, recorder: recorder),
            hiddenController: FakeHiddenAttributeController(recorder: recorder),
            markerController: FakeManagedMarkerController(recorder: recorder),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory
        )
        try await coordinator.collapse()
        let calls = await recorder.values()
        #expect(await coordinator.currentState() == .collapsed)
        #expect(calls.contains("marker:write:One.txt"))
        #expect(calls.contains("hidden:true:One.txt"))
        #expect(calls.contains("hidden:true:Two.txt"))
    }

    @Test("Collapse persists each phase before advancing")
    func collapseOrder() async throws {
        let fixture = try makeFixture(names: ["One.txt", "Two.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder)
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: fixture.candidates, recorder: recorder),
            hiddenController: FakeHiddenAttributeController(recorder: recorder),
            markerController: FakeManagedMarkerController(recorder: recorder),
            store: store,
            positionProvider: FakePositionProvider(
                positions: ["One.txt": CGPoint(x: 10, y: 20), "Two.txt": CGPoint(x: 30, y: 40)],
                recorder: recorder
            ),
            desktopURL: fixture.directory
        )

        try await coordinator.collapse()

        #expect(await coordinator.currentState() == .collapsed)
        #expect(await store.persistedState() == .collapsed)
        #expect(await recorder.values() == [
            "scan",
            "capture:One.txt",
            "capture:Two.txt",
            "snapshot:save",
            "journal:collapse:0:false",
            "marker:write:One.txt",
            "journal:collapse:1:false",
            "hidden:true:One.txt",
            "journal:collapse:1:true",
            "marker:write:Two.txt",
            "journal:collapse:2:false",
            "hidden:true:Two.txt",
            "journal:collapse:2:true",
            "state:collapsed",
            "journal:clear"
        ])
    }

    @Test("A failure on the second item rolls back completed phases in reverse")
    func collapseFailureRollsBack() async throws {
        let fixture = try makeFixture(names: ["One.txt", "Two.txt"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder)
        let coordinator = DesktopCoordinator(
            scanner: FakeDesktopScanner(candidates: fixture.candidates, recorder: recorder),
            hiddenController: FakeHiddenAttributeController(recorder: recorder, failWhenHidingName: "Two.txt"),
            markerController: FakeManagedMarkerController(recorder: recorder),
            store: store,
            positionProvider: FakePositionProvider(positions: [:], recorder: recorder),
            desktopURL: fixture.directory
        )

        do {
            try await coordinator.collapse()
            Issue.record("Expected collapse to fail")
        } catch let error as CoordinatorError {
            #expect(error == .collapseRolledBack(failedPath: fixture.urls[1].path))
        }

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

    private func makeFixture(names: [String]) throws -> (directory: URL, urls: [URL], candidates: [DesktopCandidate]) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Coordinator-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let urls = try names.map { name -> URL in
            let url = directory.appending(path: name)
            try Data(name.utf8).write(to: url)
            return url
        }
        let candidates = try urls.enumerated().map { index, url in
            DesktopCandidate(
                id: UUID(uuid: (UInt8(index + 1), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
                url: url,
                bookmarkData: try url.bookmarkData(options: [.withSecurityScope]),
                isDirectory: false
            )
        }
        return (directory, urls, candidates)
    }
}
