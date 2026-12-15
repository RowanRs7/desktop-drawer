import CoreGraphics
import Foundation

@MainActor
public protocol DesktopRevealPresenting: AnyObject, Sendable {
    func prepare(at positions: [CGPoint]) -> Bool
    func finish() async
}

public actor DesktopCoordinator: DesktopCoordinating {
    private let scanner: any DesktopScanning
    private let hiddenController: any HiddenAttributeControlling
    private let markerController: any ManagedMarkerControlling
    private let store: any StateStoring
    private let positionProvider: any DesktopPositionProviding
    private let desktopURL: URL
    private let topologyProvider: (any DisplayTopologyProviding)?
    private let layoutMapper: LayoutMapper
    private let presentation: (any DesktopRevealPresenting)?
    private var state: DesktopVisibilityState

    public init(
        scanner: any DesktopScanning,
        hiddenController: any HiddenAttributeControlling,
        markerController: any ManagedMarkerControlling,
        store: any StateStoring,
        positionProvider: any DesktopPositionProviding,
        desktopURL: URL,
        topologyProvider: (any DisplayTopologyProviding)? = nil,
        layoutMapper: LayoutMapper = LayoutMapper(),
        initialState: DesktopVisibilityState = .expanded,
        presentation: (any DesktopRevealPresenting)? = nil
    ) {
        self.scanner = scanner
        self.hiddenController = hiddenController
        self.markerController = markerController
        self.store = store
        self.positionProvider = positionProvider
        self.desktopURL = desktopURL
        self.topologyProvider = topologyProvider
        self.layoutMapper = layoutMapper
        self.state = initialState
        self.presentation = presentation
    }

    public func currentState() async -> DesktopVisibilityState {
        state
    }

    public func collapse() async throws {
        guard state == .expanded else { throw CoordinatorError.busy }
        state = .collapsing

        let candidates: [DesktopCandidate]
        let snapshot: LayoutSnapshot
        do {
            // Ownership markers require write permission. Keep read-only items visible,
            // rather than fail the entire operation or change the user's permissions.
            candidates = try await scanner.scanVisibleItems().filter {
                FileManager.default.isWritableFile(atPath: $0.url.path)
            }
            snapshot = try await makeSnapshot(from: candidates)
            try await store.saveSnapshot(snapshot)
        } catch {
            state = .expanded
            throw error
        }

        var journal = OperationJournal(
            snapshotID: snapshot.id,
            kind: .collapse,
            itemProgress: [],
            startedAt: Date()
        )
        var failedPath = desktopURL.path

        do {
            try await store.saveJournal(journal)
            for item in snapshot.items {
                failedPath = item.originalPath
                let url = try resolveBookmark(item.bookmarkData, originalPath: item.originalPath)
                try await markerController.writeMarker(
                    ManagedMarker(snapshotID: snapshot.id, itemID: item.id),
                    for: url
                )
                journal.itemProgress.append(
                    ItemMutationProgress(itemID: item.id, markerWritten: true, hiddenChanged: false)
                )
                try await store.saveJournal(journal)

                try await hiddenController.setHidden(true, for: url)
                journal.itemProgress[journal.itemProgress.count - 1].hiddenChanged = true
                try await store.saveJournal(journal)
            }
            try await store.saveStableState(.collapsed)
            try await store.clearJournal()
            state = .collapsed
        } catch {
            do {
                try await rollbackCollapse(snapshot: snapshot, progress: journal.itemProgress)
                try await store.saveStableState(.expanded)
                try await store.clearJournal()
                state = .expanded
                throw CoordinatorError.collapseRolledBack(failedPath: failedPath)
            } catch let coordinatorError as CoordinatorError {
                throw coordinatorError
            } catch {
                state = .recoveryRequired
                try? await store.saveStableState(.recoveryRequired)
                throw CoordinatorError.recoveryIncomplete(failedPaths: [failedPath])
            }
        }
    }

    public func restore() async throws {
        guard state == .collapsed || state == .recoveryRequired else {
            throw CoordinatorError.busy
        }
        let retrying = state == .recoveryRequired
        state = .restoring
        defer { if state == .restoring { state = .recoveryRequired } }

        guard let snapshot = try await store.loadSnapshot() else {
            state = .recoveryRequired
            try? await store.saveStableState(.recoveryRequired)
            throw CoordinatorError.noSnapshot
        }

        var journal = OperationJournal(
            snapshotID: snapshot.id,
            kind: .restore,
            itemProgress: [],
            startedAt: Date()
        )
        try await store.saveJournal(journal)
        var failedPaths: [String] = []
        let currentTopology = await topologyProvider?.currentTopology()

        var prepared: [(item: DesktopItemRecord, url: URL, position: CGPoint)] = []
        for item in snapshot.items {
            let url: URL
            do {
                guard let existing = try existingURL(for: item) else { continue }
                url = existing
            } catch {
                failedPaths.append(item.originalPath)
                continue
            }

            do {
                let expectedMarker = ManagedMarker(snapshotID: snapshot.id, itemID: item.id)
                let marker = try await markerController.marker(for: url)
                if retrying, marker == nil, try await !hiddenController.isHidden(url) { continue }
                guard marker == expectedMarker else {
                    failedPaths.append(item.originalPath)
                    continue
                }
                let original = CGPoint(x: item.x, y: item.y)
                let position: CGPoint
                if let currentTopology, let source = snapshot.displays.first(where: { $0.uuid == item.displayUUID }) {
                    position = layoutMapper.map(original, from: source, to: currentTopology)
                } else {
                    position = original
                }
                prepared.append((item, url, position))
            } catch {
                failedPaths.append(item.originalPath)
            }
        }

        // Reveal in reading order. Absolute deadlines avoid accumulating I/O and timer drift.
        prepared.sort {
            if $0.position.y != $1.position.y { return $0.position.y < $1.position.y }
            return $0.position.x < $1.position.x
        }
        let positions = prepared.compactMap { $0.item.originallyHidden ? nil : $0.position }
        let masked = retrying ? false : await presentation?.prepare(at: positions) == true
        let visibleCount = positions.count
        let interval = Duration.milliseconds(min(75.0, 1400.0 / Double(max(1, visibleCount - 1))))
        let clock = ContinuousClock()
        let start = clock.now
        var index = 0
        var revealed: [(item: DesktopItemRecord, url: URL, position: CGPoint)] = []
        for (item, url, position) in prepared {
            do {
                if !item.originallyHidden {
                    if !masked, !retrying, index > 0 {
                        try await clock.sleep(until: start + interval * index, tolerance: .milliseconds(1))
                    }
                    index += 1
                    try await hiddenController.setHidden(false, for: url)
                }
                revealed.append((item, url, position))
            } catch {
                failedPaths.append(item.originalPath)
            }
        }

        // Finder retries and journal writes must not stall the next icon. Keep each
        // ownership marker until its position is restored so an interrupted pass can resume.
        for (item, url, position) in revealed {
            do {
                if !item.originallyHidden {
                    try await positionProvider.restorePosition(
                        itemName: url.lastPathComponent,
                        position: position
                    )
                }
                try await markerController.removeMarker(for: url)
                journal.itemProgress.append(
                    ItemMutationProgress(itemID: item.id, markerWritten: false, hiddenChanged: false)
                )
                try await store.saveJournal(journal)
            } catch {
                failedPaths.append(item.originalPath)
            }
        }

        if failedPaths.isEmpty {
            try await store.saveStableState(.expanded)
            try await store.clearJournal()
            if masked { await presentation?.finish() }
            state = .expanded
        } else {
            try await store.saveStableState(.recoveryRequired)
            try await store.clearJournal()
            state = .recoveryRequired
            throw CoordinatorError.restoreIncomplete(failedPaths: failedPaths)
        }
    }

    public func recoverIfNeeded() async throws {
        guard let journal = try await store.loadJournal() else {
            state = try await store.loadStableState()
            return
        }

        let snapshot: LayoutSnapshot
        do {
            guard let loaded = try await store.loadSnapshot(), loaded.id == journal.snapshotID else {
                try await recoverFromManagedMarkers()
                return
            }
            snapshot = loaded
        } catch {
            try await recoverFromManagedMarkers()
            return
        }

        if journal.kind == .restore {
            state = .recoveryRequired
            try await restore()
            return
        }
        var failedPaths: [String] = []
        for item in snapshot.items.reversed() {
                let url: URL
                do {
                    guard let existing = try existingURL(for: item) else { continue }
                    url = existing
                } catch {
                    failedPaths.append(item.originalPath)
                    continue
                }
                do {
                    let expected = ManagedMarker(snapshotID: snapshot.id, itemID: item.id)
                    guard try await markerController.marker(for: url) == expected else { continue }
                    if !item.originallyHidden, try await hiddenController.isHidden(url) {
                        try await hiddenController.setHidden(false, for: url)
                    }
                    try await markerController.removeMarker(for: url)
                } catch {
                    failedPaths.append(item.originalPath)
                }
        }

        if failedPaths.isEmpty {
            try await store.saveStableState(.expanded)
            try await store.clearJournal()
            state = .expanded
        } else {
            try await store.saveStableState(.recoveryRequired)
            state = .recoveryRequired
            throw CoordinatorError.recoveryIncomplete(failedPaths: failedPaths)
        }
    }

    private func makeSnapshot(from candidates: [DesktopCandidate]) async throws -> LayoutSnapshot {
        let topology = await topologyProvider?.currentTopology()
        var items: [DesktopItemRecord] = []
        for candidate in candidates {
            let position = try await positionProvider.capturePosition(itemName: candidate.url.lastPathComponent)
            let displayUUID = topology.flatMap { topology in
                topology.displays.first(where: { $0.visibleFrame.contains(position) })?.uuid
                    ?? topology.primaryDisplay?.uuid
            } ?? "primary"
            items.append(
                DesktopItemRecord(
                    id: candidate.id,
                    originalPath: candidate.url.path,
                    bookmarkData: candidate.bookmarkData,
                    displayUUID: displayUUID,
                    x: position.x,
                    y: position.y,
                    originallyHidden: false
                )
            )
        }
        return LayoutSnapshot(
            version: 1,
            id: UUID(),
            createdAt: Date(),
            displays: topology?.displays ?? [],
            items: items
        )
    }

    private func resolveBookmark(_ data: Data, originalPath: String) throws -> URL {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        guard !isStale else { throw CoordinatorError.staleBookmark(path: originalPath) }
        return url
    }

    private func existingURL(for item: DesktopItemRecord) throws -> URL? {
        do {
            let url = try resolveBookmark(item.bookmarkData, originalPath: item.originalPath)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return url
        } catch {
            guard FileManager.default.fileExists(atPath: item.originalPath) else { return nil }
            throw error
        }
    }

    private func recoverFromManagedMarkers() async throws {
        let managedItems = try await markerController.managedItems(in: desktopURL)
        var failedPaths: [String] = []
        for (url, _) in managedItems {
            do {
                try await hiddenController.setHidden(false, for: url)
                try await markerController.removeMarker(for: url)
            } catch {
                failedPaths.append(url.path)
            }
        }
        try await store.saveStableState(.recoveryRequired)
        if failedPaths.isEmpty {
            try await store.clearJournal()
        }
        state = .recoveryRequired
        if !failedPaths.isEmpty {
            throw CoordinatorError.recoveryIncomplete(failedPaths: failedPaths)
        }
    }

    private func rollbackCollapse(
        snapshot: LayoutSnapshot,
        progress: [ItemMutationProgress]
    ) async throws {
        let itemsByID = Dictionary(uniqueKeysWithValues: snapshot.items.map { ($0.id, $0) })
        for phase in progress.reversed() {
            guard let item = itemsByID[phase.itemID] else { continue }
            let url = try resolveBookmark(item.bookmarkData, originalPath: item.originalPath)
            if phase.hiddenChanged {
                try await hiddenController.setHidden(false, for: url)
            }
            if phase.markerWritten {
                try await markerController.removeMarker(for: url)
            }
        }
    }
}
