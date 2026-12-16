import AppKit
import DesktopDrawerCore
import SwiftUI

struct EdgeHandleView: View {
    let onAction: (HandleAction) -> Void
    let canRestore: () async -> Bool
    let onRestore: () -> Void

    var body: some View {
        HandleRepresentable(onAction: onAction, canRestore: canRestore, onRestore: onRestore)
    }
}

private struct HandleRepresentable: NSViewRepresentable {
    let onAction: (HandleAction) -> Void
    let canRestore: () async -> Bool
    let onRestore: () -> Void

    func makeNSView(context: Context) -> HandleNSView {
        HandleNSView(onAction: onAction, canRestore: canRestore, onRestore: onRestore)
    }

    func updateNSView(_ nsView: HandleNSView, context: Context) {}
}

@MainActor
private final class HandleNSView: NSView {
    private let onAction: (HandleAction) -> Void
    private let canRestore: () async -> Bool
    private let onRestore: () -> Void
    private var interpreter = HandleInteractionInterpreter()
    private var pressed = false { didSet { needsDisplay = true } }
    private var settingsWindow: NSWindow?

    init(
        onAction: @escaping (HandleAction) -> Void,
        canRestore: @escaping () async -> Bool,
        onRestore: @escaping () -> Void
    ) {
        self.onAction = onAction
        self.canRestore = canRestore
        self.onRestore = onRestore
        super.init(frame: .zero)
        wantsLayer = true
        let icon = NSImageView()
        icon.image = Bundle.main.url(forResource: "DrawerIcon", withExtension: "png")
            .flatMap { NSImage(contentsOf: $0) } ?? NSImage(
            systemSymbolName: "tray.2.fill",
            accessibilityDescription: "桌面抽屉"
        )?.withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 21),
            icon.heightAnchor.constraint(equalToConstant: 25)
        ])
        toolTip = "单击收起或恢复桌面，向左拖动打开抽屉"
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // The inset tab keeps the full edge gesture target but occupies less of the desktop.
        let frame = NSRect(x: bounds.minX + 0.5, y: bounds.midY - 20,
                           width: bounds.width + 8, height: 40)
        let tab = NSBezierPath(roundedRect: frame, xRadius: 9, yRadius: 9)
        let top = pressed
            ? NSColor(srgbRed: 0.16, green: 0.31, blue: 0.32, alpha: 1)
            : NSColor(srgbRed: 0.23, green: 0.31, blue: 0.33, alpha: 1)
        let base = NSColor(srgbRed: 0.11, green: 0.15, blue: 0.18, alpha: 1)
        NSGradient(starting: top, ending: base)?.draw(in: tab, angle: -90)
        NSColor.white.withAlphaComponent(0.38).setStroke()
        tab.lineWidth = 1
        tab.stroke()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        interpreter.begin(at: convert(event.locationInWindow, from: nil))
        pressed = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            pressed = false
        }
        if let action = interpreter.end(at: convert(event.locationInWindow, from: nil)) {
            onAction(action)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        Task { showMenu(with: event, restoreEnabled: await canRestore()) }
    }

    private func showMenu(with event: NSEvent, restoreEnabled: Bool) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let restore = NSMenuItem(title: "Restore All", action: #selector(restoreAll), keyEquivalent: "")
        restore.target = self
        restore.isEnabled = restoreEnabled
        menu.addItem(restore)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let quit = NSMenuItem(title: "Quit Desktop Drawer", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func restoreAll() {
        Task { if await canRestore() { onRestore() } }
    }
    @objc private func openSettings() {
        let window = settingsWindow ?? NSWindow(contentViewController: SettingsViewController())
        window.title = "Desktop Drawer"
        window.isReleasedWhenClosed = false
        settingsWindow = window
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
