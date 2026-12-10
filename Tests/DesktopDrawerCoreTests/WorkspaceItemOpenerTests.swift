import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("WorkspaceItemOpenerTests")
struct WorkspaceItemOpenerTests {
    @Test("The opener delegates the exact URL to the workspace")
    func delegatesURL() async throws {
        let workspace = FakeWorkspaceOpening()
        let opener = WorkspaceItemOpener(workspace: workspace)
        let url = URL(fileURLWithPath: "/tmp/Report.pdf")

        try await opener.open(url)

        #expect(await workspace.openedURL() == url)
    }
}

private actor FakeWorkspaceOpening: WorkspaceOpening {
    private var url: URL?
    func open(_ url: URL) async -> Bool { self.url = url; return true }
    func openedURL() -> URL? { url }
}
