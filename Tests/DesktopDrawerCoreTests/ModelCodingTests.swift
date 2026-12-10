import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("ModelCodingTests")
struct ModelCodingTests {
    @Test("A complete layout snapshot survives a JSON round trip")
    func snapshotRoundTrip() throws {
        let snapshot = LayoutSnapshot(
            version: 1,
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            displays: [
                DisplayRecord(
                    uuid: "display-primary",
                    frame: RectRecord(x: 0, y: 0, width: 1512, height: 982),
                    visibleFrame: RectRecord(x: 0, y: 38, width: 1512, height: 944),
                    scaleFactor: 2
                ),
                DisplayRecord(
                    uuid: "display-left",
                    frame: RectRecord(x: -1920, y: 0, width: 1920, height: 1080),
                    visibleFrame: RectRecord(x: -1920, y: 0, width: 1920, height: 1055),
                    scaleFactor: 1
                )
            ],
            items: [
                DesktopItemRecord(
                    id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
                    originalPath: "/Users/test/Desktop/Notes.txt",
                    bookmarkData: Data([0x01, 0x02]),
                    displayUUID: "display-primary",
                    x: 120,
                    y: 240,
                    originallyHidden: false
                ),
                DesktopItemRecord(
                    id: UUID(uuidString: "10000000-0000-0000-0000-000000000002")!,
                    originalPath: "/Users/test/Desktop/Projects",
                    bookmarkData: Data([0x03, 0x04]),
                    displayUUID: "display-left",
                    x: -1740,
                    y: 300,
                    originallyHidden: false
                )
            ]
        )

        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(LayoutSnapshot.self, from: encoded)

        #expect(decoded == snapshot)
    }

    @Test("A journal preserves marker and hidden mutation phases")
    func journalRoundTrip() throws {
        let journal = OperationJournal(
            snapshotID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            kind: .collapse,
            itemProgress: [
                ItemMutationProgress(
                    itemID: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
                    markerWritten: true,
                    hiddenChanged: true
                )
            ],
            startedAt: Date(timeIntervalSince1970: 1_800_000_001)
        )

        let encoded = try JSONEncoder().encode(journal)
        let decoded = try JSONDecoder().decode(OperationJournal.self, from: encoded)

        #expect(decoded == journal)
    }

    @Test("Every visibility state has a stable persisted representation", arguments: [
        DesktopVisibilityState.expanded,
        .collapsing,
        .collapsed,
        .restoring,
        .recoveryRequired
    ])
    func visibilityStateRoundTrip(state: DesktopVisibilityState) throws {
        let encoded = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(DesktopVisibilityState.self, from: encoded) == state)
    }
}
