import AppKit
import DesktopDrawerCore
import SwiftUI

@MainActor
final class EdgeHandleController: NSObject {
    private let stateProvider: @Sendable () async -> DesktopVisibilityState
    private var onAction: (HandleAction, NSScreen) -> Void
    private var panels: [EdgeHandlePanel] = []

    init(
        stateProvider: @escaping @Sendable () async -> DesktopVisibilityState,
        onAction: @escaping (HandleAction, NSScreen) -> Void
    ) {
        self.stateProvider = stateProvider
        self.onAction = onAction
    }

    func setActionHandler(_ handler: @escaping (HandleAction, NSScreen) -> Void) {
        onAction = handler
    }

    func start() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        rebuildPanels()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func screenParametersChanged() {
        rebuildPanels()
    }

    private func rebuildPanels() {
        panels.forEach { $0.close() }
        panels = NSScreen.screens.map(makePanel)
    }

    private func makePanel(for screen: NSScreen) -> EdgeHandlePanel {
        let frame = EdgePlacementCalculator().frame(in: screen.visibleFrame)
        let panel = EdgeHandlePanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.setFrame(frame, display: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.contentView = NSHostingView(
            rootView: EdgeHandleView(
                onAction: { [weak self, weak screen] action in
                    guard let self, let screen else { return }
                    self.onAction(action, screen)
                },
                canRestore: { [stateProvider] in
                    let state = await stateProvider()
                    return state == .collapsed || state == .recoveryRequired
                },
                onRestore: { [weak self, weak screen] in
                    guard let self, let screen else { return }
                    self.onAction(.toggleVisibility, screen)
                }
            )
        )
        panel.orderFrontRegardless()
        return panel
    }
}
