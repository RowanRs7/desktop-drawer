public protocol DesktopCoordinating: Sendable {
    func collapse() async throws
    func restore() async throws
    func recoverIfNeeded() async throws
    func currentState() async -> DesktopVisibilityState
}
