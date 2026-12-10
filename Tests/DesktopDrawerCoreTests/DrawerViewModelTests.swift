import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("DrawerViewModelTests")
struct DrawerViewModelTests {
    @Test("Filtering is case-insensitive and folders sort before files")
    func filteringAndOrdering() async {
        let opener = RecordingItemOpener()
        let items = [
            makeItem("zebra.txt", directory: false),
            makeItem("Alpha Folder", directory: true),
            makeItem("alpha.txt", directory: false)
        ]
        let model = DrawerViewModel(items: items, opener: opener)

        #expect(await model.filteredItems().map(\.name) == ["Alpha Folder", "alpha.txt", "zebra.txt"])
        await model.setQuery("ALPHA")
        #expect(await model.filteredItems().map(\.name) == ["Alpha Folder", "alpha.txt"])
    }

    @Test("Opening delegates the selected URL")
    func opensItem() async throws {
        let opener = RecordingItemOpener()
        let item = makeItem("Open.txt", directory: false)
        let model = DrawerViewModel(items: [item], opener: opener)

        try await model.open(itemID: item.id)

        #expect(await opener.openedURL() == item.url)
    }

    private func makeItem(_ name: String, directory: Bool) -> DrawerItem {
        DrawerItem(id: UUID(), name: name, url: URL(fileURLWithPath: "/tmp/\(name)"), isDirectory: directory, modificationDate: nil)
    }
}

private actor RecordingItemOpener: ItemOpening {
    private var url: URL?
    func open(_ url: URL) async throws { self.url = url }
    func openedURL() -> URL? { url }
}
