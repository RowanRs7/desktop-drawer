import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("HiddenAttributeControllerTests")
struct HiddenAttributeControllerTests {
    @Test("The hidden attribute can be set and restored without affecting siblings")
    func hiddenAttributeRoundTripIsScopedToOneItem() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appending(path: "target.txt")
        let sibling = directory.appending(path: "sibling.txt")
        try Data("target".utf8).write(to: target)
        try Data("sibling".utf8).write(to: sibling)
        let controller = LiveHiddenAttributeController()

        try await controller.setHidden(true, for: target)
        #expect(FileManager.default.fileExists(atPath: target.path))
        #expect(try await controller.isHidden(target))
        #expect(try await !controller.isHidden(sibling))

        try await controller.setHidden(false, for: target)
        #expect(try await !controller.isHidden(target))
        #expect(try Data(contentsOf: sibling) == Data("sibling".utf8))
    }

    @Test("Reading a missing item reports an error")
    func missingItemThrows() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appending(path: "missing.txt")
        let controller = LiveHiddenAttributeController()

        do {
            _ = try await controller.isHidden(missing)
            Issue.record("Expected a missing item to throw")
        } catch {
            #expect(error is POSIXError)
        }
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Hidden-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
