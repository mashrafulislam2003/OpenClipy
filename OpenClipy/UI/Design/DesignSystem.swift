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
    static let popupFooterHeight: CGFloat = 24
}

enum AppIcon {
    private static var symbolCache: [String: NSImage] = [:]

    static func symbol(_ name: String, description: String? = nil) -> NSImage? {
        let key = "\(name)\u{0}\(description ?? "")"
        if let cached = symbolCache[key] {
            return cached
        }
        let image: NSImage?
        if name == "doc.on.clipboard" {
            image = drawnClipboardTemplate()
        } else {
            image = AppIconDrawing.image(named: name)
        }
        guard let image = image else {
            return nil
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        symbolCache[key] = image
        return image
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

private enum AppIconDrawing {
    private static let canvas: CGFloat = 18

    private static let supportedNames: Set<String> = [
        "square.grid.2x2.fill",
        "camera.viewfinder",
        "text.alignleft",
        "link",
        "paintpalette.fill",
        "envelope.fill",
        "phone.fill",
        "photo.fill",
        "play.rectangle.fill",
        "chevron.left.forwardslash.chevron.right",
        "folder.fill",
        "doc.fill",
        "keyboard",
        "note.text",
        "pin.fill",
        "doc.richtext",
        "photo",
        "doc",
        "paintpalette",
        "folder",
        "tag",
        "plus",
        "sidebar.left",
        "doc.on.doc",
        "pin",
        "trash",
        "trash.slash",
        "macwindow",
        "xmark",
        "chevron.down",
        "magnifyingglass",
        "exclamationmark.triangle.fill",
        "xmark.circle.fill"
    ]

    static func image(named name: String) -> NSImage? {
        guard supportedNames.contains(name) else {
            return nil
        }
        let image = NSImage(size: NSSize(width: canvas, height: canvas), flipped: true) { _ in
            draw(name)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func draw(_ name: String) {
        switch name {
        case "square.grid.2x2.fill":
            let origins = [
                NSPoint(x: 2.4, y: 2.4), NSPoint(x: 10.0, y: 2.4),
                NSPoint(x: 2.4, y: 10.0), NSPoint(x: 10.0, y: 10.0)
            ]
            for origin in origins {
                fill(roundedRect(NSRect(x: origin.x, y: origin.y, width: 5.6, height: 5.6), radius: 1.4))
            }

        case "camera.viewfinder":
            let brackets = NSBezierPath()
            let inset: CGFloat = 2.4
            let arm: CGFloat = 3.6
            let corner = canvas - inset
            brackets.move(to: NSPoint(x: inset, y: inset + arm))
            brackets.line(to: NSPoint(x: inset, y: inset))
            brackets.line(to: NSPoint(x: inset + arm, y: inset))
            brackets.move(to: NSPoint(x: corner - arm, y: inset))
            brackets.line(to: NSPoint(x: corner, y: inset))
            brackets.line(to: NSPoint(x: corner, y: inset + arm))
            brackets.move(to: NSPoint(x: corner, y: corner - arm))
            brackets.line(to: NSPoint(x: corner, y: corner))
            brackets.line(to: NSPoint(x: corner - arm, y: corner))
            brackets.move(to: NSPoint(x: inset + arm, y: corner))
            brackets.line(to: NSPoint(x: inset, y: corner))
            brackets.line(to: NSPoint(x: inset, y: corner - arm))
            stroke(brackets, width: 1.4)
            stroke(circle(center: NSPoint(x: 9, y: 9), radius: 3.1), width: 1.4)

        case "text.alignleft":
            let rows: [(CGFloat, CGFloat)] = [(4.4, 13.4), (7.8, 9.6), (11.2, 13.4), (14.6, 9.6)]
            for row in rows {
                stroke(line([NSPoint(x: 2.4, y: row.0), NSPoint(x: 2.4 + row.1, y: row.0)]), width: 1.6)
            }

        case "link":
            let centres = [NSPoint(x: 6.4, y: 11.6), NSPoint(x: 11.6, y: 6.4)]
            for centre in centres {
                let capsule = roundedRect(
                    NSRect(x: centre.x - 5.7, y: centre.y - 2.8, width: 11.4, height: 5.6),
                    radius: 2.8
                )
                stroke(rotated(capsule, degrees: -45, around: centre), width: 1.5)
            }

        case "paintpalette.fill":
            let palette = NSBezierPath(ovalIn: NSRect(x: 1.8, y: 3.2, width: 14.4, height: 11.8))
            for hole in paletteHoles() {
                palette.append(hole)
            }
            fill(palette, evenOdd: true)

        case "paintpalette":
            stroke(NSBezierPath(ovalIn: NSRect(x: 1.8, y: 3.2, width: 14.4, height: 11.8)), width: 1.5)
            let dots = [
                NSPoint(x: 6.0, y: 6.4), NSPoint(x: 9.5, y: 5.5), NSPoint(x: 12.6, y: 7.2)
            ]
            for dot in dots {
                fill(circle(center: dot, radius: 1.05))
            }
            stroke(circle(center: NSPoint(x: 11.9, y: 11.1), radius: 1.75), width: 1.4)

        case "envelope.fill":
            fill(roundedRect(NSRect(x: 2.2, y: 4.5, width: 13.6, height: 9.6), radius: 1.8))
            let flap = line([
                NSPoint(x: 3.5, y: 5.3),
                NSPoint(x: 9, y: 9.7),
                NSPoint(x: 14.5, y: 5.3)
            ])
            eraseStroke(flap, width: 1.4)

        case "phone.fill":
            let handset = NSBezierPath()
            handset.move(to: NSPoint(x: 4.7, y: 3.4))
            handset.curve(
                to: NSPoint(x: 14.6, y: 13.3),
                controlPoint1: NSPoint(x: 4.4, y: 9.6),
                controlPoint2: NSPoint(x: 8.4, y: 13.6)
            )
            stroke(handset, width: 2.6)
            let cap = roundedRect(NSRect(x: -2.6, y: -1.3, width: 5.2, height: 2.6), radius: 1.3)
            fill(transformed(cap, translate: NSPoint(x: 4.7, y: 3.4), rotate: -45))
            fill(transformed(cap, translate: NSPoint(x: 14.6, y: 13.3), rotate: -45))

        case "photo.fill":
            fill(roundedRect(NSRect(x: 2.0, y: 3.5, width: 14.0, height: 11.0), radius: 2.0))
            eraseFill(circle(center: NSPoint(x: 6.2, y: 7.0), radius: 1.35))
            let mountains = NSBezierPath()
            mountains.move(to: NSPoint(x: 3.4, y: 13.5))
            mountains.line(to: NSPoint(x: 7.3, y: 9.1))
            mountains.line(to: NSPoint(x: 9.8, y: 11.4))
            mountains.line(to: NSPoint(x: 11.7, y: 9.7))
            mountains.line(to: NSPoint(x: 14.6, y: 12.6))
            mountains.line(to: NSPoint(x: 14.6, y: 14.4))
            mountains.line(to: NSPoint(x: 3.4, y: 14.4))
            mountains.close()
            eraseFill(mountains)

        case "photo":
            stroke(roundedRect(NSRect(x: 2.0, y: 3.5, width: 14.0, height: 11.0), radius: 2.0), width: 1.5)
            fill(circle(center: NSPoint(x: 6.2, y: 7.0), radius: 1.25))
            stroke(line([
                NSPoint(x: 3.6, y: 13.0), NSPoint(x: 7.3, y: 9.3),
                NSPoint(x: 9.8, y: 11.6), NSPoint(x: 11.7, y: 9.9),
                NSPoint(x: 14.4, y: 12.4)
            ]), width: 1.4)

        case "play.rectangle.fill":
            let rectangle = roundedRect(NSRect(x: 1.8, y: 3.8, width: 14.4, height: 10.4), radius: 2.2)
            let triangle = NSBezierPath()
            triangle.move(to: NSPoint(x: 7.4, y: 6.4))
            triangle.line(to: NSPoint(x: 12.2, y: 9.0))
            triangle.line(to: NSPoint(x: 7.4, y: 11.6))
            triangle.close()
            rectangle.append(triangle)
            fill(rectangle, evenOdd: true)

        case "chevron.left.forwardslash.chevron.right":
            let code = NSBezierPath()
            code.move(to: NSPoint(x: 6.0, y: 5.2))
            code.line(to: NSPoint(x: 2.4, y: 9.0))
            code.line(to: NSPoint(x: 6.0, y: 12.8))
            code.move(to: NSPoint(x: 12.0, y: 5.2))
            code.line(to: NSPoint(x: 15.6, y: 9.0))
            code.line(to: NSPoint(x: 12.0, y: 12.8))
            code.move(to: NSPoint(x: 10.8, y: 4.2))
            code.line(to: NSPoint(x: 7.2, y: 13.8))
            stroke(code, width: 1.6)

        case "folder.fill":
            fill(folderPath())

        case "folder":
            stroke(folderPath(), width: 1.5)

        case "doc.fill":
            fill(documentPath())
            eraseStroke(foldLine(), width: 1.2)

        case "doc":
            stroke(documentPath(), width: 1.5)
            stroke(foldLine(), width: 1.2)

        case "doc.richtext":
            stroke(documentPath(), width: 1.5)
            stroke(foldLine(), width: 1.2)
            let rows: [(CGFloat, CGFloat)] = [(9.0, 12.2), (11.5, 12.2), (14.0, 10.2)]
            for row in rows {
                stroke(line([NSPoint(x: 5.6, y: row.0), NSPoint(x: row.1, y: row.0)]), width: 1.3)
            }

        case "note.text":
            stroke(roundedRect(NSRect(x: 3.0, y: 2.6, width: 12.0, height: 12.8), radius: 2.0), width: 1.5)
            let rows: [(CGFloat, CGFloat)] = [(6.2, 12.4), (9.3, 12.4), (12.4, 10.6)]
            for row in rows {
                stroke(line([NSPoint(x: 5.6, y: row.0), NSPoint(x: row.1, y: row.0)]), width: 1.4)
            }

        case "keyboard":
            stroke(roundedRect(NSRect(x: 2.0, y: 4.5, width: 14.0, height: 9.5), radius: 1.8), width: 1.4)
            for y in [CGFloat(7.0), CGFloat(9.4)] {
                var x: CGFloat = 4.0
                while x <= 13.0 {
                    fill(roundedRect(NSRect(x: x, y: y, width: 1.5, height: 1.5), radius: 0.4))
                    x += 2.0
                }
            }
            fill(roundedRect(NSRect(x: 5.3, y: 11.7, width: 7.4, height: 1.4), radius: 0.5))

        case "pin.fill":
            fill(roundedRect(NSRect(x: 6.4, y: 2.6, width: 5.2, height: 2.8), radius: 1.3))
            fill(roundedRect(NSRect(x: 7.5, y: 5.2, width: 3.0, height: 2.6), radius: 0.4))
            fill(roundedRect(NSRect(x: 5.0, y: 7.6, width: 8.0, height: 2.4), radius: 1.1))
            stroke(line([NSPoint(x: 9.0, y: 9.8), NSPoint(x: 9.0, y: 15.6)]), width: 1.6)

        case "pin":
            stroke(roundedRect(NSRect(x: 6.4, y: 2.6, width: 5.2, height: 2.8), radius: 1.3), width: 1.4)
            stroke(line([NSPoint(x: 7.6, y: 5.4), NSPoint(x: 7.6, y: 7.6)]), width: 1.4)
            stroke(line([NSPoint(x: 10.4, y: 5.4), NSPoint(x: 10.4, y: 7.6)]), width: 1.4)
            stroke(roundedRect(NSRect(x: 5.0, y: 7.6, width: 8.0, height: 2.4), radius: 1.1), width: 1.4)
            stroke(line([NSPoint(x: 9.0, y: 10.0), NSPoint(x: 9.0, y: 15.6)]), width: 1.5)

        case "tag":
            let shape = NSBezierPath()
            shape.move(to: NSPoint(x: -5.8, y: -4.0))
            shape.line(to: NSPoint(x: 2.0, y: -4.0))
            shape.line(to: NSPoint(x: 5.6, y: 0))
            shape.line(to: NSPoint(x: 2.0, y: 4.0))
            shape.line(to: NSPoint(x: -5.8, y: 4.0))
            shape.close()
            let centre = NSPoint(x: 9.0, y: 9.0)
            stroke(transformed(shape, translate: centre, rotate: 45), width: 1.4)
            let hole = circle(center: NSPoint(x: -2.6, y: 0), radius: 1.05)
            stroke(transformed(hole, translate: centre, rotate: 45), width: 1.3)

        case "plus":
            stroke(line([NSPoint(x: 3.6, y: 9.0), NSPoint(x: 14.4, y: 9.0)]), width: 1.8)
            stroke(line([NSPoint(x: 9.0, y: 3.6), NSPoint(x: 9.0, y: 14.4)]), width: 1.8)

        case "sidebar.left":
            stroke(roundedRect(NSRect(x: 2.0, y: 3.2, width: 14.0, height: 11.6), radius: 2.0), width: 1.5)
            stroke(line([NSPoint(x: 6.8, y: 3.2), NSPoint(x: 6.8, y: 14.8)]), width: 1.4)
            fill(roundedRect(NSRect(x: 3.3, y: 4.5, width: 2.5, height: 9.0), radius: 0.8))

        case "doc.on.doc":
            let back = roundedRect(NSRect(x: 6.3, y: 2.4, width: 9.2, height: 10.8), radius: 1.6)
            let front = roundedRect(NSRect(x: 2.8, y: 5.4, width: 9.2, height: 10.8), radius: 1.6)
            stroke(back, width: 1.4)
            eraseFill(front)
            stroke(front, width: 1.4)

        case "trash":
            drawTrash()

        case "trash.slash":
            drawTrash()
            let slash = line([NSPoint(x: 15.0, y: 2.4), NSPoint(x: 3.0, y: 15.6)])
            eraseStroke(slash, width: 3.4)
            stroke(slash, width: 1.6)

        case "macwindow":
            stroke(roundedRect(NSRect(x: 2.0, y: 3.2, width: 14.0, height: 11.6), radius: 2.0), width: 1.5)
            stroke(line([NSPoint(x: 2.0, y: 6.4), NSPoint(x: 16.0, y: 6.4)]), width: 1.2)

        case "xmark":
            let cross = NSBezierPath()
            cross.move(to: NSPoint(x: 4.5, y: 4.5))
            cross.line(to: NSPoint(x: 13.5, y: 13.5))
            cross.move(to: NSPoint(x: 13.5, y: 4.5))
            cross.line(to: NSPoint(x: 4.5, y: 13.5))
            stroke(cross, width: 1.8)

        case "chevron.down":
            stroke(line([NSPoint(x: 4.6, y: 6.6), NSPoint(x: 9.0, y: 11.0), NSPoint(x: 13.4, y: 6.6)]), width: 1.7)

        case "magnifyingglass":
            stroke(circle(center: NSPoint(x: 7.8, y: 7.8), radius: 4.7), width: 1.7)
            stroke(line([NSPoint(x: 11.4, y: 11.4), NSPoint(x: 15.4, y: 15.4)]), width: 1.9)

        case "exclamationmark.triangle.fill":
            let triangle = NSBezierPath()
            triangle.move(to: NSPoint(x: 9.0, y: 2.6))
            triangle.line(to: NSPoint(x: 15.9, y: 15.0))
            triangle.line(to: NSPoint(x: 2.1, y: 15.0))
            triangle.close()
            fill(triangle)
            stroke(triangle, width: 1.0)
            eraseStroke(line([NSPoint(x: 9.0, y: 6.4), NSPoint(x: 9.0, y: 11.0)]), width: 1.8)
            eraseFill(circle(center: NSPoint(x: 9.0, y: 13.0), radius: 0.95))

        case "xmark.circle.fill":
            fill(circle(center: NSPoint(x: 9.0, y: 9.0), radius: 6.8))
            let cross = NSBezierPath()
            cross.move(to: NSPoint(x: 6.2, y: 6.2))
            cross.line(to: NSPoint(x: 11.8, y: 11.8))
            cross.move(to: NSPoint(x: 11.8, y: 6.2))
            cross.line(to: NSPoint(x: 6.2, y: 11.8))
            eraseStroke(cross, width: 1.8)

        default:
            break
        }
    }

    private static func paletteHoles() -> [NSBezierPath] {
        [
            circle(center: NSPoint(x: 6.0, y: 6.4), radius: 1.05),
            circle(center: NSPoint(x: 9.5, y: 5.5), radius: 1.05),
            circle(center: NSPoint(x: 12.6, y: 7.2), radius: 1.05),
            circle(center: NSPoint(x: 11.9, y: 11.1), radius: 1.75)
        ]
    }

    private static func folderPath() -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 1.8, y: 4.2))
        path.line(to: NSPoint(x: 6.6, y: 4.2))
        path.line(to: NSPoint(x: 8.0, y: 5.8))
        path.line(to: NSPoint(x: 16.2, y: 5.8))
        path.line(to: NSPoint(x: 16.2, y: 15.2))
        path.line(to: NSPoint(x: 1.8, y: 15.2))
        path.close()
        return path
    }

    private static func documentPath() -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 3.6, y: 2.6))
        path.line(to: NSPoint(x: 10.4, y: 2.6))
        path.line(to: NSPoint(x: 14.4, y: 6.6))
        path.line(to: NSPoint(x: 14.4, y: 15.4))
        path.line(to: NSPoint(x: 3.6, y: 15.4))
        path.close()
        return path
    }

    private static func foldLine() -> NSBezierPath {
        line([
            NSPoint(x: 10.4, y: 2.6),
            NSPoint(x: 10.4, y: 6.6),
            NSPoint(x: 14.4, y: 6.6)
        ])
    }

    private static func drawTrash() {
        let body = NSBezierPath()
        body.move(to: NSPoint(x: 4.6, y: 5.4))
        body.line(to: NSPoint(x: 4.0, y: 14.5))
        body.line(to: NSPoint(x: 4.9, y: 15.4))
        body.line(to: NSPoint(x: 13.1, y: 15.4))
        body.line(to: NSPoint(x: 14.0, y: 14.5))
        body.line(to: NSPoint(x: 13.4, y: 5.4))
        stroke(body, width: 1.4)

        stroke(line([NSPoint(x: 2.4, y: 4.8), NSPoint(x: 15.6, y: 4.8)]), width: 1.5)
        stroke(line([
            NSPoint(x: 6.8, y: 4.8),
            NSPoint(x: 6.8, y: 3.4),
            NSPoint(x: 7.7, y: 2.6),
            NSPoint(x: 10.3, y: 2.6),
            NSPoint(x: 11.2, y: 3.4),
            NSPoint(x: 11.2, y: 4.8)
        ]), width: 1.4)
        stroke(line([NSPoint(x: 7.2, y: 7.4), NSPoint(x: 7.5, y: 13.0)]), width: 1.2)
        stroke(line([NSPoint(x: 10.8, y: 7.4), NSPoint(x: 10.5, y: 13.0)]), width: 1.2)
    }

    private static func roundedRect(_ rect: NSRect, radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    }

    private static func circle(center: NSPoint, radius: CGFloat) -> NSBezierPath {
        NSBezierPath(
            ovalIn: NSRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
        )
    }

    private static func line(_ points: [NSPoint]) -> NSBezierPath {
        let path = NSBezierPath()
        guard let first = points.first else {
            return path
        }
        path.move(to: first)
        for point in points.dropFirst() {
            path.line(to: point)
        }
        return path
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.black.setStroke()
        path.stroke()
    }

    private static func fill(_ path: NSBezierPath, evenOdd: Bool = false) {
        path.windingRule = evenOdd ? .evenOdd : .nonZero
        NSColor.black.setFill()
        path.fill()
    }

    private static func rotated(_ path: NSBezierPath, degrees: CGFloat, around center: NSPoint) -> NSBezierPath {
        guard let copy = path.copy() as? NSBezierPath else {
            return path
        }
        let transform = NSAffineTransform()
        transform.translateX(by: center.x, yBy: center.y)
        transform.rotate(byDegrees: degrees)
        transform.translateX(by: -center.x, yBy: -center.y)
        copy.transform(using: transform as AffineTransform)
        return copy
    }

    private static func transformed(
        _ path: NSBezierPath,
        translate: NSPoint,
        rotate degrees: CGFloat
    ) -> NSBezierPath {
        guard let copy = path.copy() as? NSBezierPath else {
            return path
        }
        let transform = NSAffineTransform()
        transform.translateX(by: translate.x, yBy: translate.y)
        transform.rotate(byDegrees: degrees)
        copy.transform(using: transform as AffineTransform)
        return copy
    }

    private static func eraseFill(_ path: NSBezierPath) {
        guard let context = NSGraphicsContext.current else {
            return
        }
        context.saveGraphicsState()
        context.cgContext.setBlendMode(.clear)
        NSColor.black.setFill()
        path.fill()
        context.restoreGraphicsState()
    }

    private static func eraseStroke(_ path: NSBezierPath, width: CGFloat) {
        guard let context = NSGraphicsContext.current else {
            return
        }
        context.saveGraphicsState()
        context.cgContext.setBlendMode(.clear)
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.black.setStroke()
        path.stroke()
        context.restoreGraphicsState()
    }
}
