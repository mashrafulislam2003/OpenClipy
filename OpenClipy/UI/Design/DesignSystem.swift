import AppKit

enum AppSpacing {
    static let hairline: CGFloat = 1
    static let tight: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let extraLarge: CGFloat = 20
    static let section: CGFloat = 24
}

enum AppTypography {
    // AppKit text styles require macOS 11. Use their documented point sizes so
    // the interface stays visually consistent on the 10.13 deployment target.
    static var headline: NSFont {
        NSFont.systemFont(ofSize: 13, weight: .semibold)
    }

    static var body: NSFont {
        NSFont.systemFont(ofSize: 13)
    }

    static var callout: NSFont {
        NSFont.systemFont(ofSize: 12)
    }

    static var subheadline: NSFont {
        NSFont.systemFont(ofSize: 11)
    }

    static var footnote: NSFont {
        NSFont.systemFont(ofSize: 10)
    }

    static var caption: NSFont {
        NSFont.systemFont(ofSize: 10)
    }

    static var smallCaption: NSFont {
        NSFont.systemFont(ofSize: 9)
    }

    static var itemTitle: NSFont {
        NSFont.systemFont(ofSize: 13)
    }

    static var itemSubtitle: NSFont {
        NSFont.systemFont(ofSize: 11)
    }

    static var badge: NSFont {
        NSFont.userFixedPitchFont(ofSize: 9) ?? NSFont.systemFont(ofSize: 9)
    }
}

enum AppColors {
    static var label: NSColor { .labelColor }
    static var secondaryLabel: NSColor { .secondaryLabelColor }
    static var tertiaryLabel: NSColor { .tertiaryLabelColor }
    static var separator: NSColor {
        if #available(macOS 10.14, *) {
            return .separatorColor
        }
        return .gridColor
    }

    static var contentBackground: NSColor { .controlBackgroundColor }
    static var windowBackground: NSColor { .windowBackgroundColor }

    static var selection: NSColor {
        if #available(macOS 10.14, *) {
            return .selectedContentBackgroundColor
        }
        return .selectedControlColor
    }

    static var accent: NSColor {
        if #available(macOS 10.14, *) {
            return .controlAccentColor
        }
        return .systemBlue
    }

    static var hoverFill: NSColor {
        NSColor.quaternaryLabelColor.withAlphaComponent(0.55)
    }

    static var destructive: NSColor {
        .systemRed
    }
}

enum AppMetrics {
    static let listRowHeight: CGFloat = 46
    static let compactRowHeight: CGFloat = 38
    static let sidebarRowHeight: CGFloat = 28
    static let sidebarGroupRowHeight: CGFloat = 24
    static let sidebarWidth: CGFloat = 200
    static let sidebarMinimumWidth: CGFloat = 180
    static let sidebarMaximumWidth: CGFloat = 300
    static let detailWidth: CGFloat = 300
    static let detailMinimumWidth: CGFloat = 240
    static let popupWidth: CGFloat = 560
    static let popupHeight: CGFloat = 480
    static let cardCornerRadius: CGFloat = 10
    static let controlCornerRadius: CGFloat = 6
    static let previewImageHeight: CGFloat = 180
    static let gridItemWidth: CGFloat = 180
    static let gridItemHeight: CGFloat = 112
}

enum AppIcon {
    static func symbol(_ name: String, description: String? = nil) -> NSImage? {
        if #available(macOS 11.0, *) {
            return NSImage(systemSymbolName: name, accessibilityDescription: description)
        }
        return nil
    }

    static func categorySymbol(for category: ManagerCategory) -> String? {
        switch category {
        case .all:
            return "tray.full"
        case .pinned:
            return "pin"
        case .text:
            return "text.alignleft"
        case .richText:
            return "doc.richtext"
        case .html:
            return "chevron.left.forwardslash.chevron.right"
        case .image:
            return "photo"
        case .link:
            return "link"
        case .file:
            return "doc"
        case .color:
            return "paintpalette"
        case .code:
            return "curlybraces"
        case .email:
            return "envelope"
        case .phone:
            return "phone"
        }
    }

    static func contentTypeSymbol(for type: ClipboardContentType?) -> String? {
        switch type {
        case .text:
            return "text.alignleft"
        case .richText:
            return "doc.richtext"
        case .html:
            return "chevron.left.forwardslash.chevron.right"
        case .image:
            return "photo"
        case .link:
            return "link"
        case .file:
            return "doc"
        case .color:
            return "paintpalette"
        case .none:
            return nil
        }
    }

    static func statusItemImage() -> NSImage? {
        if let symbol = symbol("doc.on.clipboard", description: "OpenClipy") {
            symbol.isTemplate = true
            return symbol
        }
        return drawnClipboardTemplate()
    }

    static func drawnClipboardTemplate() -> NSImage? {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            let body = NSRect(x: 3.5, y: 1.5, width: 11, height: 14)
            let bodyPath = NSBezierPath(roundedRect: body, xRadius: 2, yRadius: 2)
            bodyPath.lineWidth = 1.4
            NSColor.black.setStroke()
            bodyPath.stroke()

            let clip = NSRect(x: 6.5, y: 14, width: 5, height: 2.5)
            let clipPath = NSBezierPath(roundedRect: clip, xRadius: 1, yRadius: 1)
            clipPath.lineWidth = 1.4
            clipPath.stroke()

            let linePath = NSBezierPath()
            for y in stride(from: CGFloat(10.5), through: 5.0, by: -2.75) {
                linePath.move(to: NSPoint(x: 6, y: y))
                linePath.line(to: NSPoint(x: 12, y: y))
            }
            linePath.lineWidth = 1.2
            linePath.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}

enum AppMotion {
    static var isReduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static var popupAnimationBehavior: NSWindow.AnimationBehavior {
        isReduced ? .none : .utilityWindow
    }
}

enum AccessibilitySupport {
    static func announceChange(of element: Any?) {
        guard let element = element else {
            return
        }
        NSAccessibility.post(element: element, notification: .valueChanged)
    }
}
