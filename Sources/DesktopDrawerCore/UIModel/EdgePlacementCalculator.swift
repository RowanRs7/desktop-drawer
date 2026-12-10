import CoreGraphics

public struct EdgePlacementCalculator: Sendable {
    public let handleSize: CGSize

    public init(handleSize: CGSize = CGSize(width: 22, height: 58)) {
        self.handleSize = handleSize
    }

    public func frame(in visibleFrame: CGRect) -> CGRect {
        CGRect(
            x: visibleFrame.maxX - handleSize.width,
            y: visibleFrame.midY - handleSize.height / 2,
            width: handleSize.width,
            height: handleSize.height
        )
    }
}
