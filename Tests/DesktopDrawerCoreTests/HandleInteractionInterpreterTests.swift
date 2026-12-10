import CoreGraphics
import Testing
@testable import DesktopDrawerCore

@Suite("HandleInteractionInterpreterTests")
struct HandleInteractionInterpreterTests {
    @Test("Movement below six points is a click")
    func click() {
        var interpreter = HandleInteractionInterpreter()
        interpreter.begin(at: CGPoint(x: 100, y: 100))
        #expect(interpreter.end(at: CGPoint(x: 104, y: 102)) == .toggleVisibility)
    }

    @Test("A left drag of at least 24 points opens the drawer")
    func leftDrag() {
        var interpreter = HandleInteractionInterpreter()
        interpreter.begin(at: CGPoint(x: 100, y: 100))
        #expect(interpreter.end(at: CGPoint(x: 76, y: 100)) == .openDrawer)
    }

    @Test("A right drag emits no action")
    func rightDrag() {
        var interpreter = HandleInteractionInterpreter()
        interpreter.begin(at: CGPoint(x: 100, y: 100))
        #expect(interpreter.end(at: CGPoint(x: 130, y: 100)) == nil)
    }

    @Test("Repeated mouse-up events emit only one action")
    func repeatedEnd() {
        var interpreter = HandleInteractionInterpreter()
        interpreter.begin(at: .zero)
        #expect(interpreter.end(at: .zero) == .toggleVisibility)
        #expect(interpreter.end(at: .zero) == nil)
    }
}
