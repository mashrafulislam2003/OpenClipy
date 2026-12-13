import Foundation

final class SettingsService: SettingsConfiguring, CaptureExclusionsProviding {
    private let preferences: Preferences
    private let history: RetentionPolicyUpdating?
    private let events: EventPublishing?

    private enum Keys {
        static let monitoringEnabled = "settings.monitoringEnabled"
        static let maximumHistoryItems = "history.maximumItemCount"
        static let retentionDays = "history.maximumAgeDays"
        static let excludedBundleIdentifiers = "settings.excludedBundleIdentifiers"
        static let excludedContentTypes = "settings.excludedContentTypes"
        static let popupItemLimit = "settings.popupItemLimit"
        static let popupClosesAfterSelection = "settings.popupClosesAfterSelection"
        static let compactRows = "settings.compactRows"
        static let sensitiveContentFilteringEnabled = "settings.sensitiveContentFilteringEnabled"
        static let captureScreenshots = "settings.captureScreenshots"
    }

    private let itemRange = 1...10_000
    private let dayRange = 1...365
    private let popupRange = 1...500

    init(
        preferences: Preferences,
        history: RetentionPolicyUpdating? = nil,
        events: EventPublishing? = nil
    ) {
        self.preferences = preferences
        self.history = history
        self.events = events
    }

    func current() -> AppSettings {
        var settings = AppSettings.default

        settings.monitoringEnabled = preferences.bool(forKey: Keys.monitoringEnabled)
            ?? AppSettings.default.monitoringEnabled

        settings.maximumHistoryItems = validatedInteger(
            preferences.integer(forKey: Keys.maximumHistoryItems),
            range: itemRange,
            fallback: AppSettings.default.maximumHistoryItems
        )
        settings.retentionDays = validatedInteger(
            preferences.integer(forKey: Keys.retentionDays),
            range: dayRange,
            fallback: AppSettings.default.retentionDays
        )
        settings.popupItemLimit = validatedInteger(
            preferences.integer(forKey: Keys.popupItemLimit),
            range: popupRange,
            fallback: AppSettings.default.popupItemLimit
        )
        settings.popupClosesAfterSelection = preferences.bool(forKey: Keys.popupClosesAfterSelection)
            ?? AppSettings.default.popupClosesAfterSelection
        settings.compactRows = preferences.bool(forKey: Keys.compactRows)
            ?? AppSettings.default.compactRows
        settings.sensitiveContentFilteringEnabled = preferences.bool(
            forKey: Keys.sensitiveContentFilteringEnabled
        ) ?? AppSettings.default.sensitiveContentFilteringEnabled
        settings.captureScreenshots = preferences.bool(forKey: Keys.captureScreenshots)
            ?? AppSettings.default.captureScreenshots

        settings.excludedBundleIdentifiers = Set(
            splitList(preferences.string(forKey: Keys.excludedBundleIdentifiers))
        )
        settings.excludedContentTypes = Set(
            splitList(preferences.string(forKey: Keys.excludedContentTypes))
                .compactMap { ClipboardContentType(rawValue: $0) }
        )

        return settings
    }

    func update(_ settings: AppSettings) throws {
        let trimmedBundles = try validate(settings)

        preferences.set(settings.monitoringEnabled, forKey: Keys.monitoringEnabled)
        preferences.set(settings.maximumHistoryItems, forKey: Keys.maximumHistoryItems)
        preferences.set(settings.retentionDays, forKey: Keys.retentionDays)
        preferences.set(settings.popupItemLimit, forKey: Keys.popupItemLimit)
        preferences.set(settings.popupClosesAfterSelection, forKey: Keys.popupClosesAfterSelection)
        preferences.set(settings.compactRows, forKey: Keys.compactRows)
        preferences.set(
            settings.sensitiveContentFilteringEnabled,
            forKey: Keys.sensitiveContentFilteringEnabled
        )
        preferences.set(settings.captureScreenshots, forKey: Keys.captureScreenshots)
        preferences.set(
            trimmedBundles.sorted().joined(separator: "\n"),
            forKey: Keys.excludedBundleIdentifiers
        )
        preferences.set(
            settings.excludedContentTypes.map { $0.rawValue }.sorted().joined(separator: "\n"),
            forKey: Keys.excludedContentTypes
        )

        try history?.applyRetentionPolicy(settings.retentionPolicy)
        events?.publish(.configurationChanged)
    }

    func currentExclusions() -> CaptureExclusions {
        let settings = current()
        return CaptureExclusions(
            bundleIdentifiers: settings.excludedBundleIdentifiers,
            contentTypes: settings.excludedContentTypes
        )
    }

    private func validate(_ settings: AppSettings) throws -> Set<String> {
        guard itemRange.contains(settings.maximumHistoryItems) else {
            throw SettingsError.invalidHistoryItems
        }
        guard dayRange.contains(settings.retentionDays) else {
            throw SettingsError.invalidRetentionDays
        }
        guard popupRange.contains(settings.popupItemLimit) else {
            throw SettingsError.invalidPopupItemLimit
        }

        var trimmed: Set<String> = []
        for identifier in settings.excludedBundleIdentifiers {
            let value = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty,
                  !value.contains(" "),
                  !value.contains("\n"),
                  !value.contains(",") else {
                throw SettingsError.invalidBundleIdentifier(identifier)
            }
            trimmed.insert(value)
        }
        return trimmed
    }

    private func validatedInteger(_ value: Int?, range: ClosedRange<Int>, fallback: Int) -> Int {
        guard let value = value, range.contains(value) else {
            return fallback
        }
        return value
    }

    private func splitList(_ value: String?) -> [String] {
        guard let value = value else {
            return []
        }
        return value
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

extension SettingsService: PrivacyFilteringProviding {
    func ignoresPasteboardTypes(_ pasteboardTypes: Set<String>) -> Bool {
        SensitiveContentDetector.ignoresPasteboardTypes(pasteboardTypes)
    }

    func shouldFilterText(_ text: String) -> Bool {
        current().sensitiveContentFilteringEnabled && SensitiveContentDetector.looksSensitive(text)
    }
}

extension SettingsService: HistorySettingsProviding {
    func currentSettings() -> HistorySettings {
        let settings = current()
        return HistorySettings(
            maximumItemCount: settings.maximumHistoryItems,
            maximumAgeDays: settings.retentionDays
        )
    }

    func updateSettings(_ settings: HistorySettings) throws {
        var updated = current()
        updated.maximumHistoryItems = settings.maximumItemCount
        updated.retentionDays = settings.maximumAgeDays
        try update(updated)
    }
}
