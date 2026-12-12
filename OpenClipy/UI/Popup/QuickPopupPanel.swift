import AppKit

final class QuickPopupPanel: NSPanel {
    var onPaste: (() -> Void)?
    var onCancel: (() -> Void)?
    var onCopyShortcut: (() -> Void)?
    var onSearchShortcut: (() -> Void)?
    var onPinShortcut: (() -> Void)?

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
            case "p":
                onPinShortcut?()
                return
            default:
                break
            }
        }

        switch event.keyCode {
        case 36, 76:
            onPaste?()
        case 53:
            onCancel?()
        default:
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    @objc func copy(_ sender: Any?) {
        onCopyShortcut?()
    }
}
