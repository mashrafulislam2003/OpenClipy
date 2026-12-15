import AppKit
import Carbon

final class CarbonHotKeyRegistrar: ShortcutRegistering {
    private var references: [ShortcutAction: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private var actionsByID: [UInt32: ShortcutAction] = [:]
    private var handler: ((ShortcutAction) -> Void)?

    private static let signature: OSType = 0x4F_43_4C_50

    func setHandler(_ handler: @escaping (ShortcutAction) -> Void) {
        self.handler = handler
        installEventHandlerIfNeeded()
    }

    func register(_ hotKey: HotKey, for action: ShortcutAction) throws {
        installEventHandlerIfNeeded()

        let identifier = UInt32(ShortcutAction.allCases.firstIndex(of: action) ?? 0) + 1
        let eventHotKeyID = EventHotKeyID(signature: Self.signature, id: identifier)
        var reference: EventHotKeyRef?

        let status = RegisterEventHotKey(
            hotKey.keyCode,
            hotKey.modifiers,
            eventHotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )

        guard status == noErr, let registered = reference else {
            if status == eventHotKeyExistsErr {
                throw HotKeyError.registrationConflict
            }
            throw HotKeyError.registrationConflict
        }

        actionsByID[identifier] = action
        references[action] = registered
    }

    func unregister(_ action: ShortcutAction) {
        guard let reference = references.removeValue(forKey: action) else {
            return
        }
        UnregisterEventHotKey(reference)
    }

    func unregisterAll() {
        for reference in references.values {
            UnregisterEventHotKey(reference)
        }
        references.removeAll()
        actionsByID.removeAll()
    }

    deinit {
        unregisterAll()
        if let eventHandler = eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    fileprivate func handle(identifier: EventHotKeyID) -> Bool {
        guard identifier.signature == Self.signature,
              let action = actionsByID[identifier.id],
              let handler = handler else {
            return false
        }
        handler(action)
        return true
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandler == nil else {
            return
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, userData in
            guard let event = event, let userData = userData else {
                return OSStatus(eventNotHandledErr)
            }

            let registrar = Unmanaged<CarbonHotKeyRegistrar>
                .fromOpaque(userData)
                .takeUnretainedValue()

            var identifier = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &identifier
            )

            guard status == noErr else {
                return OSStatus(eventNotHandledErr)
            }

            return registrar.handle(identifier: identifier) ? noErr : OSStatus(eventNotHandledErr)
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }
}

final class ItemCarbonHotKeyRegistrar: ItemShortcutRegistering {
    private var references: [UUID: EventHotKeyRef] = [:]
    private var idsByUUID: [UUID: UInt32] = [:]
    private var uuidsByID: [UInt32: UUID] = [:]
    private var nextID: UInt32 = 1
    private var eventHandler: EventHandlerRef?
    private var handler: ((UUID) -> Void)?

    private static let signature: OSType = 0x4F_43_49_49

    func setHandler(_ handler: @escaping (UUID) -> Void) {
        self.handler = handler
        installEventHandlerIfNeeded()
    }

    func register(_ hotKey: HotKey, for id: UUID) throws {
        installEventHandlerIfNeeded()

        let identifier: UInt32
        if let existing = idsByUUID[id] {
            identifier = existing
            if let reference = references[id] {
                UnregisterEventHotKey(reference)
                references.removeValue(forKey: id)
            }
        } else {
            identifier = nextID
            nextID += 1
            idsByUUID[id] = identifier
            uuidsByID[identifier] = id
        }

        let eventHotKeyID = EventHotKeyID(signature: Self.signature, id: identifier)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotKey.keyCode,
            hotKey.modifiers,
            eventHotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )

        guard status == noErr, let registered = reference else {
            throw HotKeyError.registrationConflict
        }
        references[id] = registered
    }

    func unregister(id: UUID) {
        if let reference = references.removeValue(forKey: id) {
            UnregisterEventHotKey(reference)
        }
        if let identifier = idsByUUID.removeValue(forKey: id) {
            uuidsByID.removeValue(forKey: identifier)
        }
    }

    func unregisterAll() {
        for reference in references.values {
            UnregisterEventHotKey(reference)
        }
        references.removeAll()
        idsByUUID.removeAll()
        uuidsByID.removeAll()
    }

    deinit {
        unregisterAll()
        if let eventHandler = eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    fileprivate func handle(identifier: EventHotKeyID) -> Bool {
        guard identifier.signature == Self.signature,
              let id = uuidsByID[identifier.id],
              let handler = handler else {
            return false
        }
        handler(id)
        return true
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandler == nil else {
            return
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, userData in
            guard let event = event, let userData = userData else {
                return OSStatus(eventNotHandledErr)
            }

            let registrar = Unmanaged<ItemCarbonHotKeyRegistrar>
                .fromOpaque(userData)
                .takeUnretainedValue()

            var identifier = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &identifier
            )

            guard status == noErr else {
                return OSStatus(eventNotHandledErr)
            }

            return registrar.handle(identifier: identifier) ? noErr : OSStatus(eventNotHandledErr)
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }
}
