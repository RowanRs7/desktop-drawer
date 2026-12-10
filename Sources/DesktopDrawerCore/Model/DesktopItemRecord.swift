import Foundation

public struct DesktopItemRecord: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let originalPath: String
    public let bookmarkData: Data
    public let displayUUID: String
    public let x: Double
    public let y: Double
    public let originallyHidden: Bool

    public init(
        id: UUID,
        originalPath: String,
        bookmarkData: Data,
        displayUUID: String,
        x: Double,
        y: Double,
        originallyHidden: Bool
    ) {
        self.id = id
        self.originalPath = originalPath
        self.bookmarkData = bookmarkData
        self.displayUUID = displayUUID
        self.x = x
        self.y = y
        self.originallyHidden = originallyHidden
    }
}
