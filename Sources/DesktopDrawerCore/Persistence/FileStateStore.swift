import Foundation

public actor FileStateStore: StateStoring {
    private let directoryURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private var stateURL: URL { directoryURL.appending(path: "state.json") }
    private var snapshotURL: URL { directoryURL.appending(path: "snapshot.json") }
    private var snapshotBackupURL: URL { directoryURL.appending(path: "snapshot.backup.json") }
    private var journalURL: URL { directoryURL.appending(path: "journal.json") }

    public init(directoryURL: URL, fileManager: FileManager = .default) {
        self.directoryURL = directoryURL
        self.fileManager = fileManager
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
        self.encoder.outputFormatting = [.sortedKeys]
    }

    public func loadStableState() async throws -> DesktopVisibilityState {
        guard fileManager.fileExists(atPath: stateURL.path) else { return .expanded }
        return try decode(DesktopVisibilityState.self, from: stateURL)
    }

    public func saveStableState(_ state: DesktopVisibilityState) async throws {
        try writeEncoded(state, to: stateURL)
    }

    public func loadSnapshot() async throws -> LayoutSnapshot? {
        if fileManager.fileExists(atPath: snapshotURL.path) {
            do {
                return try decode(LayoutSnapshot.self, from: snapshotURL)
            } catch {
                guard fileManager.fileExists(atPath: snapshotBackupURL.path) else { throw error }
                return try decode(LayoutSnapshot.self, from: snapshotBackupURL)
            }
        }

        guard fileManager.fileExists(atPath: snapshotBackupURL.path) else { return nil }
        return try decode(LayoutSnapshot.self, from: snapshotBackupURL)
    }

    public func saveSnapshot(_ snapshot: LayoutSnapshot) async throws {
        try ensureDirectory()
        if fileManager.fileExists(atPath: snapshotURL.path) {
            let previous = try Data(contentsOf: snapshotURL)
            try writeData(previous, to: snapshotBackupURL)
        }
        try writeEncoded(snapshot, to: snapshotURL)
    }

    public func loadJournal() async throws -> OperationJournal? {
        guard fileManager.fileExists(atPath: journalURL.path) else { return nil }
        return try decode(OperationJournal.self, from: journalURL)
    }

    public func saveJournal(_ journal: OperationJournal) async throws {
        try writeEncoded(journal, to: journalURL)
    }

    public func clearJournal() async throws {
        guard fileManager.fileExists(atPath: journalURL.path) else { return }
        try fileManager.removeItem(at: journalURL)
    }

    private func ensureDirectory() throws {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    private func decode<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        try decoder.decode(type, from: Data(contentsOf: url))
    }

    private func writeEncoded<T: Encodable>(_ value: T, to destination: URL) throws {
        try writeData(try encoder.encode(value), to: destination)
    }

    private func writeData(_ data: Data, to destination: URL) throws {
        try ensureDirectory()
        let temporary = directoryURL.appending(path: ".\(destination.lastPathComponent).\(UUID().uuidString).tmp")
        defer { try? fileManager.removeItem(at: temporary) }

        try data.write(to: temporary)
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: temporary)
        } else {
            try fileManager.moveItem(at: temporary, to: destination)
        }
    }
}
