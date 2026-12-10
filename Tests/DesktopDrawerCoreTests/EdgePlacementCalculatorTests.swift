import CoreGraphics
import Testing
@testable import DesktopDrawerCore

@Suite("EdgePlacementCalculatorTests")
struct EdgePlacementCalculatorTests {
    @Test("The handle is centered and flush with the visible right edge")
    func placesHandle() {
        let calculator = EdgePlacementCalculator(handleSize: CGSize(width: 22, height: 58))
        let visibleFrame = CGRect(x: -1200, y: 40, width: 1200, height: 800)

        #expect(calculator.frame(in: visibleFrame) == CGRect(x: -22, y: 411, width: 22, height: 58))
    }
}
