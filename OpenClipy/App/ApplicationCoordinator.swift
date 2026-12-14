import AppKit

final class ApplicationCoordinator {
    private let environment: ApplicationEnvironment
    private let menuBarController: MenuBarController
    private let managerWindowController: ManagerWindowController
    private let popupController: QuickPopupController
    private let mainMenuController = MainMenuController()
    private var settingsWindowController: SettingsWindowController?
    private var monitoringSubscription: EventSubscription?
    private var historySubscription: EventSubscription?
    private var workspaceObserver: NSObjectProtocol?
    private var pasteTargetBundleIdentifier: String?

    private(set) var isRunning = false

    init(
        environment: ApplicationEnvironment,
        menuBarController: MenuBarController = MenuBarController()
    ) {
        self.environment = environment
        self.menuBarController = menuBarController
        self.managerWindowController = ManagerWindowController(
            history: environment.history,
            writer: environment.clipboardWriter,
            attachments: environment.storage.attachments,
            logger: environment.logger,
            events: environment.events,
            organization: environment.organization,
            paste: environment.paste,
            quickActions: environment.quickActions,
            historySettings: environment.settings,
            shortcuts: environment.shortcuts,
            settings: environment.settings,
            itemShortcuts: environment.itemShortcuts,
            dropImporter: environment.history
        )
        self.popupController = QuickPopupController(
            history: environment.history,
            search: environment.search,
            paste: environment.paste,
            actions: environment.history,
            writer: environment.clipboardWriter,
            attachments: environment.storage.attachments,
            logger: environment.logger,
            events: environment.events,
            settings: environment.settings,
            permission: SystemPastePermission(),
            tags: environment.organization,
            importer: environment.history
        )
        self.popupController.onOpenLibrary = { [weak self] in
            self?.showManager()
        }
    }

    func start() {
        guard !isRunning else {
            return
        }

        isRunning = true
        menuBarController.onOpenPopup = { [weak self] in
            self?.showPopup()
        }
        menuBarController.onOpenManager = { [weak self] in
            self?.showManager()
        }
        menuBarController.onOpenSettings = { [weak self] in
            self?.showSettings()
        }
        menuBarController.onToggleMonitoring = { [weak self] in
            self?.toggleMonitoring()
        }
        menuBarController.onQuit = {
            NSApp.terminate(nil)
        }
        menuBarController.install()
        mainMenuController.onShowPopup = { [weak self] in
            self?.showPopup()
        }
        mainMenuController.onShowManager = { [weak self] in
            self?.showManager()
        }
        mainMenuController.onShowSettings = { [weak self] in
            self?.showSettings()
        }
        mainMenuController.install()
        monitoringSubscription = environment.events.subscribe { [weak self] event in
            guard event == .configurationChanged else {
                return
            }
            DispatchQueue.main.async {
                self?.applyConfigurationToUI()
            }
        }
        applyConfigurationToUI()
        _ = environment.shortcuts.registerAll { [weak self] action in
            switch action {
            case .showPopup:
                self?.showPopup()
            case .showManager:
                self?.showManager()
            }
        }
        environment.itemShortcuts.start { [weak self] id in
            self?.pasteItem(id)
        }
        environment.itemShortcuts.refresh()
        historySubscription = environment.events.subscribe { [weak self] event in
            guard event == .historyChanged else {
                return
            }
            DispatchQueue.main.async {
                self?.environment.itemShortcuts.refresh()
            }
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication,
                let bundleIdentifier = application.bundleIdentifier,
                bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }
            self?.pasteTargetBundleIdentifier = bundleIdentifier
        }
    }

    func stop() {
        guard isRunning else {
            return
        }

        isRunning = false
        monitoringSubscription?.cancel()
        monitoringSubscription = nil
        historySubscription?.cancel()
        historySubscription = nil
        if let workspaceObserver = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        workspaceObserver = nil
        environment.shortcuts.unregisterAll()
        environment.itemShortcuts.unregisterAll()
        environment.capturePipeline.stop()
        environment.screenshotMonitor.stop()
        settingsWindowController?.close()
        settingsWindowController = nil
        popupController.hide()
        menuBarController.uninstall()
        mainMenuController.uninstall()
        managerWindowController.close()
    }

    func showPopup() {
        popupController.show()
    }

    private func pasteItem(_ id: UUID) {
        guard let item = try? environment.history.item(id: id) else {
            return
        }
        try? environment.paste.paste(
            item,
            targetBundleIdentifier: pasteTargetBundleIdentifier
        )
    }

    func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                settings: environment.settings,
                shortcuts: environment.shortcuts,
                historyClearer: environment.history,
                logger: environment.logger
            )
        }
        settingsWindowController?.showWindow(nil)
    }

    private func toggleMonitoring() {
        var settings = environment.settings.current()
        settings.monitoringEnabled.toggle()

        do {
            try environment.settings.update(settings)
        } catch {
            environment.logger.log(
                LogEvent(
                    category: "privacy",
                    name: "monitoring_toggle_failed",
                    level: .error,
                    values: ["operation": .identifier("update_settings")]
                )
            )
        }
    }

    private func applyConfigurationToUI() {
        let settings = environment.settings.current()
        menuBarController.setMonitoringEnabled(settings.monitoringEnabled)
        syncMonitoringFromSettings()
        syncScreenshotMonitoring()
    }

    private func syncScreenshotMonitoring() {
        let settings = environment.settings.current()
        let shouldRun = settings.monitoringEnabled && settings.captureScreenshots
        if shouldRun {
            environment.screenshotMonitor.start()
        } else {
            environment.screenshotMonitor.stop()
        }
    }

    private func syncMonitoringFromSettings() {
        if environment.settings.current().monitoringEnabled {
            if !environment.capturePipeline.isRunning {
                environment.capturePipeline.start()
            }
        } else if environment.capturePipeline.isRunning {
            environment.capturePipeline.stop()
        }
    }

    func showManager() {
        NSApp.activate(ignoringOtherApps: true)
        managerWindowController.showWindow(nil)
        managerWindowController.window?.makeKeyAndOrderFront(nil)
    }
}
