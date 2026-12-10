import Foundation

public struct ItemMutationProgress: Codable, Equatable, Sendable {
    public let itemID: UUID
    public var markerWritten: Bool
    public var hiddenChanged: Bool

    public init(itemID: UUID, markerWritten: Bool, hiddenChanged: Bool) {
        self.itemID = itemID
        self.markerWritten = markerWritten
        self.hiddenChanged = hiddenChanged
    }
}

public struct OperationJournal: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case collapse
        case restore
    }

    public let snapshotID: UUID
    public let kind: Kind
    public var itemProgress: [ItemMutationProgress]
    public let startedAt: Date

    public init(
        snapshotID: UUID,
        kind: Kind,
        itemProgress: [ItemMutationProgress],
        startedAt: Date
    ) {
        self.snapshotID = snapshotID
        self.kind = kind
        self.itemProgress = itemProgress
        self.startedAt = startedAt
    }
}
