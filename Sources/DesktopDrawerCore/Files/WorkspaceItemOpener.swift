import AppKit
import Foundation

public enum ItemOpeningError: Error, Equatable, Sendable {
    case rejected(URL)
}

public struct WorkspaceItemOpener: ItemOpening {
    private let workspace: any WorkspaceOpening

    public init(workspace: any WorkspaceOpening = LiveWorkspaceOpening()) {
        self.workspace = workspace
    }

    public func open(_ url: URL) async throws {
        guard await workspace.open(url) else { throw ItemOpeningError.rejected(url) }
    }
}

public struct LiveWorkspaceOpening: WorkspaceOpening {
    public init() {}
    public func open(_ url: URL) async -> Bool {
        await MainActor.run { NSWorkspace.shared.open(url) }
    }
}
