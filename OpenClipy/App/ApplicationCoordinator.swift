import AppKit

final class ApplicationCoordinator {
    private let environment: ApplicationEnvironment
    private let menuBarController: MenuBarController
    private let managerWindowController: ManagerWindowController

    private(set) var isRunning = false

    init(
        environment: ApplicationEnvironment,
        menuBarController: MenuBarController = MenuBarController(),
        managerWindowController: ManagerWindowController = ManagerWindowController()
    ) {
        self.environment = environment
        self.menuBarController = menuBarController
        self.managerWindowController = managerWindowController
    }

    func start() {
        guard !isRunning else {
            return
        }

        isRunning = true
        menuBarController.onOpenManager = { [weak self] in
            self?.showManager()
        }
        menuBarController.onQuit = {
            NSApp.terminate(nil)
        }
        menuBarController.install()
        environment.capturePipeline.start()
    }

    func stop() {
        guard isRunning else {
            return
        }

        isRunning = false
        environment.capturePipeline.stop()
        menuBarController.uninstall()
        managerWindowController.close()
    }

    func showManager() {
        NSApp.activate(ignoringOtherApps: true)
        managerWindowController.showWindow(nil)
        managerWindowController.window?.makeKeyAndOrderFront(nil)
    }
}
