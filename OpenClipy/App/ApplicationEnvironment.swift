import Foundation

final class ApplicationEnvironment {
    let configuration: AppConfiguration
    let logger: Logging
    let preferences: Preferences
    let events: EventBus
    let clipboardReader: ClipboardReading
    let clipboardMonitor: ClipboardMonitoring
    let clipboardWriter: ClipboardItemWriting
    let paste: ClipboardPasting
    let search: ClipboardSearching
    let organization: ClipboardOrganizationService
    let quickActions: QuickActionProviding
    let historySettings: HistorySettingsProviding
    let shortcuts: GlobalShortcutService
    let storage: StorageStack
    let history: ClipboardHistoryService
    let capturePipeline: HistoryCapturePipeline

    init(
        configuration: AppConfiguration,
        logger: Logging,
        preferences: Preferences,
        clipboardReader: ClipboardReading,
        clipboardMonitor: ClipboardMonitoring,
        clipboardWriter: ClipboardItemWriting,
        paste: ClipboardPasting,
        search: ClipboardSearching,
        organization: ClipboardOrganizationService,
        quickActions: QuickActionProviding,
        historySettings: HistorySettingsProviding,
        shortcuts: GlobalShortcutService,
        storage: StorageStack,
        history: ClipboardHistoryService,
        capturePipeline: HistoryCapturePipeline,
        events: EventBus
    ) {
        self.configuration = configuration
        self.logger = logger
        self.preferences = preferences
        self.clipboardReader = clipboardReader
        self.clipboardMonitor = clipboardMonitor
        self.clipboardWriter = clipboardWriter
        self.paste = paste
        self.search = search
        self.organization = organization
        self.quickActions = quickActions
        self.historySettings = historySettings
        self.shortcuts = shortcuts
        self.storage = storage
        self.history = history
        self.capturePipeline = capturePipeline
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
        let events = EventBus()

        let clipboardReader = GeneralPasteboardReader()
        let clipboardMonitor = PasteboardMonitor(reader: clipboardReader, logger: logger)

        let storage = try StorageBootstrapper.open(
            location: configuration.storageLocation,
            fileManager: fileManager
        )
        let clipboardWriter = GeneralPasteboardWriter(attachments: storage.attachments)
        clipboardWriter.didWriteChangeCount = { [weak clipboardMonitor] changeCount in
            clipboardMonitor?.ignoreChange(changeCount: changeCount)
        }
        let paste = ClipboardPasteService(writer: clipboardWriter, logger: logger)
        let search = ClipboardSearchService(store: storage.repository)
        let organization = ClipboardOrganizationService(store: storage.repository, events: events)
        let quickActions = QuickActionService(attachments: storage.attachments)
        let shortcuts = GlobalShortcutService(
            registrar: CarbonHotKeyRegistrar(),
            preferences: preferences,
            logger: logger,
            events: events
        )

        let history = ClipboardHistoryService(
            store: storage.repository,
            attachments: storage.attachments,
            maintenance: storage.maintenance,
            retention: RetentionManager(policy: configuration.retentionPolicy),
            events: events,
            logger: logger
        )

        let historySettings = HistorySettingsService(
            preferences: preferences,
            history: history,
            events: events
        )
        try? history.applyRetentionPolicy(historySettings.currentSettings().retentionPolicy)

        let capturePipeline = HistoryCapturePipeline(
            monitor: clipboardMonitor,
            history: history,
            logger: logger
        )

        return ApplicationEnvironment(
            configuration: configuration,
            logger: logger,
            preferences: preferences,
            clipboardReader: clipboardReader,
            clipboardMonitor: clipboardMonitor,
            clipboardWriter: clipboardWriter,
            paste: paste,
            search: search,
            organization: organization,
            quickActions: quickActions,
            historySettings: historySettings,
            shortcuts: shortcuts,
            storage: storage,
            history: history,
            capturePipeline: capturePipeline,
            events: events
        )
    }
}
