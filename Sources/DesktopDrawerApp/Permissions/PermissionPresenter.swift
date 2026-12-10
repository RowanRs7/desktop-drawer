import AppKit
import DesktopDrawerCore

@MainActor
final class PermissionPresenter {
    enum FailureKind {
        case desktopAccess
        case finderAutomation
        case recovery
    }

    func classify(_ error: Error) -> FailureKind {
        let value = error as NSError
        if (error as? AppleScriptRunError)?.number == -1743 { return .finderAutomation }
        if value.domain == NSOSStatusErrorDomain && value.code == -1743 { return .finderAutomation }
        if value.domain == NSCocoaErrorDomain && [257, 513].contains(value.code) { return .desktopAccess }
        return .recovery
    }

    func present(error: Error, retry: @escaping () -> Void) {
        let alert = NSAlert()
        switch classify(error) {
        case .desktopAccess:
            alert.messageText = "Desktop access is required"
            alert.informativeText = "Allow Desktop Drawer to access your Desktop, then retry. Full Disk Access is not required."
        case .finderAutomation:
            alert.messageText = "Finder automation is required"
            alert.informativeText = "Allow Desktop Drawer to control Finder so icon positions can be restored. Accessibility access is not required."
        case .recovery:
            alert.messageText = "Desktop recovery needs attention"
            alert.informativeText = error.localizedDescription
        }
        alert.addButton(withTitle: "Retry")
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Quit")
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertFirstButtonReturn { retry() }
        else if response == .alertSecondButtonReturn {
            let pane = classify(error) == .finderAutomation ? "Privacy_Automation" : "Privacy_FilesAndFolders"
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
        } else { NSApp.terminate(nil) }
    }
}
