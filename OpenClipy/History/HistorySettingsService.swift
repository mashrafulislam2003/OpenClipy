import Foundation

struct HistorySettings: Equatable {
    var maximumItemCount: Int
    var maximumAgeDays: Int

    static let `default` = HistorySettings(maximumItemCount: 500, maximumAgeDays: 7)

    var retentionPolicy: RetentionPolicy {
        RetentionPolicy(
            maximumItemCount: maximumItemCount,
            maximumAge: TimeInterval(maximumAgeDays) * 24 * 60 * 60
        )
    }
}

protocol RetentionPolicyUpdating: AnyObject {
    func applyRetentionPolicy(_ policy: RetentionPolicy) throws
}

protocol HistorySettingsProviding: AnyObject {
    func currentSettings() -> HistorySettings
    func updateSettings(_ settings: HistorySettings) throws
}

final class HistorySettingsService: HistorySettingsProviding {
    private let preferences: Preferences
    private let history: RetentionPolicyUpdating
    private let events: EventPublishing?

    private let itemCountKey = "history.maximumItemCount"
    private let ageDaysKey = "history.maximumAgeDays"

    init(
        preferences: Preferences,
        history: RetentionPolicyUpdating,
        events: EventPublishing? = nil
    ) {
        self.preferences = preferences
        self.history = history
        self.events = events
    }

    func currentSettings() -> HistorySettings {
        HistorySettings(
            maximumItemCount: preferences.integer(forKey: itemCountKey) ?? HistorySettings.default.maximumItemCount,
            maximumAgeDays: preferences.integer(forKey: ageDaysKey) ?? HistorySettings.default.maximumAgeDays
        )
    }

    func updateSettings(_ settings: HistorySettings) throws {
        guard settings.maximumItemCount > 0, settings.maximumAgeDays > 0 else {
            throw AppError.storageFailure(operation: "invalid_history_settings")
        }

        preferences.set(settings.maximumItemCount, forKey: itemCountKey)
        preferences.set(settings.maximumAgeDays, forKey: ageDaysKey)

        try history.applyRetentionPolicy(settings.retentionPolicy)
        events?.publish(.configurationChanged)
    }
}
