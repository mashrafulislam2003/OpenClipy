import Foundation

final class ApplicationEnvironment {
    let configuration: AppConfiguration
    let logger: Logging
    let preferences: Preferences
    let events: EventBus
    let clipboardReader: ClipboardReading
    let clipboardMonitor: ClipboardMonitoring
    let clipboardProcessing: ClipboardContentProcessingService

    init(
        configuration: AppConfiguration,
        logger: Logging,
        preferences: Preferences,
        clipboardReader: ClipboardReading,
        clipboardMonitor: ClipboardMonitoring,
        clipboardProcessing: ClipboardContentProcessingService,
        events: EventBus = EventBus()
    ) {
        self.configuration = configuration
        self.logger = logger
        self.preferences = preferences
        self.clipboardReader = clipboardReader
        self.clipboardMonitor = clipboardMonitor
        self.clipboardProcessing = clipboardProcessing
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
        let clipboardReader = GeneralPasteboardReader()
        let clipboardMonitor = PasteboardMonitor(reader: clipboardReader, logger: logger)
        let clipboardProcessing = ClipboardContentProcessingService()

        return ApplicationEnvironment(
            configuration: configuration,
            logger: logger,
            preferences: preferences,
            clipboardReader: clipboardReader,
            clipboardMonitor: clipboardMonitor,
            clipboardProcessing: clipboardProcessing
        )
    }
}
