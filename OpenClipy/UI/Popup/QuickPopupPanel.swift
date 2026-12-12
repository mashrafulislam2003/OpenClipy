import AppKit

final class QuickPopupPanel: NSPanel {
    var onConfirm: (() -> Void)?
    var onPaste: (() -> Void)?
    var onCancel: (() -> Void)?
    var onCopyShortcut: (() -> Void)?
    var onSearchShortcut: (() -> Void)?

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command),
           let characters = event.charactersIgnoringModifiers?.lowercased() {
            switch characters {
            case "c":
                onCopyShortcut?()
                return
            case "f":
                onSearchShortcut?()
                return
            default:
                break
            }
        }

        switch event.keyCode {
        case 36, 76:
            if event.modifierFlags.contains(.option) {
                onPaste?()
            } else {
                onConfirm?()
            }
        case 53:
            onCancel?()
        default:
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
