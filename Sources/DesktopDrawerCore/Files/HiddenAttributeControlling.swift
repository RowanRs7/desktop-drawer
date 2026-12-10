import Foundation

public protocol HiddenAttributeControlling: Sendable {
    func setHidden(_ hidden: Bool, for url: URL) async throws
    func isHidden(_ url: URL) async throws -> Bool
}
