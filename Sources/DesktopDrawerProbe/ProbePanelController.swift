import AppKit

@MainActor
final class ProbePanelController: NSObject {
    private var panels: [NSPanel] = []
    private var result: Bool?
    private var timeoutTimer: Timer?

    func run(timeout: TimeInterval = 120) -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }

        let size = NSSize(width: 320, height: 132)
        panels = screens.map { screen in
            let visibleFrame = screen.visibleFrame
            let origin = NSPoint(
                x: visibleFrame.maxX - size.width - 12,
                y: visibleFrame.midY - size.height / 2
            )

            let panel = NSPanel(
                contentRect: NSRect(origin: origin, size: size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.contentView = makeContentView(size: size)
            panel.orderFrontRegardless()

            fputs(
                "panel-diagnostics: appRunning=\(NSApp.isRunning) active=\(NSApp.isActive) " +
                "policy=\(NSApp.activationPolicy().rawValue) screens=\(screens.count) " +
                "windowNumber=\(panel.windowNumber) visible=\(panel.isVisible) " +
                "frame=\(NSStringFromRect(panel.frame))\n",
                stderr
            )
            return panel
        }

        timeoutTimer = Timer.scheduledTimer(
            timeInterval: timeout,
            target: self,
            selector: #selector(markTimedOut),
            userInfo: nil,
            repeats: false
        )
        NSApp.run()

        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        timeoutTimer?.invalidate()
        timeoutTimer = nil
        return result ?? false
    }

    private func makeContentView(size: NSSize) -> NSView {
        let content = NSView(frame: NSRect(origin: .zero, size: size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.96).cgColor
        content.layer?.cornerRadius = 16
        content.layer?.borderWidth = 1
        content.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.45).cgColor

        let title = NSTextField(labelWithString: "Desktop Drawer · Space 面板探针")
        title.frame = NSRect(x: 20, y: 88, width: 280, height: 22)
        title.font = .boldSystemFont(ofSize: 15)
        title.alignment = .center

        let message = NSTextField(labelWithString: "切换 Space 或全屏应用；若此面板始终可见，请点“通过”。")
        message.frame = NSRect(x: 18, y: 56, width: 284, height: 30)
        message.font = .systemFont(ofSize: 12)
        message.textColor = .secondaryLabelColor
        message.alignment = .center
        message.lineBreakMode = .byWordWrapping
        message.maximumNumberOfLines = 2

        let pass = NSButton(title: "通过", target: self, action: #selector(markPassed))
        pass.frame = NSRect(x: 76, y: 16, width: 80, height: 30)
        pass.bezelStyle = .rounded

        let fail = NSButton(title: "失败", target: self, action: #selector(markFailed))
        fail.frame = NSRect(x: 164, y: 16, width: 80, height: 30)
        fail.bezelStyle = .rounded

        content.addSubview(title)
        content.addSubview(message)
        content.addSubview(pass)
        content.addSubview(fail)
        return content
    }

    @objc private func markPassed() {
        finish(with: true)
    }

    @objc private func markFailed() {
        finish(with: false)
    }

    @objc private func markTimedOut() {
        finish(with: false)
    }

    private func finish(with result: Bool) {
        guard self.result == nil else { return }
        self.result = result
        NSApp.stop(nil)
    }
}
