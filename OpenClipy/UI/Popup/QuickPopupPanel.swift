import AppKit

final class QuickPopupPanel: NSPanel {
    static let cornerRadius: CGFloat = 14

    /// The popup is intentionally a dark utility surface. `darkAqua` is only
    /// available from 10.14, so fall back to `vibrantDark` on the 10.13 baseline.
    static var popupAppearance: NSAppearance? {
        if #available(macOS 10.14, *) {
            return NSAppearance(named: .darkAqua)
        }
        return NSAppearance(named: .vibrantDark)
    }

    var onPaste: (() -> Void)?
    var onCancel: (() -> Void)?
    var onCopyShortcut: (() -> Void)?
    var onSearchShortcut: (() -> Void)?
    var onPinShortcut: (() -> Void)?
    var onMoveSelection: ((Int) -> Void)?
    var onOpenLibrary: (() -> Void)?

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
            case "o":
                onOpenLibrary?()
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
        case 123, 126:
            onMoveSelection?(-1)
        case 124, 125:
            onMoveSelection?(1)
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

    /// Makes the borderless window itself adopt the popup's rounded shape.
    ///
    /// `NSVisualEffectView` renders its `behindWindow` backdrop at the window
    /// level, so a corner radius on the effect view alone leaves a rectangular
    /// backdrop and a square shadow. Rounding and clipping the window's frame
    /// view gives the window server a rounded opaque shape; the effect view's
    /// mask image shapes the vibrancy itself.
    func configureRoundedChrome() {
        backgroundColor = .clear
        isOpaque = false

        guard let frameView = contentView?.superview else {
            return
        }
        frameView.wantsLayer = true
        frameView.layer?.cornerRadius = Self.cornerRadius
        frameView.layer?.masksToBounds = true
        frameView.layer?.backgroundColor = NSColor.clear.cgColor
    }
}
