import Foundation

struct AppSettings: Equatable {
    var monitoringEnabled: Bool = true
    var maximumHistoryItems: Int = 500
    var retentionDays: Int = 7
    var excludedBundleIdentifiers: Set<String> = []
    var excludedContentTypes: Set<ClipboardContentType> = []
    var popupItemLimit: Int = 100
    var popupClosesAfterSelection: Bool = true
    var compactRows: Bool = false
    var sensitiveContentFilteringEnabled: Bool = true
    var captureScreenshots: Bool = true

    static let `default` = AppSettings()

    var retentionPolicy: RetentionPolicy {
        RetentionPolicy(
            maximumItemCount: maximumHistoryItems,
            maximumAge: TimeInterval(retentionDays) * 24 * 60 * 60
        )
    }
}

struct CaptureExclusions: Equatable {
    let bundleIdentifiers: Set<String>
    let contentTypes: Set<ClipboardContentType>
}

enum SettingsError: Error, Equatable, LocalizedError {
    case invalidHistoryItems
    case invalidRetentionDays
    case invalidPopupItemLimit
    case invalidBundleIdentifier(String)

    var errorDescription: String? {
        switch self {
        case .invalidHistoryItems:
            return "History limit must be between 1 and 10,000 items."
        case .invalidRetentionDays:
            return "Retention must be between 1 and 365 days."
        case .invalidPopupItemLimit:
            return "Popup item limit must be between 1 and 500."
        case .invalidBundleIdentifier(let value):
            return "“\(value)” is not a valid bundle identifier."
        }
    }
}

protocol SettingsReading: AnyObject {
    func current() -> AppSettings
}

protocol SettingsConfiguring: SettingsReading {
    func update(_ settings: AppSettings) throws
}

protocol CaptureExclusionsProviding: AnyObject {
    func currentExclusions() -> CaptureExclusions
}

protocol HistoryClearing: AnyObject {
    func clearAll() throws
}

extension ClipboardHistoryService: HistoryClearing {}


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

protocol HistorySettingsProviding: AnyObject {
    func currentSettings() -> HistorySettings
    func updateSettings(_ settings: HistorySettings) throws
}

protocol RetentionPolicyUpdating: AnyObject {
    func applyRetentionPolicy(_ policy: RetentionPolicy) throws
}
