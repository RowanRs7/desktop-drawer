import AppKit
import CoreGraphics
import Foundation

public protocol DisplayTopologyProviding: Sendable {
    func currentTopology() async -> DisplayTopology
}

public struct LiveDisplayTopologyProvider: DisplayTopologyProviding {
    public init() {}

    public func currentTopology() async -> DisplayTopology {
        await DisplayTopology.capture()
    }
}

public struct DisplayTopology: Equatable, Sendable {
    public let displays: [DisplayRecord]
    public let primaryDisplayUUID: String?

    public init(displays: [DisplayRecord], primaryDisplayUUID: String?) {
        self.displays = displays
        self.primaryDisplayUUID = primaryDisplayUUID
    }

    public var primaryDisplay: DisplayRecord? {
        displays.first(where: { $0.uuid == primaryDisplayUUID }) ?? displays.first
    }

    @MainActor
    public static func capture() -> DisplayTopology {
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        func finderFrame(_ frame: CGRect) -> RectRecord {
            RectRecord(CGRect(x: frame.minX, y: mainHeight - frame.maxY, width: frame.width, height: frame.height))
        }
        let displays = NSScreen.screens.compactMap { screen -> DisplayRecord? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let unmanagedUUID = CGDisplayCreateUUIDFromDisplayID(CGDirectDisplayID(number.uint32Value)) else {
                return nil
            }
            let uuid = unmanagedUUID.takeRetainedValue()
            let uuidString = CFUUIDCreateString(nil, uuid) as String
            return DisplayRecord(
                uuid: uuidString,
                frame: finderFrame(screen.frame),
                visibleFrame: finderFrame(screen.visibleFrame),
                scaleFactor: screen.backingScaleFactor
            )
        }
        return DisplayTopology(displays: displays, primaryDisplayUUID: displays.first?.uuid)
    }
}

private extension RectRecord {
    init(_ rect: CGRect) {
        self.init(
            x: rect.origin.x,
            y: rect.origin.y,
            width: rect.width,
            height: rect.height
        )
    }
}
