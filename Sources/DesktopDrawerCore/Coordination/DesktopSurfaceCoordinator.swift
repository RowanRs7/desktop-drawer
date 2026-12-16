import CoreGraphics
import Foundation

@MainActor
public protocol DesktopSurfaceControlling: AnyObject, Sendable {
    func cover(at positions: [CGPoint]) throws
    func uncover() async
    func clear()
}

/// Presentation state is independent of Finder's file visibility.
public actor DesktopSurfaceCoordinator: DesktopCoordinating {
    private let scanner: any DesktopScanning
    private let store: any StateStoring
    private let positions: any DesktopPositionProviding
    private let surface: any DesktopSurfaceControlling
    private var state: DesktopVisibilityState = .expanded

    public init(scanner: any DesktopScanning, store: any StateStoring,
                positions: any DesktopPositionProviding, surface: any DesktopSurfaceControlling) {
        self.scanner = scanner
        self.store = store
        self.positions = positions
        self.surface = surface
    }

    public func currentState() async -> DesktopVisibilityState { state }

    public func collapse() async throws {
        guard state == .expanded else { throw CoordinatorError.busy }
        state = .collapsing
        do {
            try await coverCurrentItems()
            try await store.saveStableState(.collapsed)
            state = .collapsed
        } catch {
            await surface.clear()
            state = .expanded
            throw error
        }
    }

    public func restore() async throws {
        guard state == .collapsed else { throw CoordinatorError.busy }
        state = .restoring
        do {
            // Save before the animation: an interrupted restore restarts expanded.
            try await store.saveStableState(.expanded)
            await surface.uncover()
            state = .expanded
        } catch {
            state = .collapsed
            throw error
        }
    }

    public func recoverIfNeeded() async throws {
        let saved = try await store.loadStableState()
        if saved == .collapsed {
            try await coverCurrentItems()
            state = .collapsed
        } else {
            await surface.clear()
            state = .expanded
        }
    }

    public func refreshIfCollapsed() async throws {
        guard state == .collapsed else { return }
        state = .collapsing
        do {
            try await coverCurrentItems()
            state = .collapsed
        } catch {
            await surface.clear()
            state = .expanded
            try? await store.saveStableState(.expanded)
            throw error
        }
    }

    private func coverCurrentItems() async throws {
        let items = try await scanner.scanVisibleItems()
        var points: [CGPoint] = []
        for item in items {
            points.append(try await positions.capturePosition(itemName: item.url.lastPathComponent))
        }
        try await surface.cover(at: points)
    }
}
