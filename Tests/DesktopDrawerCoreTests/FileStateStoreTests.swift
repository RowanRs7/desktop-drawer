import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("FileStateStoreTests")
struct FileStateStoreTests {
    @Test("A new store defaults to expanded and persists a stable state")
    func stableStateRoundTrip() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileStateStore(directoryURL: directory)

        #expect(try await store.loadStableState() == .expanded)
        try await store.saveStableState(.collapsed)
        #expect(try await store.loadStableState() == .collapsed)
    }

    @Test("Replacing a snapshot preserves the previous valid snapshot as backup")
    func corruptPrimaryFallsBackToBackup() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileStateStore(directoryURL: directory)
        let first = makeSnapshot(id: "00000000-0000-0000-0000-000000000001", path: "First.txt")
        let second = makeSnapshot(id: "00000000-0000-0000-0000-000000000002", path: "Second.txt")

        try await store.saveSnapshot(first)
        try await store.saveSnapshot(second)
        try Data("not-json".utf8).write(to: directory.appending(path: "snapshot.json"))

        #expect(try await store.loadSnapshot() == first)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(!names.contains(where: { $0.hasSuffix(".tmp") }))
    }

    @Test("A journal can be saved, loaded, and cleared")
    func journalLifecycle() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileStateStore(directoryURL: directory)
        let journal = OperationJournal(
            snapshotID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            kind: .collapse,
            itemProgress: [
                ItemMutationProgress(
                    itemID: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
                    markerWritten: true,
                    hiddenChanged: false
                )
            ],
            startedAt: Date(timeIntervalSince1970: 1_800_000_001)
        )

        #expect(try await store.loadJournal() == nil)
        try await store.saveJournal(journal)
        #expect(try await store.loadJournal() == journal)
        try await store.clearJournal()
        #expect(try await store.loadJournal() == nil)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-StateStore-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeSnapshot(id: String, path: String) -> LayoutSnapshot {
        LayoutSnapshot(
            version: 1,
            id: UUID(uuidString: id)!,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            displays: [
                DisplayRecord(
                    uuid: "display-primary",
                    frame: RectRecord(x: 0, y: 0, width: 1512, height: 982),
                    visibleFrame: RectRecord(x: 0, y: 38, width: 1512, height: 944),
                    scaleFactor: 2
                )
            ],
            items: [
                DesktopItemRecord(
                    id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
                    originalPath: "/Users/test/Desktop/\(path)",
                    bookmarkData: Data([0x01, 0x02]),
                    displayUUID: "display-primary",
                    x: 120,
                    y: 240,
                    originallyHidden: false
                )
            ]
        )
    }
}
