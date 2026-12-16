import AppKit
import DesktopDrawerCore
import SwiftUI

struct DrawerView: View {
    var items: [DrawerItem]
    let onClose: () -> Void
    let onOpen: (URL) -> Void

    var body: some View {
        VStack(alignment: .trailing) {
            Button("关闭抽屉", action: onClose)
                .keyboardShortcut(.cancelAction)
                .padding([.top, .trailing], 12)
            DrawerRepresentable(items: items, onOpen: onOpen)
        }
    }
}

private struct DrawerRepresentable: NSViewRepresentable {
    let items: [DrawerItem]
    let onOpen: (URL) -> Void

    func makeNSView(context: Context) -> DrawerContentView {
        DrawerContentView(items: items, onOpen: onOpen)
    }

    func updateNSView(_ nsView: DrawerContentView, context: Context) {
        nsView.update(items: items)
    }
}

@MainActor
private final class DrawerContentView: NSView, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private var allItems: [DrawerItem]
    private var visibleItems: [DrawerItem]
    private let onOpen: (URL) -> Void
    private let search = NSSearchField()
    private let table = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "No collected desktop items")

    init(items: [DrawerItem], onOpen: @escaping (URL) -> Void) {
        self.allItems = items
        self.visibleItems = items
        self.onOpen = onOpen
        super.init(frame: .zero)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 38
        table.delegate = self
        table.dataSource = self
        table.doubleAction = #selector(openSelected)
        table.target = self
        search.delegate = self
        search.placeholderString = "Search desktop items"
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        let stack = NSStackView(views: [search, scroll, emptyLabel])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 240)
        ])
        refreshVisibility()
    }

    required init?(coder: NSCoder) { nil }

    func update(items: [DrawerItem]) { allItems = items; filter() }
    func controlTextDidChange(_ obj: Notification) { filter() }
    func numberOfRows(in tableView: NSTableView) -> Int { visibleItems.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = visibleItems[row]
        let cell = NSTableCellView()
        let icon = NSImageView(image: NSWorkspace.shared.icon(forFile: item.url.path))
        let label = NSTextField(labelWithString: item.name)
        let stack = NSStackView(views: [icon, label])
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 28), icon.heightAnchor.constraint(equalToConstant: 28),
            stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func filter() {
        let query = search.stringValue
        visibleItems = allItems.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        table.reloadData()
        refreshVisibility()
    }

    private func refreshVisibility() { emptyLabel.isHidden = !visibleItems.isEmpty; table.isHidden = visibleItems.isEmpty }
    @objc private func openSelected() { guard table.clickedRow >= 0 else { return }; onOpen(visibleItems[table.clickedRow].url) }
}
