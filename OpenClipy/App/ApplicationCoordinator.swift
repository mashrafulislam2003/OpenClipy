import AppKit

final class ApplicationCoordinator {
    private let environment: ApplicationEnvironment
    private let menuBarController: MenuBarController
    private let managerWindowController: ManagerWindowController
    private let popupController: QuickPopupController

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
            historySettings: environment.historySettings,
            shortcuts: environment.shortcuts
        )
        self.popupController = QuickPopupController(
            history: environment.history,
            search: environment.search,
            paste: environment.paste,
            writer: environment.clipboardWriter,
            attachments: environment.storage.attachments,
            logger: environment.logger,
            events: environment.events
        )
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
        menuBarController.onQuit = {
            NSApp.terminate(nil)
        }
        menuBarController.install()
        environment.capturePipeline.start()
        _ = environment.shortcuts.registerAll { [weak self] action in
            switch action {
            case .showPopup:
                self?.showPopup()
            case .showManager:
                self?.showManager()
            }
        }
    }

    func stop() {
        guard isRunning else {
            return
        }

        isRunning = false
        environment.shortcuts.unregisterAll()
        environment.capturePipeline.stop()
        popupController.hide()
        menuBarController.uninstall()
        managerWindowController.close()
    }

    func showPopup() {
        popupController.show()
    }

    func showManager() {
        NSApp.activate(ignoringOtherApps: true)
        managerWindowController.showWindow(nil)
        managerWindowController.window?.makeKeyAndOrderFront(nil)
    }
}
