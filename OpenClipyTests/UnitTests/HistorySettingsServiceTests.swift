import XCTest
@testable import OpenClipy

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

final class HistorySettingsServiceTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var preferences: UserDefaultsPreferences!
    private var updater: FakeRetentionUpdater!
    private var events: EventBus!
    private var service: HistorySettingsService!
    private var eventCount = 0
    private var subscription: EventSubscription?

    override func setUp() {
        super.setUp()
        suiteName = "org.openclipy.tests.settings.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        preferences = UserDefaultsPreferences(defaults: defaults)
        updater = FakeRetentionUpdater()
        events = EventBus()
        subscription = events.subscribe { [weak self] event in
            if event == .configurationChanged {
                self?.eventCount += 1
            }
        }
        service = HistorySettingsService(
            preferences: preferences,
            history: updater,
            events: events
        )
    }

    override func tearDown() {
        subscription?.cancel()
        subscription = nil
        defaults.removePersistentDomain(forName: suiteName)
        service = nil
        events = nil
        updater = nil
        preferences = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDefaultsWhenUnset() {
        XCTAssertEqual(service.currentSettings(), .default)
    }

    func testUpdatePersistsAndAppliesPolicy() throws {
        try service.updateSettings(HistorySettings(maximumItemCount: 100, maximumAgeDays: 3))

        XCTAssertEqual(service.currentSettings().maximumItemCount, 100)
        XCTAssertEqual(service.currentSettings().maximumAgeDays, 3)
        XCTAssertEqual(updater.policies.count, 1)
        XCTAssertEqual(updater.policies.first?.maximumItemCount, 100)
        XCTAssertEqual(updater.policies.first?.maximumAge, 3 * 24 * 60 * 60)
        XCTAssertEqual(eventCount, 1)
    }

    func testInvalidSettingsAreRejectedAndNotPersisted() {
        XCTAssertThrowsError(
            try service.updateSettings(HistorySettings(maximumItemCount: 0, maximumAgeDays: 7))
        )
        XCTAssertEqual(service.currentSettings(), .default)
        XCTAssertTrue(updater.policies.isEmpty)
    }

    func testUpdateFailureDoesNotPublishEvent() {
        updater.error = AppError.storageFailure(operation: "test")

        XCTAssertThrowsError(
            try service.updateSettings(HistorySettings(maximumItemCount: 10, maximumAgeDays: 1))
        )
        XCTAssertEqual(eventCount, 0)
    }
}
