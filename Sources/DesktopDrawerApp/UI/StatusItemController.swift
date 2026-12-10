import AppKit
import DesktopDrawerCore

@MainActor
final class StatusItemController: NSObject {
    private var statusItem: NSStatusItem?
    private var onToggle: () -> Void = {}
    private var onOpenDrawer: () -> Void = {}

    func setHandlers(onToggle: @escaping () -> Void, onOpenDrawer: @escaping () -> Void) {
        self.onToggle = onToggle
        self.onOpenDrawer = onOpenDrawer
    }

    func start() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "tray.2.fill", accessibilityDescription: "桌面抽屉")
        item.button?.toolTip = "Desktop Drawer"
        let menu = NSMenu()
        let toggle = NSMenuItem(title: "收起 / 恢复桌面", action: #selector(toggleVisibility), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        let drawer = NSMenuItem(title: "打开桌面抽屉", action: #selector(openDrawer), keyEquivalent: "")
        drawer.target = self
        menu.addItem(drawer)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 Desktop Drawer", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }

    @objc private func toggleVisibility() { onToggle() }
    @objc private func openDrawer() { onOpenDrawer() }
    @objc private func quit() { NSApp.terminate(nil) }
}
