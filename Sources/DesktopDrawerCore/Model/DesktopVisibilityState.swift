public enum DesktopVisibilityState: String, Codable, Sendable {
    case expanded
    case collapsing
    case collapsed
    case restoring
    case recoveryRequired
}
