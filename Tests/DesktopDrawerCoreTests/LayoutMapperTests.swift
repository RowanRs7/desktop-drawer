import CoreGraphics
import Testing
@testable import DesktopDrawerCore

@Suite("LayoutMapperTests")
struct LayoutMapperTests {
    private let mapper = LayoutMapper(margin: 24)

    @Test("An unchanged display preserves the original position")
    func unchangedDisplay() {
        let display = makeDisplay(uuid: "main", visible: (0, 0, 1000, 800))
        let topology = DisplayTopology(displays: [display], primaryDisplayUUID: "main")

        #expect(mapper.map(CGPoint(x: 300, y: 200), from: display, to: topology) == CGPoint(x: 300, y: 200))
        #expect(mapper.map(CGPoint(x: 12, y: 16), from: display, to: topology) == CGPoint(x: 12, y: 16))
    }

    @Test("A resized display preserves the relative position")
    func scaledDisplay() {
        let old = makeDisplay(uuid: "main", visible: (0, 0, 1000, 800), scale: 1)
        let resized = makeDisplay(uuid: "main", visible: (0, 0, 2000, 1600), scale: 2)
        let topology = DisplayTopology(displays: [resized], primaryDisplayUUID: "main")

        #expect(mapper.map(CGPoint(x: 250, y: 200), from: old, to: topology) == CGPoint(x: 500, y: 400))
    }

    @Test("A missing display maps into the primary display")
    func missingDisplayFallsBackToPrimary() {
        let removed = makeDisplay(uuid: "removed", visible: (1000, 0, 1000, 800))
        let primary = makeDisplay(uuid: "main", visible: (0, 40, 1200, 760))
        let topology = DisplayTopology(displays: [primary], primaryDisplayUUID: "main")

        #expect(mapper.map(CGPoint(x: 1500, y: 400), from: removed, to: topology) == CGPoint(x: 600, y: 420))
    }

    @Test("Negative-coordinate displays map without losing their relative offset")
    func negativeCoordinates() {
        let old = makeDisplay(uuid: "left", visible: (-1200, 0, 1200, 900))
        let current = makeDisplay(uuid: "left", visible: (-1600, -100, 1600, 1000))
        let topology = DisplayTopology(displays: [current], primaryDisplayUUID: "left")

        #expect(mapper.map(CGPoint(x: -600, y: 450), from: old, to: topology) == CGPoint(x: -800, y: 400))
    }

    @Test("Positions are clamped inside the visible frame with a margin")
    func clampsToVisibleFrame() {
        let old = makeDisplay(uuid: "gone", visible: (0, 0, 1000, 1000))
        let primary = makeDisplay(uuid: "main", visible: (0, 40, 800, 560))
        let topology = DisplayTopology(displays: [primary], primaryDisplayUUID: "main")

        #expect(mapper.map(CGPoint(x: -100, y: 1200), from: old, to: topology) == CGPoint(x: 24, y: 576))
    }

    private func makeDisplay(
        uuid: String,
        visible: (Double, Double, Double, Double),
        scale: Double = 2
    ) -> DisplayRecord {
        DisplayRecord(
            uuid: uuid,
            frame: RectRecord(x: visible.0, y: visible.1, width: visible.2, height: visible.3),
            visibleFrame: RectRecord(x: visible.0, y: visible.1, width: visible.2, height: visible.3),
            scaleFactor: scale
        )
    }
}
