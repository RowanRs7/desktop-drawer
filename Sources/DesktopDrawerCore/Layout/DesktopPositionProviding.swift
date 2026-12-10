import CoreGraphics

public protocol DesktopPositionProviding: Sendable {
    func capturePosition(itemName: String) async throws -> CGPoint
    func restorePosition(itemName: String, position: CGPoint) async throws
}
