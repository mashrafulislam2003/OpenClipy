import AppKit
import XCTest
@testable import OpenClipy

private final class FakeSettingsConfiguring: SettingsConfiguring {
    var stored: AppSettings = .default
    private(set) var updates: [AppSettings] = []
    var error: Error?

    func current() -> AppSettings {
        stored
    }

    func update(_ settings: AppSettings) throws {
        if let error = error {
            throw error
        }
        stored = settings
        updates.append(settings)
    }
}

private final class FakeSettingsShortcuts: ShortcutConfiguring {
    var hotKeys: [ShortcutAction: HotKey] = [
        .showPopup: ShortcutAction.showPopup.defaultHotKey,
        .showManager: ShortcutAction.showManager.defaultHotKey
    ]
    private(set) var updates: [(HotKey, ShortcutAction)] = []
    var error: Error?

    func currentHotKey(for action: ShortcutAction) -> HotKey {
        hotKeys[action] ?? action.defaultHotKey
    }

    func updateShortcut(_ hotKey: HotKey, for action: ShortcutAction) throws {
        if let error = error {
            throw error
        }
        updates.append((hotKey, action))
        hotKeys[action] = hotKey
    }

    func resetShortcuts() throws {
        updates.removeAll()
    }
}

private final class FakeHistoryClearer: HistoryClearing {
    private(set) var clearCount = 0
    var error: Error?

    func clearAll() throws {
        if let error = error {
            throw error
        }
        clearCount += 1
    }
}

final class SettingsWindowControllerTests: XCTestCase {
    private var settings: FakeSettingsConfiguring!
    private var shortcuts: FakeSettingsShortcuts!
    private var clearer: FakeHistoryClearer!
    private var controller: SettingsWindowController!

    override func setUp() {
        super.setUp()
        settings = FakeSettingsConfiguring()
        shortcuts = FakeSettingsShortcuts()
        clearer = FakeHistoryClearer()
        controller = SettingsWindowController(
            settings: settings,
            shortcuts: shortcuts,
            historyClearer: clearer
        )
    }

    override func tearDown() {
        controller.close()
        controller = nil
        clearer = nil
        shortcuts = nil
        settings = nil
        super.tearDown()
    }

    func testApplyPersistsSettingsAndShortcuts() throws {
        var updated = AppSettings.default
        updated.maximumHistoryItems = 120
        updated.retentionDays = 4
        updated.popupItemLimit = 50
        updated.compactRows = true
        updated.excludedContentTypes = [.image]

        let popupKey = HotKey(keyCode: 11, modifiers: HotKey.command | HotKey.option)
        let managerKey = HotKey(keyCode: 46, modifiers: HotKey.command | HotKey.shift)

        try controller.apply(
            settings: updated,
            popupHotKey: popupKey,
            managerHotKey: managerKey
        )

        XCTAssertEqual(settings.stored, updated)
        XCTAssertEqual(shortcuts.updates.count, 2)
        XCTAssertEqual(shortcuts.hotKeys[.showPopup], popupKey)
        XCTAssertEqual(shortcuts.hotKeys[.showManager], managerKey)
        XCTAssertEqual(controller.statusText, "Saved")
    }

    func testValidationErrorIsThrown() {
        settings.error = SettingsError.invalidHistoryItems

        XCTAssertThrowsError(
            try controller.apply(
                settings: .default,
                popupHotKey: nil,
                managerHotKey: nil
            )
        )
    }

    func testShortcutConflictIsThrown() {
        shortcuts.error = HotKeyError.registrationConflict

        XCTAssertThrowsError(
            try controller.apply(
                settings: .default,
                popupHotKey: HotKey(keyCode: 11, modifiers: HotKey.command),
                managerHotKey: nil
            )
        )
    }

    func testClearHistory() {
        controller.clearHistory(confirming: false)

        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(controller.statusText, "History cleared")
    }

    func testClearHistoryFailureShowsStatus() {
        clearer.error = AppError.storageFailure(operation: "test")

        controller.clearHistory(confirming: false)

        XCTAssertEqual(clearer.clearCount, 0)
        XCTAssertTrue(controller.statusText?.contains("storage operation failed") == true)
    }
}
