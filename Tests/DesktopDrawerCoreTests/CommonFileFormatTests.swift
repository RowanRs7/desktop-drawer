import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("CommonFileFormatTests")
struct CommonFileFormatTests {
    // Desktop management acts on file identity and metadata, never decodes content
    // or uses an extension allowlist. Exercise the whole lifecycle for each name.
    static let names = [
        "video.mp4", "视频 新文件.MP4", "video.mov", "video.mkv", "video.avi",
        "video.webm", "video.m4v", "video.wmv", "video.ts",
        "audio.mp3", "audio.wav", "audio.m4a", "audio.aac", "audio.flac", "audio.ogg", "audio.aiff",
        "image.jpg", "image.jpeg", "image.png", "image.gif", "image.webp", "image.heic",
        "image.tiff", "image.bmp", "image.svg", "image.avif", "image.psd", "image.raw",
        "document.pdf", "document.doc", "document.docx", "document.xls", "document.xlsx",
        "slides.ppt", "slides.pptx", "document.txt", "document.rtf", "notes.md", "table.csv",
        "archive.zip", "archive.7z", "archive.rar", "archive.tar", "archive.tar.gz", "disk.dmg",
        "data.json", "data.xml", "page.html", "script.py", "source.swift", "config.yaml",
        "README", "未知扩展.custom", "quoted \"video\".mp4"
    ]

    @Test("Every ordinary format scans, lists, collapses and restores after restart", arguments: names, [false, true])
    @MainActor
    func fileLifecycle(name: String, readOnly: Bool) async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("DesktopDrawer-Formats-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let desktop = root.appendingPathComponent("Desktop")
        let support = root.appendingPathComponent("Support")
        try fm.createDirectory(at: desktop, withIntermediateDirectories: true)
        let file = desktop.appendingPathComponent(name)
        let data = Data(("format fixture " + name).utf8)
        try data.write(to: file)
        let mode = readOnly ? 0o444 : 0o644
        try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
        let store = FileStateStore(directoryURL: support)
        let scanner = LiveDesktopScanner(desktopURL: desktop)
        let flags = LiveHiddenAttributeController()
        let surface = TestDesktopSurface()
        func coordinator() -> DesktopSurfaceCoordinator {
            DesktopSurfaceCoordinator(scanner: scanner, store: store,
                positions: FakePositionProvider(positions: [:], recorder: CallRecorder()),
                surface: surface)
        }
        let original = coordinator()
        let inventory = DesktopInventory(scanner: scanner, store: store) { await original.currentState() }
        try await inventory.refresh()
        #expect(await inventory.items().map(\.url.lastPathComponent) == [name])
        try await original.collapse()
        #expect(try await !flags.isHidden(file))
        #expect(try await scanner.scanVisibleItems().count == 1)
        let reopened = coordinator()
        try await reopened.recoverIfNeeded()
        #expect(await reopened.currentState() == .collapsed)
        try await reopened.restore()
        #expect(try await !flags.isHidden(file))
        #expect(try Data(contentsOf: file) == data)
        #expect(try fm.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == mode)
        #expect(try await store.loadJournal() == nil)
    }

    @Test("macOS document packages and folders are included", arguments: ["Folder", "Demo.app", "Report.pages", "Slides.key", "Sheet.numbers"])
    func packages(name: String) async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("DesktopDrawer-Packages-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let package = root.appendingPathComponent(name)
        try fm.createDirectory(at: package, withIntermediateDirectories: true)
        let result = try await LiveDesktopScanner(desktopURL: root).scanVisibleItems()
        #expect(result.count == 1 && result.first?.isDirectory == true)
    }
}
