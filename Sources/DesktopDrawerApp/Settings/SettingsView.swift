import AppKit

@MainActor
final class SettingsViewController: NSViewController {
    private let login = LoginItemController()
    private lazy var checkbox = NSButton(checkboxWithTitle: "登录时启动 Desktop Drawer",
                                         target: self, action: #selector(changeLoginItem))

    override func loadView() {
        let stack = NSStackView(views: [checkbox])
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        view = stack
        preferredContentSize = NSSize(width: 300, height: 80)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        checkbox.state = login.isEnabled ? .on : .off
    }

    @objc private func changeLoginItem() {
        do { try login.setEnabled(checkbox.state == .on) }
        catch { NSAlert(error: error).runModal() }
        checkbox.state = login.isEnabled ? .on : .off
    }
}
