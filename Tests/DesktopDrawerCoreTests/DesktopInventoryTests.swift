import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("DesktopInventoryTests")
struct DesktopInventoryTests {
    @Test("A new visible item while collapsed stays visible and becomes pending")
    func collapsedNewItemIsPending() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: fixture.snapshot)
        let scanner = MutableDesktopScanner(candidates: [fixture.newCandidate])
        let inventory = DesktopInventory(scanner: scanner, store: store) { .collapsed }

        try await inventory.refresh()

        #expect(await inventory.pendingVisibleItems().map(\.url.lastPathComponent) == ["New.txt"])
        #expect(await inventory.items().contains { $0.url.lastPathComponent == "New.txt" })
        #expect((await recorder.values()).allSatisfy { !$0.hasPrefix("hidden:") })
    }

    @Test("A new MP4 appears in a fresh drawer, updates after creation, and is not duplicated by a snapshot")
    func freshAndLiveInventory() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let scanner = LiveDesktopScanner(desktopURL: fixture.directory)
        let inventory = DesktopInventory(scanner: scanner, store: FakeStateStore(recorder: CallRecorder())) { .expanded }
        try await inventory.refresh()
        let first = await inventory.items()
        #expect(first.count == 3)
        let video = fixture.directory.appendingPathComponent("中文 video.MP4")
        try Data([1]).write(to: video)
        try await inventory.refresh()
        let second = await inventory.items()
        #expect(second.count == 4)
        #expect(second.contains { $0.url.lastPathComponent == video.lastPathComponent })
        #expect(second.first { $0.url.lastPathComponent == "New.txt" }?.id == first.first { $0.url.lastPathComponent == "New.txt" }?.id)
        let saved = DesktopInventory(scanner: scanner, store: FakeStateStore(recorder: CallRecorder(), snapshot: fixture.snapshot)) { .expanded }
        try await saved.refresh()
        #expect(await saved.items().count == 4)
    }

    @Test("Deleted snapshot items disappear and renamed bookmarks resolve to the new name")
    func refreshTracksDeleteAndRename() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let renamed = fixture.directory.appending(path: "Renamed.txt")
        try FileManager.default.moveItem(at: fixture.keptURL, to: renamed)
        try FileManager.default.removeItem(at: fixture.deletedURL)
        let recorder = CallRecorder()
        let store = FakeStateStore(recorder: recorder, stableState: .collapsed, snapshot: fixture.snapshot)
        let inventory = DesktopInventory(
            scanner: MutableDesktopScanner(candidates: []),
            store: store
        ) { .collapsed }

        try await inventory.refresh()

        #expect(await inventory.items().map(\.url.lastPathComponent) == ["Renamed.txt"])
    }

    private func makeFixture() throws -> (
        directory: URL,
        keptURL: URL,
        deletedURL: URL,
        snapshot: LayoutSnapshot,
        newCandidate: DesktopCandidate
    ) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Inventory-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let kept = directory.appending(path: "Kept.txt")
        let deleted = directory.appending(path: "Deleted.txt")
        let new = directory.appending(path: "New.txt")
        for url in [kept, deleted, new] { try Data(url.lastPathComponent.utf8).write(to: url) }
        let snapshotID = UUID()
        let records = try [kept, deleted].enumerated().map { index, url in
            DesktopItemRecord(
                id: UUID(),
                originalPath: url.path,
                bookmarkData: try url.bookmarkData(options: [.withSecurityScope]),
                displayUUID: "main",
                x: Double(index),
                y: Double(index),
                originallyHidden: false
            )
        }
        let candidate = DesktopCandidate(
            id: UUID(),
            url: new,
            bookmarkData: try new.bookmarkData(options: [.withSecurityScope]),
            isDirectory: false
        )
        return (
            directory,
            kept,
            deleted,
            LayoutSnapshot(version: 1, id: snapshotID, createdAt: Date(), displays: [], items: records),
            candidate
        )
    }
}

private actor MutableDesktopScanner: DesktopScanning {
    private var candidates: [DesktopCandidate]

    init(candidates: [DesktopCandidate]) {
        self.candidates = candidates
    }

    func scanVisibleItems() async throws -> [DesktopCandidate] {
        candidates
    }
}
