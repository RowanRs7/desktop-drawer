import Foundation

public struct DesktopInventoryItem: Equatable, Sendable, Identifiable {
    public let record: DesktopItemRecord?
    public let url: URL

    public let id: UUID

    public init(record: DesktopItemRecord, url: URL) {
        self.record = record
        self.url = url
        self.id = record.id
    }

    public init(candidate: DesktopCandidate, id: UUID) {
        self.record = nil
        self.url = candidate.url
        self.id = id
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
        let previousIDs = Dictionary(uniqueKeysWithValues: resolvedItems.map { ($0.url.resolvingSymlinksInPath().path, $0.id) })
        let savedItems = (snapshot?.items ?? []).compactMap { record -> DesktopInventoryItem? in
            guard let url = resolve(record), FileManager.default.fileExists(atPath: url.path) else { return nil }
            return DesktopInventoryItem(record: record, url: url)
        }
        let savedPaths = Set(savedItems.map { $0.url.resolvingSymlinksInPath().path })
        let newCandidates = candidates.filter { !savedPaths.contains($0.url.resolvingSymlinksInPath().path) }
        resolvedItems = (savedItems + newCandidates.map {
            DesktopInventoryItem(candidate: $0, id: previousIDs[$0.url.resolvingSymlinksInPath().path] ?? $0.id)
        }).sorted { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }

        if await stateProvider() == .collapsed {
            pendingCandidates = newCandidates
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
