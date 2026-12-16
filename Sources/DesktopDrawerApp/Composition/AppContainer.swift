import AppKit
import DesktopDrawerCore

extension DesktopRevealPresentation: DesktopRevealPresenting {}

@MainActor
final class AppContainer {
    let coordinator: DesktopSurfaceCoordinator
    private let legacyCoordinator: DesktopCoordinator
    let inventory: DesktopInventory
    let monitor: DirectoryDesktopMonitor
    let handleController: EdgeHandleController
    let drawerController: DrawerPanelController
    let statusItemController: StatusItemController
    private let permissionPresenter = PermissionPresenter()
    private var monitorTask: Task<Void, Never>?
    private var drawerItems: [DrawerItem] = []
    private var controlsStarted = false
    private var ready = false
    private var starting = false
    private let revealPresentation: DesktopRevealPresentation

    init() {
        let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        let supportRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "DesktopDrawer", directoryHint: .isDirectory)
        let store = FileStateStore(directoryURL: supportRoot)
        let scanner = LiveDesktopScanner(desktopURL: desktopURL)
        let presentation = DesktopRevealPresentation()
        self.revealPresentation = presentation
        self.legacyCoordinator = DesktopCoordinator(
            scanner: scanner,
            hiddenController: LiveHiddenAttributeController(),
            markerController: PersistentManagedMarkerController(
                directoryURL: supportRoot.appendingPathComponent("ManagedMarkers")
            ),
            store: store,
            positionProvider: FinderPositionProvider(),
            desktopURL: desktopURL,
            topologyProvider: LiveDisplayTopologyProvider(),
            presentation: presentation
        )
        let coordinator = DesktopSurfaceCoordinator(
            scanner: scanner,
            store: FileStateStore(directoryURL: supportRoot.appendingPathComponent("DisplayState")),
            positions: FinderPositionProvider(),
            surface: presentation
        )
        self.coordinator = coordinator
        self.monitor = DirectoryDesktopMonitor(directoryURL: desktopURL)
        self.inventory = DesktopInventory(scanner: scanner, store: store) {
            await coordinator.currentState()
        }
        self.drawerController = DrawerPanelController()
        self.statusItemController = StatusItemController()
        self.handleController = EdgeHandleController(
            stateProvider: { await coordinator.currentState() },
            onAction: { _, _ in }
        )

        drawerController.setItemsProvider { [weak self] in self?.drawerItems ?? [] }
        handleController.setActionHandler { [weak self] action, screen in
            guard let self else { return }
            switch action {
            case .toggleVisibility:
                Task { await self.toggleVisibility() }
            case .openDrawer:
                self.drawerController.toggle(on: screen)
            }
        }
        statusItemController.setHandlers(
            onToggle: { [weak self] in
                guard let self else { return }
                Task { await self.toggleVisibility() }
            },
            onOpenDrawer: { [weak self] in
                guard let self, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
                self.drawerController.show(on: screen)
            }
        )
    }

    func start() async {
        guard !starting else { return }
        starting = true
        defer { starting = false }
        if !controlsStarted {
            statusItemController.start()
            handleController.start()
            controlsStarted = true
        }
        do {
            // Restore only items owned by earlier flag-based releases.
            try await legacyCoordinator.recoverIfNeeded()
            let legacyState = await legacyCoordinator.currentState()
            if legacyState == .collapsed || legacyState == .recoveryRequired {
                try await legacyCoordinator.restore()
            }
            try await coordinator.recoverIfNeeded()
            try await refreshInventory()
            startMonitoring()
            ready = true
        } catch {
            permissionPresenter.present(error: error) { [weak self] in
                Task { await self?.start() }
            }
        }
    }

    private func toggleVisibility() async {
        guard ready else {
            await start()
            return
        }
        do {
            switch await coordinator.currentState() {
            case .expanded:
                revealPresentation.clear()
                try await coordinator.collapse()
            case .collapsed, .recoveryRequired:
                defer { revealPresentation.clear() }
                try await coordinator.restore()
            case .collapsing, .restoring:
                return
            }
            try await refreshInventory()
        } catch {
            permissionPresenter.present(error: error) { [weak self] in
                Task { await self?.toggleVisibility() }
            }
        }
    }

    private func startMonitoring() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            guard let self else { return }
            for await _ in monitor.events() {
                try? await self.refreshInventory()
                try? await self.coordinator.refreshIfCollapsed()
            }
        }
    }

    private func refreshInventory() async throws {
        try await inventory.refresh()
        drawerItems = await inventory.items().map { item in
            let values = try? item.url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
            return DrawerItem(
                id: item.id,
                name: item.url.lastPathComponent,
                url: item.url,
                isDirectory: values?.isDirectory == true,
                modificationDate: values?.contentModificationDate
            )
        }
        drawerController.refresh()
    }
}
