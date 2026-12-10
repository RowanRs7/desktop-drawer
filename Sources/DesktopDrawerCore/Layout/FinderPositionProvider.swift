import CoreGraphics
import Foundation

public enum FinderPositionError: Error, Equatable, Sendable {
    case invalidPosition(String)
}

public struct FinderPositionProvider: DesktopPositionProviding {
    private let runner: any AppleScriptRunning

    public init(runner: any AppleScriptRunning = LiveAppleScriptRunner()) {
        self.runner = runner
    }

    public func capturePosition(itemName: String) async throws -> CGPoint {
        let name = Self.escape(itemName)
        let result = try await runner.run("""
        tell application "Finder"
            set iconPoint to desktop position of item "\(name)" of desktop
            return (item 1 of iconPoint as text) & "," & (item 2 of iconPoint as text)
        end tell
        """)
        let parts = result.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let x = Double(parts[0].trimmingCharacters(in: .whitespacesAndNewlines)),
              let y = Double(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw FinderPositionError.invalidPosition(result)
        }
        return CGPoint(x: x, y: y)
    }

    public func restorePosition(itemName: String, position: CGPoint) async throws {
        let name = Self.escape(itemName)
        let x = Double(position.x).description
        let y = Double(position.y).description
        let script = """
        tell application "Finder"
            set desktop position of item "\(name)" of desktop to {\(x), \(y)}
        end tell
        """
        // Finder may briefly omit an item immediately after its hidden flag is cleared.
        for attempt in 0...10 {
            do {
                _ = try await runner.run(script)
                return
            } catch let error as AppleScriptRunError where error.number == -1728 && attempt < 10 {
                try await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
