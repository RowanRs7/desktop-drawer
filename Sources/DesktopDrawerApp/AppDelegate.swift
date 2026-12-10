import AppKit
import DesktopDrawerCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var container: AppContainer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let container = AppContainer()
        self.container = container
        Task { await container.start() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let screen = NSScreen.main {
            container?.drawerController.show(on: screen)
        }
        return true
    }
}
