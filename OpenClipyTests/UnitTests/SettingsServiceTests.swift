import XCTest
@testable import OpenClipy

private final class SettingsInMemoryPreferences: Preferences {
    private var values: [String: Any] = [:]

    func bool(forKey key: String) -> Bool? { values[key] as? Bool }
    func set(_ value: Bool, forKey key: String) { values[key] = value }
    func integer(forKey key: String) -> Int? { values[key] as? Int }
    func set(_ value: Int, forKey key: String) { values[key] = value }
    func string(forKey key: String) -> String? { values[key] as? String }
    func set(_ value: String, forKey key: String) { values[key] = value }
    func removeValue(forKey key: String) { values[key] = nil }
}

private final class FakeRetentionUpdater: RetentionPolicyUpdating {
    private(set) var policies: [RetentionPolicy] = []
    var error: Error?

    func applyRetentionPolicy(_ policy: RetentionPolicy) throws {
        if let error = error {
            throw error
        }
        policies.append(policy)
    }
}

final class SettingsServiceTests: XCTestCase {
    private var preferences: SettingsInMemoryPreferences!
    private var updater: FakeRetentionUpdater!
    private var events: EventBus!
    private var service: SettingsService!
    private var eventCount = 0
    private var subscription: EventSubscription?

    override func setUp() {
        super.setUp()
        preferences = SettingsInMemoryPreferences()
        updater = FakeRetentionUpdater()
        events = EventBus()
        subscription = events.subscribe { [weak self] event in
            if event == .configurationChanged {
                self?.eventCount += 1
            }
        }
        service = SettingsService(preferences: preferences, history: updater, events: events)
    }

    override func tearDown() {
        subscription?.cancel()
        subscription = nil
        service = nil
        events = nil
        updater = nil
        preferences = nil
        super.tearDown()
    }

    func testDefaults() {
        XCTAssertEqual(service.current(), .default)
        XCTAssertEqual(service.current().maximumHistoryItems, 500)
        XCTAssertEqual(service.current().retentionDays, 7)
        XCTAssertEqual(service.current().popupItemLimit, 100)
        XCTAssertTrue(service.current().popupClosesAfterSelection)
        XCTAssertFalse(service.current().compactRows)
        XCTAssertTrue(service.current().sensitiveContentFilteringEnabled)
    }

    func testUpdatePersistsEverything() throws {
        var settings = AppSettings.default
        settings.monitoringEnabled = false
        settings.maximumHistoryItems = 250
        settings.retentionDays = 3
        settings.popupItemLimit = 40
        settings.popupClosesAfterSelection = false
        settings.compactRows = true
        settings.excludedBundleIdentifiers = ["com.example.app"]
        settings.excludedContentTypes = [.image, .color]
        settings.sensitiveContentFilteringEnabled = false

        try service.update(settings)

        XCTAssertEqual(service.current(), settings)
        XCTAssertEqual(updater.policies.count, 1)
        XCTAssertEqual(updater.policies.first?.maximumItemCount, 250)
        XCTAssertEqual(updater.policies.first?.maximumAge, 3 * 24 * 60 * 60)
        XCTAssertEqual(eventCount, 1)

        let reloaded = SettingsService(preferences: preferences, history: updater, events: events)
        XCTAssertEqual(reloaded.current(), settings)
    }

    func testInvalidValuesAreRejectedWithoutPersisting() {
        var settings = AppSettings.default
        settings.maximumHistoryItems = 0
        XCTAssertThrowsError(try service.update(settings)) { error in
            XCTAssertEqual(error as? SettingsError, .invalidHistoryItems)
        }

        settings = .default
        settings.retentionDays = 400
        XCTAssertThrowsError(try service.update(settings)) { error in
            XCTAssertEqual(error as? SettingsError, .invalidRetentionDays)
        }

        settings = .default
        settings.popupItemLimit = 0
        XCTAssertThrowsError(try service.update(settings)) { error in
            XCTAssertEqual(error as? SettingsError, .invalidPopupItemLimit)
        }

        settings = .default
        settings.excludedBundleIdentifiers = ["bad identifier"]
        XCTAssertThrowsError(try service.update(settings)) { error in
            XCTAssertEqual(error as? SettingsError, .invalidBundleIdentifier("bad identifier"))
        }

        XCTAssertEqual(service.current(), .default)
        XCTAssertTrue(updater.policies.isEmpty)
        XCTAssertEqual(eventCount, 0)
    }

    func testInvalidPersistedValuesFallBackToDefaults() {
        preferences.set(0, forKey: "history.maximumItemCount")
        preferences.set(9_999, forKey: "history.maximumAgeDays")
        preferences.set(-5, forKey: "settings.popupItemLimit")

        let current = service.current()
        XCTAssertEqual(current.maximumHistoryItems, 500)
        XCTAssertEqual(current.retentionDays, 7)
        XCTAssertEqual(current.popupItemLimit, 100)
    }

    func testExclusionsProvider() throws {
        var settings = AppSettings.default
        settings.excludedBundleIdentifiers = ["com.a"]
        settings.excludedContentTypes = [.file]
        try service.update(settings)

        let exclusions = service.currentExclusions()
        XCTAssertEqual(exclusions.bundleIdentifiers, ["com.a"])
        XCTAssertEqual(exclusions.contentTypes, [.file])
    }

    func testHistorySettingsConformance() throws {
        try service.updateSettings(HistorySettings(maximumItemCount: 25, maximumAgeDays: 2))

        XCTAssertEqual(service.currentSettings(), HistorySettings(maximumItemCount: 25, maximumAgeDays: 2))
        XCTAssertEqual(service.current().maximumHistoryItems, 25)
        XCTAssertEqual(service.current().retentionDays, 2)
        XCTAssertEqual(updater.policies.last?.maximumItemCount, 25)
    }

    func testRetentionFailurePropagates() {
        updater.error = AppError.storageFailure(operation: "test")

        XCTAssertThrowsError(try service.update(.default))
        XCTAssertEqual(eventCount, 0)
    }

    func testBundleIdentifiersAreTrimmedAndSorted() throws {
        var settings = AppSettings.default
        settings.excludedBundleIdentifiers = ["  com.b  ", "com.a"]
        try service.update(settings)

        XCTAssertEqual(service.current().excludedBundleIdentifiers, ["com.b", "com.a"])
    }
}
