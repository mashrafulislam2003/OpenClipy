import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: ApplicationCoordinator?
    private var environment: ApplicationEnvironment?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let environment = try ApplicationEnvironment.live()
            self.environment = environment

            environment.logger.log(
                LogEvent(
                    category: "lifecycle",
                    name: "application_launched",
                    level: .info,
                    values: [
                        "version": .identifier(environment.configuration.info.version)
                    ]
                )
            )

            environment.logger.log(
                LogEvent(
                    category: "permission",
                    name: "accessibility_checked",
                    level: .info,
                    values: [
                        "trusted": .flag(SystemPastePermission().isTrusted),
                        "bundle": .identifier(environment.configuration.bundleIdentifier),
                        "path": .identifier(Bundle.main.bundlePath)
                    ]
                )
            )

            let coordinator = ApplicationCoordinator(environment: environment)
            coordinator.start()
            self.coordinator = coordinator

            environment.events.publish(.applicationLaunched)
        } catch {
            NSLog("OpenClipy failed to start: %@", String(describing: error))
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
        coordinator = nil
        environment = nil
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
