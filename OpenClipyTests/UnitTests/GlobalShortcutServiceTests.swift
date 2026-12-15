import XCTest
@testable import OpenClipy

private final class FakeShortcutRegistrar: ShortcutRegistering {
    var handler: ((ShortcutAction) -> Void)?
    private(set) var registered: [ShortcutAction: HotKey] = [:]
    var failingActions: Set<ShortcutAction> = []
    var failingHotKey: HotKey?
    private(set) var unregisterAllCount = 0

    func setHandler(_ handler: @escaping (ShortcutAction) -> Void) {
        self.handler = handler
    }

    func register(_ hotKey: HotKey, for action: ShortcutAction) throws {
        if failingActions.contains(action) || hotKey == failingHotKey {
            throw HotKeyError.registrationConflict
        }
        registered[action] = hotKey
    }

    func unregister(_ action: ShortcutAction) {
        registered[action] = nil
    }

    func unregisterAll() {
        registered.removeAll()
        unregisterAllCount += 1
    }

    func trigger(_ action: ShortcutAction) {
        handler?(action)
    }
}

private final class FakeItemShortcutRegistrar: ItemShortcutRegistering {
    var handler: ((UUID) -> Void)?
    private(set) var registered: [UUID: HotKey] = [:]
    var failingHotKey: HotKey?

    func setHandler(_ handler: @escaping (UUID) -> Void) {
        self.handler = handler
    }

    func register(_ hotKey: HotKey, for id: UUID) throws {
        if failingHotKey == hotKey {
            throw HotKeyError.registrationConflict
        }
        registered[id] = hotKey
    }

    func unregister(id: UUID) {
        registered[id] = nil
    }

    func unregisterAll() {
        registered.removeAll()
    }

    func trigger(_ id: UUID) {
        handler?(id)
    }
}

private final class InMemoryPreferences: Preferences {
    private var values: [String: Any] = [:]

    func bool(forKey key: String) -> Bool? {
        values[key] as? Bool
    }

    func set(_ value: Bool, forKey key: String) {
        values[key] = value
    }

    func integer(forKey key: String) -> Int? {
        values[key] as? Int
    }

    func set(_ value: Int, forKey key: String) {
        values[key] = value
    }

    func string(forKey key: String) -> String? {
        values[key] as? String
    }

    func set(_ value: String, forKey key: String) {
        values[key] = value
    }

    func removeValue(forKey key: String) {
        values[key] = nil
    }
}

final class GlobalShortcutServiceTests: XCTestCase {
    private var registrar: FakeShortcutRegistrar!
    private var preferences: InMemoryPreferences!
    private var service: GlobalShortcutService!

    override func setUp() {
        super.setUp()
        registrar = FakeShortcutRegistrar()
        preferences = InMemoryPreferences()
        service = GlobalShortcutService(registrar: registrar, preferences: preferences)
    }

    func testDefaultHotKeys() {
        XCTAssertEqual(service.currentHotKey(for: .showPopup).keyCode, 9)
        XCTAssertEqual(service.currentHotKey(for: .showPopup).modifiers, HotKey.control)
        XCTAssertEqual(service.currentHotKey(for: .showManager).keyCode, 46)
    }

    func testHotKeyDisplayStrings() {
        let hotKey = HotKey(
            keyCode: 9,
            modifiers: HotKey.control | HotKey.option | HotKey.shift | HotKey.command
        )
        XCTAssertEqual(hotKey.displayString, "⌃⌥⇧⌘V")
        XCTAssertEqual(HotKey(keyCode: 46, modifiers: HotKey.command | HotKey.option).displayString, "⌥⌘M")
    }

    func testRegisterAllRegistersBothAndDeliversActions() {
        var received: [ShortcutAction] = []
        let failures = service.registerAll { received.append($0) }

        XCTAssertTrue(failures.isEmpty)
        XCTAssertEqual(registrar.registered.count, 2)
        XCTAssertEqual(service.registeredActions, Set(ShortcutAction.allCases))

        registrar.trigger(.showPopup)
        registrar.trigger(.showManager)
        XCTAssertEqual(received, [.showPopup, .showManager])
    }

    func testRegistrarConflictIsReportedWithoutCrashing() {
        registrar.failingActions = [.showManager]

        let failures = service.registerAll { _ in }

        XCTAssertEqual(failures[.showManager], .registrationConflict)
        XCTAssertNil(failures[.showPopup])
        XCTAssertEqual(service.registeredActions, [.showPopup])
    }

    func testDuplicateConfiguredShortcutIsRejectedBeforeRegistration() {
        preferences.set(46, forKey: ShortcutAction.showManager.keyCodePreferenceKey)
        preferences.set(Int(HotKey.command | HotKey.option), forKey: ShortcutAction.showManager.modifiersPreferenceKey)
        preferences.set(11, forKey: ShortcutAction.showPopup.keyCodePreferenceKey)
        preferences.set(Int(HotKey.command | HotKey.option), forKey: ShortcutAction.showPopup.modifiersPreferenceKey)

        // Force both actions onto the same combination via explicit preferences.
        preferences.set(11, forKey: ShortcutAction.showManager.keyCodePreferenceKey)
        let service = GlobalShortcutService(registrar: registrar, preferences: preferences)

        let failures = service.registerAll { _ in }

        XCTAssertEqual(failures[.showManager], .registrationConflict)
        XCTAssertEqual(service.registeredActions, [.showPopup])
    }

    func testLegacyPopupDefaultMigratesToControlV() {
        let fresh = InMemoryPreferences()
        fresh.set(9, forKey: ShortcutAction.showPopup.keyCodePreferenceKey)
        fresh.set(Int(HotKey.command | HotKey.option), forKey: ShortcutAction.showPopup.modifiersPreferenceKey)

        let service = GlobalShortcutService(registrar: registrar, preferences: fresh)

        XCTAssertEqual(service.currentHotKey(for: .showPopup), ShortcutAction.showPopup.defaultHotKey)
        XCTAssertEqual(fresh.integer(forKey: ShortcutAction.showPopup.keyCodePreferenceKey), 9)
        XCTAssertEqual(
            fresh.integer(forKey: ShortcutAction.showPopup.modifiersPreferenceKey),
            Int(HotKey.control)
        )
    }

    func testCustomPopupShortcutIsNotOverwrittenByMigration() {
        let fresh = InMemoryPreferences()
        let custom = HotKey(keyCode: 11, modifiers: HotKey.command | HotKey.shift)
        fresh.set(Int(custom.keyCode), forKey: ShortcutAction.showPopup.keyCodePreferenceKey)
        fresh.set(Int(custom.modifiers), forKey: ShortcutAction.showPopup.modifiersPreferenceKey)

        let service = GlobalShortcutService(registrar: registrar, preferences: fresh)

        XCTAssertEqual(service.currentHotKey(for: .showPopup), custom)
    }

    func testUpdateShortcutPersistsAndReregisters() throws {
        _ = service.registerAll { _ in }
        let newKey = HotKey(keyCode: 11, modifiers: HotKey.command | HotKey.control)

        try service.updateShortcut(newKey, for: .showPopup)

        XCTAssertEqual(service.currentHotKey(for: .showPopup), newKey)
        XCTAssertEqual(registrar.registered[.showPopup], newKey)
        XCTAssertEqual(preferences.integer(forKey: ShortcutAction.showPopup.keyCodePreferenceKey), 11)
        XCTAssertEqual(preferences.integer(forKey: ShortcutAction.showPopup.modifiersPreferenceKey), Int(newKey.modifiers))
    }

    func testUpdateRejectsDuplicateAcrossActions() throws {
        _ = service.registerAll { _ in }
        let managerKey = service.currentHotKey(for: .showManager)

        XCTAssertThrowsError(try service.updateShortcut(managerKey, for: .showPopup)) { error in
            XCTAssertEqual(error as? HotKeyError, .registrationConflict)
        }
    }

    func testUpdateRejectsMissingModifiers() {
        XCTAssertThrowsError(
            try service.updateShortcut(HotKey(keyCode: 9, modifiers: 0), for: .showPopup)
        ) { error in
            XCTAssertEqual(error as? HotKeyError, .invalidCombination)
        }
    }

    func testRegistrationFailureRollsBackPreviousShortcut() throws {
        _ = service.registerAll { _ in }
        let previous = service.currentHotKey(for: .showPopup)
        registrar.failingHotKey = HotKey(keyCode: 11, modifiers: HotKey.command)

        XCTAssertThrowsError(
            try service.updateShortcut(
                HotKey(keyCode: 11, modifiers: HotKey.command),
                for: .showPopup
            )
        )

        XCTAssertEqual(service.currentHotKey(for: .showPopup), previous)
        XCTAssertEqual(registrar.registered[.showPopup], previous)
        XCTAssertTrue(service.registeredActions.contains(.showPopup))
    }

    func testResetRestoresDefaults() throws {
        _ = service.registerAll { _ in }
        try service.updateShortcut(
            HotKey(keyCode: 14, modifiers: HotKey.command),
            for: .showPopup
        )

        try service.resetShortcuts()

        XCTAssertEqual(service.currentHotKey(for: .showPopup), ShortcutAction.showPopup.defaultHotKey)
    }

    func testUnregisterAllClearsRegistrations() {
        _ = service.registerAll { _ in }
        service.unregisterAll()

        XCTAssertTrue(registrar.registered.isEmpty)
        XCTAssertTrue(service.registeredActions.isEmpty)
    }

    func testPreferencesRoundTripAcrossInstances() {
        let service = GlobalShortcutService(registrar: registrar, preferences: preferences)
        try? service.updateShortcut(
            HotKey(keyCode: 8, modifiers: HotKey.command | HotKey.shift),
            for: .showPopup
        )

        let reloaded = GlobalShortcutService(registrar: registrar, preferences: preferences)
        XCTAssertEqual(
            reloaded.currentHotKey(for: .showPopup),
            HotKey(keyCode: 8, modifiers: HotKey.command | HotKey.shift)
        )
    }

    func testItemShortcutsValidateConflictsAndRefresh() {
        let itemRegistrar = FakeItemShortcutRegistrar()
        let itemID = UUID()
        let itemShortcut = HotKey(keyCode: 1, modifiers: HotKey.option)
        let item = ClipboardItem(
            primaryType: .text,
            previewText: "item",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [],
            shortcut: itemShortcut
        )
        let service = ItemShortcutService(
            registrar: itemRegistrar,
            globalShortcuts: GlobalShortcutService(
                registrar: FakeShortcutRegistrar(),
                preferences: preferences
            ),
            itemsProvider: { [item] }
        )

        XCTAssertThrowsError(
            try service.validate(ShortcutAction.showPopup.defaultHotKey, for: itemID)
        )
        XCTAssertNoThrow(try service.validate(itemShortcut, for: itemID))

        service.refresh()
        XCTAssertEqual(itemRegistrar.registered[item.id], itemShortcut)
        XCTAssertEqual(service.shortcut(for: item.id), itemShortcut)
    }
}
