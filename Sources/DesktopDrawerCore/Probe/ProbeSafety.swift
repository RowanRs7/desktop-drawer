import Foundation

public enum ProbeSafetyError: Error, Equatable, Sendable {
    case outsideDesktop
    case unsafeName
}

public enum ProbeSafety {
    public static func validate(candidate: URL, desktopURL: URL) throws {
        let parent = candidate.deletingLastPathComponent().standardizedFileURL
        let desktop = desktopURL.standardizedFileURL

        guard parent == desktop else {
            throw ProbeSafetyError.outsideDesktop
        }

        guard candidate.lastPathComponent.hasPrefix("DesktopDrawer-Probe-") else {
            throw ProbeSafetyError.unsafeName
        }
    }
}
