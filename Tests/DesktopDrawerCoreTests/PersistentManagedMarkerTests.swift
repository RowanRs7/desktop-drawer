import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("PersistentManagedMarkerTests")
struct PersistentManagedMarkerTests {
    @Test("Read-only file marker survives restart and rename, without changing permissions")
    func readOnlyMarker() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("ReadOnly.zip")
        try Data("original".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let database = root.appendingPathComponent("Markers")
        let expected = ManagedMarker(snapshotID: UUID(), itemID: UUID())
        try await PersistentManagedMarkerController(directoryURL: database).writeMarker(expected, for: file)
        let renamed = root.appendingPathComponent("Renamed.zip")
        try FileManager.default.moveItem(at: file, to: renamed)
        let reopened = PersistentManagedMarkerController(directoryURL: database)
        #expect(try await reopened.marker(for: renamed) == expected)
        #expect(try await reopened.managedItems(in: root).contains {
            $0.0.resolvingSymlinksInPath().path == renamed.resolvingSymlinksInPath().path && $0.1 == expected
        })
        try await reopened.removeMarker(for: renamed)
        #expect(try await reopened.marker(for: renamed) == nil)
        #expect(try FileManager.default.attributesOfItem(atPath: renamed.path)[.posixPermissions] as? Int == 0o444)
        #expect(try Data(contentsOf: renamed) == Data("original".utf8))
    }

    @Test("A new file at the original path never inherits a read-only marker")
    func replacementHasNoMarker() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("ReadOnly.zip")
        try Data([1]).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let controller = PersistentManagedMarkerController(directoryURL: root.appendingPathComponent("Markers"))
        try await controller.writeMarker(.init(snapshotID: UUID(), itemID: UUID()), for: file)
        // Keep the original alive to also prove matching is not path-based.
        let old = root.appendingPathComponent("Old.zip")
        try FileManager.default.moveItem(at: file, to: old)
        try Data([2]).write(to: file)
        #expect(try await controller.marker(for: file) == nil)
        #expect(try await controller.marker(for: old) != nil)
    }

    @Test("Read-only file and folder collapse, restart and restore with live markers and flags")
    func readOnlyRoundTrip() async throws {
        let root = try makeRoot()
        let desktop = root.appendingPathComponent("Desktop")
        let support = root.appendingPathComponent("Support")
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        let file = desktop.appendingPathComponent("ReadOnly.zip")
        let folder = desktop.appendingPathComponent("ReadOnlyFolder")
        try Data("contents".utf8).write(to: file)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: root)
        }
        func coordinator() -> DesktopCoordinator {
            DesktopCoordinator(scanner: LiveDesktopScanner(desktopURL: desktop),
                hiddenController: LiveHiddenAttributeController(),
                markerController: PersistentManagedMarkerController(directoryURL: support.appendingPathComponent("Markers")),
                store: FileStateStore(directoryURL: support),
                positionProvider: FakePositionProvider(positions: [:], recorder: CallRecorder()),
                desktopURL: desktop)
        }
        try await coordinator().collapse()
        let flags = LiveHiddenAttributeController()
        #expect(try await flags.isHidden(file))
        #expect(try await flags.isHidden(folder))
        let reopened = coordinator()
        try await reopened.recoverIfNeeded()
        #expect(await reopened.currentState() == .collapsed)
        try await reopened.restore()
        #expect(try await !flags.isHidden(file))
        #expect(try await !flags.isHidden(folder))
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o444)
        #expect(try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int == 0o555)
        #expect(try Data(contentsOf: file) == Data("contents".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: support.appendingPathComponent("Markers").path).isEmpty)
    }

    @Test("Recovery can discover hidden read-only items without a layout snapshot")
    func sidecarRecovery() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let desktop = root.appendingPathComponent("Desktop")
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        let file = desktop.appendingPathComponent("ReadOnly.zip")
        try Data([1]).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let support = root.appendingPathComponent("Support")
        let markers = PersistentManagedMarkerController(directoryURL: support.appendingPathComponent("Markers"))
        let snapshot = UUID()
        try await markers.writeMarker(.init(snapshotID: snapshot, itemID: UUID()), for: file)
        try await LiveHiddenAttributeController().setHidden(true, for: file)
        let store = FileStateStore(directoryURL: support)
        try await store.saveJournal(.init(snapshotID: snapshot, kind: .collapse, itemProgress: [], startedAt: Date()))
        let coordinator = DesktopCoordinator(scanner: LiveDesktopScanner(desktopURL: desktop),
            hiddenController: LiveHiddenAttributeController(),
            markerController: PersistentManagedMarkerController(directoryURL: support.appendingPathComponent("Markers")),
            store: store, positionProvider: FakePositionProvider(positions: [:], recorder: CallRecorder()), desktopURL: desktop)
        try await coordinator.recoverIfNeeded()
        #expect(try await !LiveHiddenAttributeController().isHidden(file))
        #expect(try await markers.marker(for: file) == nil)
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DesktopDrawer-Markers-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }
}
