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

    fileprivate func handle(identifier: UInt32) {
        guard let action = actionsByID[identifier] else {
            return
        }
        handler?(action)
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

            registrar.handle(identifier: identifier.id)
            return noErr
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
