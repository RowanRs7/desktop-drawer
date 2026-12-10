import Foundation

public struct ManagedMarker: Codable, Equatable, Sendable {
    public let snapshotID: UUID
    public let itemID: UUID

    public init(snapshotID: UUID, itemID: UUID) {
        self.snapshotID = snapshotID
        self.itemID = itemID
    }
}

public protocol ManagedMarkerControlling: Sendable {
    func writeMarker(_ marker: ManagedMarker, for url: URL) async throws
    func removeMarker(for url: URL) async throws
    func marker(for url: URL) async throws -> ManagedMarker?
    func managedItems(in desktopURL: URL) async throws -> [(URL, ManagedMarker)]
}
