import Foundation

public enum DesktopChange: Equatable, Sendable {
    case contentsChanged
}

public protocol DesktopMonitoring: Sendable {
    func events() -> AsyncStream<DesktopChange>
}
