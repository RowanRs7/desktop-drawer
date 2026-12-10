import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("ProbeSafetyTests")
struct ProbeSafetyTests {
    @Test("A non-probe Desktop item is rejected")
    func rejectsNonProbeDesktopItem() {
        let desktop = URL(fileURLWithPath: "/tmp/Desktop", isDirectory: true)
        let candidate = desktop.appending(path: "report.pdf")

        #expect(throws: ProbeSafetyError.unsafeName) {
            try ProbeSafety.validate(candidate: candidate, desktopURL: desktop)
        }
    }

    @Test("An owned probe name directly inside Desktop is accepted")
    func acceptsOwnedProbeName() throws {
        let desktop = URL(fileURLWithPath: "/tmp/Desktop", isDirectory: true)
        let candidate = desktop.appending(path: "DesktopDrawer-Probe-123.txt")

        try ProbeSafety.validate(candidate: candidate, desktopURL: desktop)
    }

    @Test("An owned probe name outside Desktop is rejected")
    func rejectsProbeOutsideDesktop() {
        let desktop = URL(fileURLWithPath: "/tmp/Desktop", isDirectory: true)
        let candidate = URL(fileURLWithPath: "/tmp/DesktopDrawer-Probe-123.txt")

        #expect(throws: ProbeSafetyError.outsideDesktop) {
            try ProbeSafety.validate(candidate: candidate, desktopURL: desktop)
        }
    }
}
