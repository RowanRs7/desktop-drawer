import Foundation

public enum CoordinatorError: Error, Equatable, Sendable {
    case busy
    case noSnapshot
    case staleBookmark(path: String)
    case collapseRolledBack(failedPath: String)
    case restoreIncomplete(failedPaths: [String])
    case recoveryIncomplete(failedPaths: [String])
}
