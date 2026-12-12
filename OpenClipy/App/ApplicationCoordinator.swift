import AppKit

final class ApplicationCoordinator {
    private let menuBarController: MenuBarController
    private let managerWindowController: ManagerWindowController

    private(set) var isRunning = false

    init(
        menuBarController: MenuBarController = MenuBarController(),
        managerWindowController: ManagerWindowController = ManagerWindowController()
    ) {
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
    }

    func stop() {
        guard isRunning else {
            return
        }

        isRunning = false
        menuBarController.uninstall()
        managerWindowController.close()
    }

    func showManager() {
        NSApp.activate(ignoringOtherApps: true)
        managerWindowController.showWindow(nil)
        managerWindowController.window?.makeKeyAndOrderFront(nil)
    }
}
