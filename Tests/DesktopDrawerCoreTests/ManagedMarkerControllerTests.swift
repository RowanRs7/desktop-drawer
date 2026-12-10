import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("ManagedMarkerControllerTests")
struct ManagedMarkerControllerTests {
    @Test("A marker round-trips and removal never changes file contents")
    func markerLifecyclePreservesFileBytes() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "document.txt")
        let originalData = Data("important contents".utf8)
        try originalData.write(to: file)
        let marker = makeMarker(snapshot: 1, item: 2)
        let controller = LiveManagedMarkerController()

        #expect(try await controller.marker(for: file) == nil)
        try await controller.writeMarker(marker, for: file)
        #expect(try await controller.marker(for: file) == marker)
        #expect(try Data(contentsOf: file) == originalData)

        try await controller.removeMarker(for: file)
        #expect(try await controller.marker(for: file) == nil)
        #expect(try Data(contentsOf: file) == originalData)
    }

    @Test("Discovery returns marked hidden items and ignores unmarked hidden items")
    func discoversOnlyManagedHiddenItems() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let managed = directory.appending(path: "managed.txt")
        let unrelated = directory.appending(path: "unrelated.txt")
        try Data("managed".utf8).write(to: managed)
        try Data("unrelated".utf8).write(to: unrelated)
        let marker = makeMarker(snapshot: 3, item: 4)
        let markerController = LiveManagedMarkerController()
        let hiddenController = LiveHiddenAttributeController()
        try await markerController.writeMarker(marker, for: managed)
        try await hiddenController.setHidden(true, for: managed)
        try await hiddenController.setHidden(true, for: unrelated)

        let items = try await markerController.managedItems(in: directory)

        #expect(items.count == 1)
        #expect(items.first?.0.resolvingSymlinksInPath() == managed.resolvingSymlinksInPath())
        #expect(items.first?.1 == marker)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Marker-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeMarker(snapshot: UInt8, item: UInt8) -> ManagedMarker {
        ManagedMarker(
            snapshotID: UUID(uuid: (snapshot, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
            itemID: UUID(uuid: (item, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
        )
    }
}
