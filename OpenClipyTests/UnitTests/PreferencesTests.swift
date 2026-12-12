import XCTest
@testable import OpenClipy

final class PreferencesTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var preferences: UserDefaultsPreferences!

    override func setUp() {
        super.setUp()
        suiteName = "org.openclipy.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        preferences = UserDefaultsPreferences(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        preferences = nil
        suiteName = nil
        super.tearDown()
    }

    func testMissingValuesReturnNil() {
        XCTAssertNil(preferences.bool(forKey: "missing"))
        XCTAssertNil(preferences.integer(forKey: "missing"))
        XCTAssertNil(preferences.string(forKey: "missing"))
    }

    func testBooleanRoundTrip() {
        preferences.set(true, forKey: "enabled")
        XCTAssertEqual(preferences.bool(forKey: "enabled"), true)
        preferences.set(false, forKey: "enabled")
        XCTAssertEqual(preferences.bool(forKey: "enabled"), false)
    }

    func testIntegerAndStringRoundTrip() {
        preferences.set(500, forKey: "limit")
        preferences.set("value", forKey: "name")

        XCTAssertEqual(preferences.integer(forKey: "limit"), 500)
        XCTAssertEqual(preferences.string(forKey: "name"), "value")
    }

    func testRemoveValue() {
        preferences.set(42, forKey: "limit")
        preferences.removeValue(forKey: "limit")
        XCTAssertNil(preferences.integer(forKey: "limit"))
    }
}
