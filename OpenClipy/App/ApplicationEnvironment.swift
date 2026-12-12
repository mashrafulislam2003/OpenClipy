import Foundation

final class ApplicationEnvironment {
    let configuration: AppConfiguration
    let logger: Logging
    let preferences: Preferences
    let events: EventBus

    init(
        configuration: AppConfiguration,
        logger: Logging,
        preferences: Preferences,
        events: EventBus = EventBus()
    ) {
        self.configuration = configuration
        self.logger = logger
        self.preferences = preferences
        self.events = events
    }

    static func live(
        bundle: Bundle = .main,
        fileManager: FileManager = .default,
        defaults: UserDefaults = .standard
    ) throws -> ApplicationEnvironment {
        let configuration = try AppConfiguration.live(bundle: bundle, fileManager: fileManager)
        let logger = OSLogLogger(subsystem: configuration.bundleIdentifier)
        let preferences = UserDefaultsPreferences(defaults: defaults)

        return ApplicationEnvironment(
            configuration: configuration,
            logger: logger,
            preferences: preferences
        )
    }
}
