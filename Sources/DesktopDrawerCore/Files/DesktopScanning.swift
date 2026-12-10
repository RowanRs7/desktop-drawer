import Foundation

public struct DesktopCandidate: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let url: URL
    public let bookmarkData: Data
    public let isDirectory: Bool

    public init(id: UUID, url: URL, bookmarkData: Data, isDirectory: Bool) {
        self.id = id
        self.url = url
        self.bookmarkData = bookmarkData
        self.isDirectory = isDirectory
    }
}

public protocol DesktopScanning: Sendable {
    func scanVisibleItems() async throws -> [DesktopCandidate]
}
