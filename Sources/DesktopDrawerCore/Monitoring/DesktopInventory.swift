import Foundation

public struct DesktopInventoryItem: Equatable, Sendable, Identifiable {
    public let record: DesktopItemRecord
    public let url: URL

    public var id: UUID { record.id }

    public init(record: DesktopItemRecord, url: URL) {
        self.record = record
        self.url = url
    }
}

public actor DesktopInventory {
    private let scanner: any DesktopScanning
    private let store: any StateStoring
    private let stateProvider: @Sendable () async -> DesktopVisibilityState
    private var resolvedItems: [DesktopInventoryItem] = []
    private var pendingCandidates: [DesktopCandidate] = []

    public init(
        scanner: any DesktopScanning,
        store: any StateStoring,
        stateProvider: @escaping @Sendable () async -> DesktopVisibilityState
    ) {
        self.scanner = scanner
        self.store = store
        self.stateProvider = stateProvider
    }

    public func refresh() async throws {
        let snapshot = try await store.loadSnapshot()
        let candidates = try await scanner.scanVisibleItems()
        resolvedItems = (snapshot?.items ?? []).compactMap { record in
            guard let url = resolve(record), FileManager.default.fileExists(atPath: url.path) else { return nil }
            return DesktopInventoryItem(record: record, url: url)
        }
        .sorted { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }

        if await stateProvider() == .collapsed {
            let snapshotPaths = Set((snapshot?.items ?? []).map { URL(fileURLWithPath: $0.originalPath).resolvingSymlinksInPath().path })
            pendingCandidates = candidates.filter {
                !snapshotPaths.contains($0.url.resolvingSymlinksInPath().path)
            }
        } else {
            pendingCandidates = []
        }
    }

    public func items() -> [DesktopInventoryItem] {
        resolvedItems
    }

    public func pendingVisibleItems() -> [DesktopCandidate] {
        pendingCandidates
    }

    private func resolve(_ record: DesktopItemRecord) -> URL? {
        var stale = false
        return try? URL(
            resolvingBookmarkData: record.bookmarkData,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
    }
}
