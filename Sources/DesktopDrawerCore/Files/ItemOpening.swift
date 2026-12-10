import Foundation

public protocol ItemOpening: Sendable {
    func open(_ url: URL) async throws
}

public protocol WorkspaceOpening: Sendable {
    func open(_ url: URL) async -> Bool
}
