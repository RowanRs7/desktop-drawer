import AppKit
import DesktopDrawerCore
import SwiftUI

private final class DrawerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class DrawerPanelController {
    private var panel: NSPanel?
    private var items: () -> [DrawerItem]

    init(items: @escaping () -> [DrawerItem] = { [] }) { self.items = items }

    func setItemsProvider(_ provider: @escaping () -> [DrawerItem]) { items = provider }

    func refresh() {
        guard let hosting = panel?.contentView as? NSHostingView<DrawerView> else { return }
        var view = hosting.rootView
        view.items = items()
        hosting.rootView = view
    }

    func toggle(on screen: NSScreen) {
        if let panel, panel.isVisible { panel.orderOut(nil); return }
        show(on: screen)
    }

    func show(on screen: NSScreen) {
        let width = min(520, max(360, screen.visibleFrame.width * 0.34))
        let finalFrame = CGRect(x: screen.visibleFrame.maxX - width, y: screen.visibleFrame.minY, width: width, height: screen.visibleFrame.height)
        let startFrame = finalFrame.offsetBy(dx: width, dy: 0)
        let panel = self.panel ?? DrawerPanel(contentRect: startFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.setFrame(startFrame, display: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .windowBackgroundColor.withAlphaComponent(0.96)
        panel.contentView = NSHostingView(rootView: DrawerView(items: items(), onClose: { [weak panel] in
            panel?.orderOut(nil)
        }, onOpen: { NSWorkspace.shared.open($0) }))
        panel.orderFrontRegardless()
        self.panel = panel
        panel.animator().setFrame(finalFrame, display: true)
    }
}
