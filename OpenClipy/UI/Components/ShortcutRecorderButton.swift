import AppKit

final class ShortcutRecorderButton: NSButton {
    private(set) var hotKey: HotKey
    var onChange: ((HotKey) -> Void)?

    private var isRecording = false

    init(hotKey: HotKey) {
        self.hotKey = hotKey
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(startRecording)
        title = hotKey.displayString
        focusRingType = .default
        updateAccessibilityDescription()
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutRecorderButton does not support NSCoder")
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    func updateHotKey(_ hotKey: HotKey) {
        self.hotKey = hotKey
        title = hotKey.displayString
        updateAccessibilityDescription()
    }

    @objc private func startRecording() {
        isRecording = true
        title = "Press shortcut…"
        bezelColor = AppColors.accent.withAlphaComponent(0.25)
        setAccessibilityLabel("Recording shortcut. Press a key combination.")
        setAccessibilityHelp("Press Escape to cancel.")
        window?.makeFirstResponder(self)
    }

    private func updateAccessibilityDescription() {
        setAccessibilityLabel("Shortcut: \(hotKey.displayString)")
        setAccessibilityHelp("Click to record a new shortcut.")
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        if event.keyCode == 53 {
            cancelRecording()
            return
        }

        let modifiers = ShortcutRecorderButton.carbonModifiers(from: event.modifierFlags)
        guard modifiers != 0 else {
            NSSound.beep()
            return
        }

        let captured = HotKey(keyCode: UInt32(event.keyCode), modifiers: modifiers)
        hotKey = captured
        isRecording = false
        title = captured.displayString
        bezelColor = nil
        updateAccessibilityDescription()
        onChange?(captured)
    }

    override func resignFirstResponder() -> Bool {
        if isRecording {
            cancelRecording()
        }
        return super.resignFirstResponder()
    }

    private func cancelRecording() {
        isRecording = false
        title = hotKey.displayString
        bezelColor = nil
        updateAccessibilityDescription()
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers: UInt32 = 0

        if flags.contains(.command) {
            modifiers |= HotKey.command
        }
        if flags.contains(.option) {
            modifiers |= HotKey.option
        }
        if flags.contains(.shift) {
            modifiers |= HotKey.shift
        }
        if flags.contains(.control) {
            modifiers |= HotKey.control
        }

        return modifiers
    }
}
