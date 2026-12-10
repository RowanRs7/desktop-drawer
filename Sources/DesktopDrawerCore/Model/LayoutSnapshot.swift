import CoreGraphics
import Foundation

public struct RectRecord: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func contains(_ point: CGPoint) -> Bool {
        Double(point.x) >= x
            && Double(point.x) <= x + width
            && Double(point.y) >= y
            && Double(point.y) <= y + height
    }
}

public struct DisplayRecord: Codable, Equatable, Sendable {
    public let uuid: String
    public let frame: RectRecord
    public let visibleFrame: RectRecord
    public let scaleFactor: Double

    public init(uuid: String, frame: RectRecord, visibleFrame: RectRecord, scaleFactor: Double) {
        self.uuid = uuid
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.scaleFactor = scaleFactor
    }
}

public struct LayoutSnapshot: Codable, Equatable, Sendable {
    public let version: Int
    public let id: UUID
    public let createdAt: Date
    public let displays: [DisplayRecord]
    public let items: [DesktopItemRecord]

    public init(
        version: Int,
        id: UUID,
        createdAt: Date,
        displays: [DisplayRecord],
        items: [DesktopItemRecord]
    ) {
        self.version = version
        self.id = id
        self.createdAt = createdAt
        self.displays = displays
        self.items = items
    }
}
