import CoreGraphics

public struct LayoutMapper: Sendable {
    public let margin: CGFloat

    public init(margin: CGFloat = 24) {
        self.margin = margin
    }

    public func map(_ point: CGPoint, from source: DisplayRecord, to topology: DisplayTopology) -> CGPoint {
        guard let target = topology.displays.first(where: { $0.uuid == source.uuid }) ?? topology.primaryDisplay else {
            return point
        }

        let sourceFrame = source.visibleFrame
        let targetFrame = target.visibleFrame
        if target.uuid == source.uuid && sourceFrame == targetFrame { return point }
        let relativeX = sourceFrame.width == 0 ? 0.5 : (Double(point.x) - sourceFrame.x) / sourceFrame.width
        let relativeY = sourceFrame.height == 0 ? 0.5 : (Double(point.y) - sourceFrame.y) / sourceFrame.height
        let mappedX = targetFrame.x + relativeX * targetFrame.width
        let mappedY = targetFrame.y + relativeY * targetFrame.height

        let minimumX = targetFrame.x + Double(margin)
        let maximumX = targetFrame.x + targetFrame.width - Double(margin)
        let minimumY = targetFrame.y + Double(margin)
        let maximumY = targetFrame.y + targetFrame.height - Double(margin)
        return CGPoint(
            x: min(max(mappedX, minimumX), maximumX),
            y: min(max(mappedY, minimumY), maximumY)
        )
    }
}
