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

enum AppAppearance {
    static func isDark(_ appearance: NSAppearance) -> Bool {
        if #available(macOS 10.14, *) {
            return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        // `darkAqua` does not exist before 10.14; the popup forces
        // `vibrantDark` on 10.13, so treat that as dark as well.
        return appearance.name == .vibrantDark
    }
}

enum AppPalette {
    struct Pair {
        let light: NSColor
        let dark: NSColor

        func resolved(for appearance: NSAppearance) -> NSColor {
            AppAppearance.isDark(appearance) ? dark : light
        }
    }

    static let windowBase = Pair(light: rgb(0xE9E9EC), dark: rgb(0x1B1B1D))
    static let panelSurface = Pair(light: rgb(0xF6F6F8), dark: rgb(0x262629))
    static let elevatedSurface = Pair(light: rgb(0xFFFFFF), dark: rgb(0x303034))
    static let insetSurface = Pair(light: rgb(0xFFFFFF), dark: rgb(0x1F1F22))
    static let rowSelected = Pair(light: rgb(0x007AFF), dark: rgb(0x0A84FF))
    static let librarySelection = Pair(
        light: NSColor(srgbRed: 0.17, green: 0.47, blue: 1.0, alpha: 0.12),
        dark: NSColor(srgbRed: 0.35, green: 0.58, blue: 1.0, alpha: 0.28)
    )
    static let rowHover = Pair(
        light: NSColor.black.withAlphaComponent(0.05),
        dark: NSColor.white.withAlphaComponent(0.07)
    )
    static let chipFill = Pair(light: rgb(0xEBEBEF), dark: rgb(0x3A3A3E))
    static let chipStroke = Pair(light: rgb(0xD6D6DB), dark: rgb(0x47474C))
    static let separator = Pair(light: rgb(0xD9D9DE), dark: rgb(0x3A3A3E))
    static let secondaryText = Pair(light: rgb(0x6E6E73), dark: rgb(0x9A9AA0))
    static let preferredText = Pair(light: rgb(0x1D1D1F), dark: rgb(0xF2F2F4))
    static let accent = Pair(light: rgb(0x007AFF), dark: rgb(0x0A84FF))
    static let destructive = Pair(light: rgb(0xE03131), dark: rgb(0xFF6B6B))
    static let libraryCanvas = Pair(light: rgb(0xF2F6FB), dark: rgb(0x0E0F12))
    static let librarySidebar = Pair(light: rgb(0xFFFFFF), dark: rgb(0x17181C))
    static let librarySurface = Pair(light: rgb(0xFFFFFF), dark: rgb(0x1B1C21))
    static let islandSurface = Pair(light: rgb(0xF7F8FA), dark: rgb(0x0B0B0D))
    static let islandCard = Pair(light: rgb(0xFFFFFF), dark: rgb(0x34343A))
    static let islandStroke = Pair(light: rgb(0xDCDCE2), dark: rgb(0x45454D))
    static let popupSurface = Pair(
        light: NSColor(srgbRed: 0.965, green: 0.965, blue: 0.978, alpha: 0.96),
        dark: NSColor(srgbRed: 0.165, green: 0.165, blue: 0.180, alpha: 0.96)
    )
    static let tagBlue = Pair(light: rgb(0x2C77FF), dark: rgb(0x5AA2FF))
    static let tagGreen = Pair(light: rgb(0x1FA855), dark: rgb(0x3DDC84))
    static let tagOrange = Pair(light: rgb(0xE9781A), dark: rgb(0xFF9F43))
    static let tagPurple = Pair(light: rgb(0x7C4DFF), dark: rgb(0xB18CFF))
    static let tagRed = Pair(light: rgb(0xE0395A), dark: rgb(0xFF6B8A))
    static let tagTeal = Pair(light: rgb(0x12A594), dark: rgb(0x2ED3C0))

    private static func rgb(_ value: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: 1.0
        )
    }
}

enum AppMetrics {
    static let listRowHeight: CGFloat = 46
    static let compactRowHeight: CGFloat = 38
    static let sidebarRowHeight: CGFloat = 32
    static let sidebarGroupRowHeight: CGFloat = 26
    static let sidebarWidth: CGFloat = 240
    static let sidebarMinimumWidth: CGFloat = 220
    static let sidebarMaximumWidth: CGFloat = 340
    static let detailWidth: CGFloat = 320
    static let detailMinimumWidth: CGFloat = 250
    static let popupWidth: CGFloat = 560
    static let popupHeight: CGFloat = 480
    static let cardCornerRadius: CGFloat = 10
    static let controlCornerRadius: CGFloat = 6
    static let previewImageHeight: CGFloat = 180
    static let gridItemWidth: CGFloat = 180
    static let gridItemHeight: CGFloat = 112
    static let panelCornerRadius: CGFloat = 14
    static let panelInset: CGFloat = 12
    static let windowTopInset: CGFloat = 34
    static let categoryTileSize: CGFloat = 26
    static let listLeadingTileSize: CGFloat = 26
    static let tagChipHeight: CGFloat = 24
    static let detailCardInset: CGFloat = 14
    static let pasteButtonHeight: CGFloat = 38
    static let listThumbnailSize: CGFloat = 32
    static let headerHeight: CGFloat = 56
    static let notesEditorHeight: CGFloat = 88
    static let islandWidth: CGFloat = 680
    static let islandHeight: CGFloat = 520

    static let islandExpandedHeight: CGFloat = 460
    static let islandCardWidth: CGFloat = 376
    static let islandCardHeight: CGFloat = 64
    static let islandCornerRadius: CGFloat = 16
    static let islandCardCornerRadius: CGFloat = 10

    static let popupInset: CGFloat = 16
    static let popupHeaderHeight: CGFloat = 26
    static let popupCategoryHeight: CGFloat = 26
    static let popupPreviewWidth: CGFloat = 260
    static let popupCardSpacing: CGFloat = 8
    static let popupPermissionHeight: CGFloat = 34
    static let popupFooterHeight: CGFloat = 16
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
            return "square.grid.2x2.fill"
        case .screenshots:
            return "camera.viewfinder"
        case .text:
            return "text.alignleft"
        case .links:
            return "link"
        case .colors:
            return "paintpalette.fill"
        case .email:
            return "envelope.fill"
        case .phone:
            return "phone.fill"
        case .images:
            return "photo.fill"
        case .videos:
            return "play.rectangle.fill"
        case .snippets:
            return "chevron.left.forwardslash.chevron.right"
        case .folders:
            return "folder.fill"
        case .files:
            return "doc.fill"
        case .shortcuts:
            return "keyboard"
        case .notes:
            return "note.text"
        case .pinned:
            return "pin.fill"
        }
    }

    static func categoryTint(for category: ManagerCategory) -> NSColor {
        switch category {
        case .all:
            return tint(0x2C77FF)
        case .screenshots:
            return tint(0xD62EF0)
        case .text:
            return tint(0x8D8D92)
        case .links:
            return tint(0x2ACB4E)
        case .colors:
            return tint(0xFF4D6D)
        case .email:
            return tint(0x6271FF)
        case .phone:
            return tint(0x2EC4B6)
        case .images:
            return tint(0x0086FF)
        case .videos:
            return tint(0xFF3B30)
        case .snippets:
            return tint(0xF59E0B)
        case .folders:
            return tint(0x61ACDD)
        case .files:
            return tint(0xF4C430)
        case .shortcuts:
            return tint(0xF97316)
        case .notes:
            return tint(0x14B8A6)
        case .pinned:
            return tint(0x0A84FF)
        }
    }

    static func contentTypeTint(for type: ClipboardContentType?) -> NSColor {
        switch type {
        case .text:
            return tint(0x2563EB)
        case .richText:
            return tint(0x8B5CF6)
        case .html:
            return tint(0xEC4899)
        case .image:
            return tint(0xA855F7)
        case .link:
            return tint(0x0EA5E9)
        case .file:
            return tint(0xF97316)
        case .color:
            return tint(0xF43F5E)
        case .none:
            return tint(0x6B7280)
        }
    }

    static func sourceAppImage(bundleIdentifier: String?) -> NSImage? {
        guard let identifier = bundleIdentifier, !identifier.isEmpty else {
            return nil
        }
        if let cached = sourceIconCache[identifier] {
            return cached
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else {
            return nil
        }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        sourceIconCache[identifier] = image
        return image
    }

    private static var sourceIconCache: [String: NSImage] = [:]

    private static func tint(_ value: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: 1.0
        )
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
