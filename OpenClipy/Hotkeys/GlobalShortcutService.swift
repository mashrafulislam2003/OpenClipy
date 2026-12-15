import Foundation

enum ShortcutAction: String, CaseIterable {
    case showPopup
    case showManager

    var title: String {
        switch self {
        case .showPopup:
            return "Show Clipboard Popup"
        case .showManager:
            return "Show Manager"
        }
    }

    var defaultHotKey: HotKey {
        switch self {
        case .showPopup:
            return HotKey(keyCode: 9, modifiers: HotKey.control)
        case .showManager:
            return HotKey(keyCode: 46, modifiers: HotKey.command | HotKey.option)
        }
    }

    var keyCodePreferenceKey: String {
        "shortcuts.\(rawValue).keyCode"
    }

    var modifiersPreferenceKey: String {
        "shortcuts.\(rawValue).modifiers"
    }
}

protocol ShortcutRegistering: AnyObject {
    func setHandler(_ handler: @escaping (ShortcutAction) -> Void)
    func register(_ hotKey: HotKey, for action: ShortcutAction) throws
    func unregister(_ action: ShortcutAction)
    func unregisterAll()
}

protocol ShortcutConfiguring: AnyObject {
    func currentHotKey(for action: ShortcutAction) -> HotKey
    func updateShortcut(_ hotKey: HotKey, for action: ShortcutAction) throws
    func resetShortcuts() throws
}

protocol ItemShortcutRegistering: AnyObject {
    func setHandler(_ handler: @escaping (UUID) -> Void)
    func register(_ hotKey: HotKey, for id: UUID) throws
    func unregister(id: UUID)
    func unregisterAll()
}

protocol ItemShortcutProviding: AnyObject {
    func validate(_ hotKey: HotKey?, for id: UUID) throws
    func shortcut(for id: UUID) -> HotKey?
    func refresh()
}

final class ItemShortcutService: ItemShortcutProviding {
    private let registrar: ItemShortcutRegistering
    private let globalShortcuts: ShortcutConfiguring?
    private let itemsProvider: () -> [ClipboardItem]
    private let logger: Logging?
    private var registered: [UUID: HotKey] = [:]

    init(
        registrar: ItemShortcutRegistering,
        globalShortcuts: ShortcutConfiguring?,
        itemsProvider: @escaping () -> [ClipboardItem],
        logger: Logging? = nil
    ) {
        self.registrar = registrar
        self.globalShortcuts = globalShortcuts
        self.itemsProvider = itemsProvider
        self.logger = logger
    }

    func start(onPaste: @escaping (UUID) -> Void) {
        registrar.setHandler(onPaste)
    }

    func validate(_ hotKey: HotKey?, for id: UUID) throws {
        guard let hotKey = hotKey else {
            return
        }
        for action in ShortcutAction.allCases {
            if globalShortcuts?.currentHotKey(for: action) == hotKey {
                throw HotKeyError.registrationConflict
            }
        }
        for (otherID, otherHotKey) in registered where otherID != id {
            if otherHotKey == hotKey {
                throw HotKeyError.registrationConflict
            }
        }
    }

    func shortcut(for id: UUID) -> HotKey? {
        registered[id]
    }

    func refresh() {
        let items = itemsProvider()
        let shortcuts = Dictionary(
            uniqueKeysWithValues: items.compactMap { item in
                item.shortcut.map { (item.id, $0) }
            }
        )

        let staleIDs = registered.compactMap { id, hotKey in
            shortcuts[id] != hotKey ? id : nil
        }
        for id in staleIDs {
            registrar.unregister(id: id)
            registered.removeValue(forKey: id)
        }

        let pending = shortcuts.filter { id, hotKey in
            registered[id] != hotKey
        }
        for (id, hotKey) in pending {
            if registered[id] != nil {
                registrar.unregister(id: id)
                registered.removeValue(forKey: id)
            }
            do {
                try validate(hotKey, for: id)
                try registrar.register(hotKey, for: id)
                registered[id] = hotKey
            } catch {
                logger?.log(
                    LogEvent(
                        category: "shortcuts",
                        name: "item_shortcut_failed",
                        level: .error,
                        values: ["operation": .identifier("register_item")]
                    )
                )
            }
        }
    }

    func unregisterAll() {
        registrar.unregisterAll()
        registered.removeAll()
    }
}

final class GlobalShortcutService: ShortcutConfiguring {
    private static let legacyPopupDefault = HotKey(
        keyCode: 9,
        modifiers: HotKey.command | HotKey.option
    )
    private static let popupDefaultMigrationKey = "shortcuts.showPopup.ctrlVDefaultMigrated"

    private let registrar: ShortcutRegistering
    private let preferences: Preferences
    private let logger: Logging?
    private let events: EventPublishing?

    private var hotKeys: [ShortcutAction: HotKey] = [:]
    private(set) var registeredActions: Set<ShortcutAction> = []

    init(
        registrar: ShortcutRegistering,
        preferences: Preferences,
        logger: Logging? = nil,
        events: EventPublishing? = nil
    ) {
        self.registrar = registrar
        self.preferences = preferences
        self.logger = logger
        self.events = events
        loadShortcuts()
    }

    func currentHotKey(for action: ShortcutAction) -> HotKey {
        hotKeys[action] ?? action.defaultHotKey
    }

    @discardableResult
    func registerAll(
        handler: @escaping (ShortcutAction) -> Void
    ) -> [ShortcutAction: HotKeyError] {
        registrar.setHandler(handler)
        registrar.unregisterAll()
        registeredActions.removeAll()

        var failures: [ShortcutAction: HotKeyError] = [:]
        var used: Set<HotKey> = []

        for action in ShortcutAction.allCases {
            let hotKey = currentHotKey(for: action)

            guard !used.contains(hotKey) else {
                failures[action] = .registrationConflict
                logger?.log(
                    LogEvent(
                        category: "hotkeys",
                        name: "duplicate_shortcut",
                        level: .error,
                        values: ["action": .identifier(action.rawValue)]
                    )
                )
                continue
            }

            do {
                try registrar.register(hotKey, for: action)
                registeredActions.insert(action)
                used.insert(hotKey)
            } catch let error as HotKeyError {
                failures[action] = error
                logger?.log(
                    LogEvent(
                        category: "hotkeys",
                        name: "registration_failed",
                        level: .error,
                        values: [
                            "action": .identifier(action.rawValue),
                            "error": .identifier(String(describing: error))
                        ]
                    )
                )
            } catch {
                failures[action] = .registrationConflict
            }
        }

        return failures
    }

    func updateShortcut(_ hotKey: HotKey, for action: ShortcutAction) throws {
        guard hotKey.modifiers != 0 else {
            throw HotKeyError.invalidCombination
        }

        if ShortcutAction.allCases.contains(where: { other in
            other != action && currentHotKey(for: other) == hotKey
        }) {
            throw HotKeyError.registrationConflict
        }

        let previous = currentHotKey(for: action)
        let wasRegistered = registeredActions.contains(action)

        if wasRegistered {
            registrar.unregister(action)
            registeredActions.remove(action)
        }

        do {
            try registrar.register(hotKey, for: action)
        } catch {
            if wasRegistered {
                do {
                    try registrar.register(previous, for: action)
                    registeredActions.insert(action)
                } catch {
                    registeredActions.remove(action)
                    logger?.log(
                        LogEvent(
                            category: "hotkeys",
                            name: "rollback_failed",
                            level: .error,
                            values: ["action": .identifier(action.rawValue)]
                        )
                    )
                }
            }
            throw error
        }

        hotKeys[action] = hotKey
        registeredActions.insert(action)
        persist(hotKey, for: action)
        events?.publish(.configurationChanged)

        logger?.log(
            LogEvent(
                category: "hotkeys",
                name: "shortcut_updated",
                values: ["action": .identifier(action.rawValue)]
            )
        )
    }

    func resetShortcuts() throws {
        for action in ShortcutAction.allCases {
            try updateShortcut(action.defaultHotKey, for: action)
        }
    }

    func unregisterAll() {
        registrar.unregisterAll()
        registeredActions.removeAll()
    }

    private func loadShortcuts() {
        migrateLegacyPopupDefaultIfNeeded()

        for action in ShortcutAction.allCases {
            let keyCode = preferences.integer(forKey: action.keyCodePreferenceKey)
            let modifiers = preferences.integer(forKey: action.modifiersPreferenceKey)

            if let keyCode = keyCode, let modifiers = modifiers, modifiers != 0 {
                hotKeys[action] = HotKey(keyCode: UInt32(keyCode), modifiers: UInt32(modifiers))
            } else {
                hotKeys[action] = action.defaultHotKey
            }
        }
    }

    private func migrateLegacyPopupDefaultIfNeeded() {
        guard preferences.bool(forKey: Self.popupDefaultMigrationKey) != true else {
            return
        }
        let action = ShortcutAction.showPopup
        if let keyCode = preferences.integer(forKey: action.keyCodePreferenceKey),
           let modifiers = preferences.integer(forKey: action.modifiersPreferenceKey),
           HotKey(keyCode: UInt32(keyCode), modifiers: UInt32(modifiers)) == Self.legacyPopupDefault {
            persist(action.defaultHotKey, for: action)
        }
        preferences.set(true, forKey: Self.popupDefaultMigrationKey)
    }

    private func persist(_ hotKey: HotKey, for action: ShortcutAction) {
        preferences.set(Int(hotKey.keyCode), forKey: action.keyCodePreferenceKey)
        preferences.set(Int(hotKey.modifiers), forKey: action.modifiersPreferenceKey)
    }
}
