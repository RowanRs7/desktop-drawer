import CoreGraphics

public enum HandleAction: Equatable, Sendable {
    case toggleVisibility
    case openDrawer
}

public struct HandleInteractionInterpreter: Sendable {
    private var start: CGPoint?
    private var completed = false

    public init() {}

    public mutating func begin(at point: CGPoint) {
        start = point
        completed = false
    }

    public mutating func end(at point: CGPoint) -> HandleAction? {
        guard !completed, let start else { return nil }
        completed = true
        let dx = point.x - start.x
        let dy = point.y - start.y
        let distance = hypot(dx, dy)
        if distance < 6 { return .toggleVisibility }
        if dx <= -24 { return .openDrawer }
        return nil
    }
}
