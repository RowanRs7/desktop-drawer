import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("LiveDesktopScannerTests")
struct LiveDesktopScannerTests {
    @Test("Read-only desktop files do not prevent scanning")
    func scansReadOnlyFile() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "ReadOnly.zip")
        try Data("fixture".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let candidates = try await LiveDesktopScanner(desktopURL: directory).scanVisibleItems()
        #expect(candidates.count == 1)
        var stale = false
        let resolved = try URL(resolvingBookmarkData: #require(candidates.first).bookmarkData,
                               options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &stale)
        #expect(resolved.standardizedFileURL == file.standardizedFileURL)
    }

    @Test("Scanning returns only visible files and folders in stable name order")
    func scansOnlyVisibleOrdinaryItems() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let visibleFile = directory.appending(path: "visible.txt")
        let visibleFolder = directory.appending(path: "Folder", directoryHint: .isDirectory)
        let dotStore = directory.appending(path: ".DS_Store")
        let hiddenFile = directory.appending(path: "hidden.txt")
        try Data("visible".utf8).write(to: visibleFile)
        try FileManager.default.createDirectory(at: visibleFolder, withIntermediateDirectories: false)
        try Data("metadata".utf8).write(to: dotStore)
        try Data("hidden".utf8).write(to: hiddenFile)
        try await LiveHiddenAttributeController().setHidden(true, for: hiddenFile)

        let candidates = try await LiveDesktopScanner(desktopURL: directory).scanVisibleItems()

        #expect(candidates.map(\.url.lastPathComponent) == ["Folder", "visible.txt"])
        #expect(candidates.map(\.isDirectory) == [true, false])
        #expect(candidates.allSatisfy { !$0.bookmarkData.isEmpty })
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Scanner-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

}
