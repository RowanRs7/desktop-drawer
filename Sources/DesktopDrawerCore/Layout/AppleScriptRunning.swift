import AppKit
import Foundation

public protocol AppleScriptRunning: Sendable {
    func run(_ source: String) async throws -> String
}

public struct AppleScriptRunError: Error, Equatable, Sendable {
    public let message: String
    public let number: Int

    public init(message: String, number: Int) {
        self.message = message
        self.number = number
    }
}

public struct LiveAppleScriptRunner: AppleScriptRunning {
    public init() {}

    public func run(_ source: String) async throws -> String {
        try await MainActor.run {
            guard let script = NSAppleScript(source: source) else {
                throw AppleScriptRunError(message: "Unable to compile AppleScript", number: -1)
            }
            var details: NSDictionary?
            let result = script.executeAndReturnError(&details)
            if let details {
                let message = details[NSAppleScript.errorMessage] as? String ?? "AppleScript failed"
                let number = (details[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? -1
                throw AppleScriptRunError(message: message, number: number)
            }
            return result.stringValue ?? ""
        }
    }
}
