import AppKit

final class HoverRowView: NSTableRowView {
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard isHovered, !isSelected else {
            return
        }
        AppColors.hoverFill.setFill()
        dirtyRect.fill()
    }
}

final class ContentTypeBadgeView: NSView {
    private let imageView = NSImageView()
    private let badgeLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        imageView.imageScaling = .scaleProportionallyDown
        imageView.isHidden = true

        badgeLabel.font = AppTypography.badge
        badgeLabel.textColor = AppColors.secondaryLabel
        badgeLabel.alignment = .center

        addSubview(imageView)
        addSubview(badgeLabel)
        for view in [imageView, badgeLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 18),
            imageView.heightAnchor.constraint(equalToConstant: 18),
            badgeLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            badgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ContentTypeBadgeView does not support NSCoder")
    }

    func configure(
        contentType: ClipboardContentType?,
        fallbackText: String,
        accessibleText: String
    ) {
        let symbol = AppIcon.contentTypeSymbol(for: contentType).flatMap {
            AppIcon.symbol($0, description: accessibleText)
        }

        if let symbol = symbol {
            imageView.image = symbol
            if #available(macOS 10.14, *) {
                imageView.contentTintColor = AppColors.secondaryLabel
            }
            imageView.isHidden = false
            badgeLabel.isHidden = true
        } else {
            imageView.isHidden = true
            badgeLabel.stringValue = fallbackText
            badgeLabel.isHidden = false
        }

        setAccessibilityLabel(accessibleText)
        setAccessibilityRole(.image)
    }
}

struct ThemedPanelCorners: OptionSet {
    let rawValue: Int

    static let topLeft = ThemedPanelCorners(rawValue: 1 << 0)
    static let topRight = ThemedPanelCorners(rawValue: 1 << 1)
    static let bottomRight = ThemedPanelCorners(rawValue: 1 << 2)
    static let bottomLeft = ThemedPanelCorners(rawValue: 1 << 3)
    static let all: ThemedPanelCorners = [.topLeft, .topRight, .bottomRight, .bottomLeft]
    static let left: ThemedPanelCorners = [.topLeft, .bottomLeft]
    static let right: ThemedPanelCorners = [.topRight, .bottomRight]
}

final class ThemedPanelView: NSView {
    var fill: AppPalette.Pair = AppPalette.panelSurface
    var corners: ThemedPanelCorners = .all {
        didSet { needsDisplay = true }
    }
    var cornerRadius: CGFloat = AppMetrics.panelCornerRadius {
        didSet { needsDisplay = true }
    }
    var strokeColor: AppPalette.Pair? {
        didSet { needsDisplay = true }
    }

    override var isOpaque: Bool {
        false
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = roundedPath(in: bounds)
        fill.resolved(for: effectiveAppearance).setFill()
        path.fill()

        if let strokeColor = strokeColor {
            strokeColor.resolved(for: effectiveAppearance).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private func roundedPath(in rect: NSRect) -> NSBezierPath {
        let path = NSBezierPath()
        let topLeft = corners.contains(.topLeft) ? cornerRadius : 0
        let topRight = corners.contains(.topRight) ? cornerRadius : 0
        let bottomRight = corners.contains(.bottomRight) ? cornerRadius : 0
        let bottomLeft = corners.contains(.bottomLeft) ? cornerRadius : 0

        path.move(to: NSPoint(x: rect.minX + bottomLeft, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX - bottomRight, y: rect.minY))
        if bottomRight > 0 {
            path.appendArc(
                withCenter: NSPoint(x: rect.maxX - bottomRight, y: rect.minY + bottomRight),
                radius: bottomRight,
                startAngle: -90,
                endAngle: 0,
                clockwise: false
            )
        }
        path.line(to: NSPoint(x: rect.maxX, y: rect.maxY - topRight))
        if topRight > 0 {
            path.appendArc(
                withCenter: NSPoint(x: rect.maxX - topRight, y: rect.maxY - topRight),
                radius: topRight,
                startAngle: 0,
                endAngle: 90,
                clockwise: false
            )
        }
        path.line(to: NSPoint(x: rect.minX + topLeft, y: rect.maxY))
        if topLeft > 0 {
            path.appendArc(
                withCenter: NSPoint(x: rect.minX + topLeft, y: rect.maxY - topLeft),
                radius: topLeft,
                startAngle: 90,
                endAngle: 180,
                clockwise: false
            )
        }
        path.line(to: NSPoint(x: rect.minX, y: rect.minY + bottomLeft))
        if bottomLeft > 0 {
            path.appendArc(
                withCenter: NSPoint(x: rect.minX + bottomLeft, y: rect.minY + bottomLeft),
                radius: bottomLeft,
                startAngle: 180,
                endAngle: 270,
                clockwise: false
            )
        }
        path.close()
        return path
    }
}

final class IconTileView: NSView {
    private let imageView = NSImageView()
    private let fallbackLabel = NSTextField(labelWithString: "")
    private var tileColor: NSColor = .clear
    private var showsTile = true
    private var cornerRadius: CGFloat = 6

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        imageView.imageScaling = .scaleProportionallyDown
        imageView.isHidden = true

        fallbackLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        fallbackLabel.textColor = .white
        fallbackLabel.alignment = .center
        fallbackLabel.isHidden = true

        for view in [imageView, fallbackLabel] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.62),
            imageView.heightAnchor.constraint(equalTo: heightAnchor, multiplier: 0.62),
            fallbackLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            fallbackLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            fallbackLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            fallbackLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("IconTileView does not support NSCoder")
    }

    func configure(category: ManagerCategory) {
        configure(
            symbolName: AppIcon.categorySymbol(for: category),
            fallback: String(category.title.prefix(1)),
            tint: AppIcon.categoryTint(for: category),
            accessibleText: category.title
        )
    }

    func configure(contentType: ClipboardContentType?, badge: String) {
        configure(
            symbolName: AppIcon.contentTypeSymbol(for: contentType),
            fallback: String(badge.prefix(1)),
            tint: AppIcon.contentTypeTint(for: contentType),
            accessibleText: badge
        )
    }

    func configure(symbolName: String?, fallback: String, tint: NSColor, accessibleText: String) {
        tileColor = tint
        showsTile = true
        setAccessibilityLabel(accessibleText)
        setAccessibilityRole(.image)

        if let symbolName = symbolName,
           let symbol = AppIcon.symbol(symbolName, description: accessibleText) {
            symbol.isTemplate = true
            imageView.image = symbol
            if #available(macOS 10.14, *) {
                imageView.contentTintColor = .white
            }
            imageView.isHidden = false
            fallbackLabel.isHidden = true
        } else {
            imageView.image = nil
            imageView.isHidden = true
            fallbackLabel.stringValue = String(fallback.prefix(1)).uppercased()
            fallbackLabel.isHidden = false
        }
        needsDisplay = true
    }

    func configure(image: NSImage, accessibleText: String) {
        tileColor = .clear
        showsTile = false
        imageView.image = image
        if #available(macOS 10.14, *) {
            imageView.contentTintColor = nil
        }
        imageView.isHidden = false
        fallbackLabel.isHidden = true
        setAccessibilityLabel(accessibleText)
        setAccessibilityRole(.image)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if showsTile {
            let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
            tileColor.setFill()
            path.fill()
        }
    }
}

final class TagChipButton: NSButton {
    enum Style {
        case tag
        case add
    }

    private let chipStyle: Style
    private(set) var isActive = false
    private var tintPair: AppPalette.Pair?

    init(title: String, style: Style = .tag, target: AnyObject?, action: Selector?) {
        self.chipStyle = style
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        wantsLayer = true
        setButtonType(.momentaryChange)
        configureTitle(title)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) {
        fatalError("TagChipButton does not support NSCoder")
    }

    func setActive(_ active: Bool) {
        guard active != isActive else {
            return
        }
        isActive = active
        needsDisplay = true
        refreshTitle()
    }

    func setTint(_ tint: AppPalette.Pair?) {
        tintPair = tint
        needsDisplay = true
        refreshTitle()
    }

    private func configureTitle(_ title: String) {
        self.title = title
        refreshTitle()
    }

    private func refreshTitle() {
        let color: NSColor
        if isActive {
            color = .white
        } else if let tintPair = tintPair {
            color = tintPair.resolved(for: effectiveAppearance)
        } else {
            color = AppPalette.secondaryText.resolved(for: effectiveAppearance)
        }
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [.font: font, .foregroundColor: color]
        )
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let height = bounds.height
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: height / 2,
            yRadius: height / 2
        )

        if isActive {
            AppPalette.rowSelected.resolved(for: effectiveAppearance).setFill()
            path.fill()
        } else if chipStyle == .add {
            NSColor.clear.setFill()
            (tintPair?.resolved(for: effectiveAppearance) ?? AppPalette.chipStroke.resolved(for: effectiveAppearance))
                .withAlphaComponent(0.55)
                .setStroke()
            path.lineWidth = 1
            path.stroke()
        } else if let tintPair = tintPair {
            let tint = tintPair.resolved(for: effectiveAppearance)
            tint.withAlphaComponent(0.14).setFill()
            path.fill()
            tint.withAlphaComponent(0.42).setStroke()
            path.lineWidth = 1
            path.stroke()
        } else {
            AppPalette.chipFill.resolved(for: effectiveAppearance).setFill()
            path.fill()
            AppPalette.chipStroke.resolved(for: effectiveAppearance).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        super.draw(dirtyRect)
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshTitle()
    }
}

final class IconActionButton: NSButton {
    private var hovered = false
    private var trackingArea: NSTrackingArea?
    private var tintOverride: NSColor?

    init(
        symbolName: String,
        fallbackTitle: String,
        accessibilityLabel: String,
        tint: AppPalette.Pair = AppPalette.secondaryText,
        target: AnyObject?,
        action: Selector?
    ) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyDown
        setButtonType(.momentaryChange)
        toolTip = accessibilityLabel
        setAccessibilityLabel(accessibilityLabel)

        if let symbol = AppIcon.symbol(symbolName, description: accessibilityLabel) {
            symbol.isTemplate = true
            image = symbol
            if #available(macOS 10.14, *) {
                contentTintColor = tint.resolved(for: effectiveAppearance)
            }
        } else {
            title = fallbackTitle
            font = NSFont.systemFont(ofSize: 11, weight: .medium)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("IconActionButton does not support NSCoder")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        updateTint()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        updateTint()
    }

    func setTintOverride(_ color: NSColor?) {
        tintOverride = color
        updateTint()
    }

    private func updateTint() {
        guard #available(macOS 10.14, *) else {
            return
        }
        if let tintOverride = tintOverride {
            contentTintColor = tintOverride
            return
        }
        contentTintColor = hovered
            ? AppPalette.preferredText.resolved(for: effectiveAppearance)
            : AppPalette.secondaryText.resolved(for: effectiveAppearance)
    }
}

final class PrimaryPasteButton: NSButton {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        setButtonType(.momentaryChange)
        font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        setAccessibilityLabel("Paste into previous app")
        setAccessibilityHelp("Pastes the selected item into the previously active application.")
    }

    required init?(coder: NSCoder) {
        fatalError("PrimaryPasteButton does not support NSCoder")
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: 9,
            yRadius: 9
        )
        let base = AppPalette.rowSelected.resolved(for: effectiveAppearance)
        let fill = isEnabled
            ? (isHighlighted ? base.blended(withFraction: 0.18, of: .black) ?? base : base)
            : base.withAlphaComponent(0.4)
        fill.setFill()
        path.fill()

        let title = attributedTitle.string.isEmpty ? "Click to paste" : attributedTitle.string
        let color = NSColor.white.withAlphaComponent(isEnabled ? 1.0 : 0.75)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: color
        ]
        let size = title.size(withAttributes: attributes)
        let rect = NSRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
        title.draw(in: rect, withAttributes: attributes)
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

final class SourceRowView: NSTableRowView {
    var onHoverChanged: ((Bool) -> Void)?
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
        onHoverChanged?(false)
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        if isSelected {
            drawRowFill(AppPalette.librarySelection)
        } else if isHovered {
            drawRowFill(AppPalette.rowHover)
        }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else {
            return
        }
        drawRowFill(AppPalette.librarySelection)
    }

    private func drawRowFill(_ pair: AppPalette.Pair) {
        let rect = bounds.insetBy(dx: 6, dy: 3)
        let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
        pair.resolved(for: effectiveAppearance).setFill()
        path.fill()
    }
}

final class FilterPillButton: NSButton {
    private var tintPair: AppPalette.Pair?
    private(set) var isActive = false
    private var hovered = false
    private var trackingArea: NSTrackingArea?
    private let titleLabel = NSTextField(labelWithString: "")
    private let iconView = NSImageView()

    init(
        title: String,
        symbolName: String?,
        tint: AppPalette.Pair?,
        target: AnyObject?,
        action: Selector?,
        imagePosition: NSButton.ImagePosition = .imageLeading
    ) {
        self.tintPair = tint
        super.init(frame: .zero)
        self.target = target
        self.action = action
        // NSButton(frame:) starts with a visible "Button" title; the pill draws
        // its own icon and label instead.
        self.title = ""
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        setButtonType(.momentaryChange)

        titleLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        titleLabel.stringValue = title
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        iconView.imageScaling = .scaleProportionallyDown
        iconView.isHidden = true
        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let symbolName = symbolName,
           let image = AppIcon.symbol(symbolName, description: title) {
            image.isTemplate = true
            image.size = NSSize(width: 13, height: 13)
            iconView.image = image
            iconView.isHidden = false
            NSLayoutConstraint.activate([
                iconView.widthAnchor.constraint(equalToConstant: 13),
                iconView.heightAnchor.constraint(equalToConstant: 13)
            ])
        }

        addSubview(iconView)
        addSubview(titleLabel)

        if iconView.isHidden {
            NSLayoutConstraint.activate([
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        } else if imagePosition == .imageTrailing {
            NSLayoutConstraint.activate([
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
                iconView.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 8),
                iconView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
                iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        } else {
            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
                titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
                iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        }

        refresh()
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) {
        fatalError("FilterPillButton does not support NSCoder")
    }

    override var intrinsicContentSize: NSSize {
        let titleWidth = titleLabel.intrinsicContentSize.width
        let iconWidth: CGFloat = iconView.isHidden ? 0 : 13
        let gap: CGFloat = iconView.isHidden ? 0 : 8
        return NSSize(width: ceil(titleWidth + iconWidth + gap) + 14, height: 24)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // The label and icon are decorative; the pill owns every click.
        super.hitTest(point) == nil ? nil : self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        needsDisplay = true
    }

    func setActive(_ active: Bool) {
        guard active != isActive else {
            return
        }
        isActive = active
        refresh()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: bounds.height / 2,
            yRadius: bounds.height / 2
        )
        let tint = tintPair?.resolved(for: effectiveAppearance)
            ?? AppPalette.accent.resolved(for: effectiveAppearance)

        if isActive {
            tint.withAlphaComponent(0.18).setFill()
            path.fill()
            tint.withAlphaComponent(0.55).setStroke()
            path.lineWidth = 1
            path.stroke()
        } else if hovered {
            AppPalette.chipFill.resolved(for: effectiveAppearance).setFill()
            path.fill()
            AppPalette.chipStroke.resolved(for: effectiveAppearance).setStroke()
            path.lineWidth = 1
            path.stroke()
        } else {
            AppPalette.chipFill.resolved(for: effectiveAppearance)
                .withAlphaComponent(0.55)
                .setFill()
            path.fill()
            AppPalette.chipStroke.resolved(for: effectiveAppearance)
                .withAlphaComponent(0.75)
                .setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        super.draw(dirtyRect)
    }

    private func refresh() {
        titleLabel.textColor = isActive
            ? AppPalette.preferredText.resolved(for: effectiveAppearance)
            : AppPalette.secondaryText.resolved(for: effectiveAppearance)
        if #available(macOS 10.14, *) {
            iconView.contentTintColor = tintPair?.resolved(for: effectiveAppearance)
                ?? (isActive
                    ? AppPalette.accent.resolved(for: effectiveAppearance)
                    : AppPalette.secondaryText.resolved(for: effectiveAppearance))
        }
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
        needsDisplay = true
    }
}

final class FooterActionButton: NSButton {
    private let titleLabel = NSTextField(labelWithString: "")
    private let iconView = NSImageView()
    private var hovered = false
    private var trackingArea: NSTrackingArea?
    private let normalTint: AppPalette.Pair
    private let hoverTint: AppPalette.Pair

    init(
        title: String,
        symbolName: String,
        normalTint: AppPalette.Pair = AppPalette.secondaryText,
        hoverTint: AppPalette.Pair = AppPalette.destructive,
        target: AnyObject?,
        action: Selector?
    ) {
        self.normalTint = normalTint
        self.hoverTint = hoverTint
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.title = ""
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        setButtonType(.momentaryChange)
        toolTip = title
        setAccessibilityLabel(title)

        titleLabel.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        titleLabel.stringValue = title
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let image = AppIcon.symbol(symbolName, description: title) {
            image.isTemplate = true
            image.size = NSSize(width: 12, height: 12)
            iconView.image = image
        }

        addSubview(iconView)
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 12),
            iconView.heightAnchor.constraint(equalToConstant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 5),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("FooterActionButton does not support NSCoder")
    }

    override var intrinsicContentSize: NSSize {
        let titleWidth = titleLabel.intrinsicContentSize.width
        return NSSize(width: ceil(12 + 5 + titleWidth), height: 24)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        refresh()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        refresh()
    }

    private func refresh() {
        let color = (hovered ? hoverTint : normalTint).resolved(for: effectiveAppearance)
        titleLabel.textColor = color
        if #available(macOS 10.14, *) {
            iconView.contentTintColor = color
        }
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }
}

final class IslandCardItem: NSCollectionViewItem {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("IslandCardItem")

    private let cardView = IslandCardBackgroundView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let previewLabel = NSTextField(labelWithString: "")
    private let metaLabel = NSTextField(labelWithString: "")
    private let typeTile = IconTileView()
    private let pinView = NSImageView()

    override func loadView() {
        view = NSView()

        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        titleLabel.maximumNumberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.cell?.truncatesLastVisibleLine = true

        previewLabel.font = NSFont.systemFont(ofSize: 11)
        previewLabel.maximumNumberOfLines = 1
        previewLabel.lineBreakMode = .byTruncatingTail
        previewLabel.cell?.truncatesLastVisibleLine = true

        metaLabel.font = NSFont.systemFont(ofSize: 9, weight: .medium)
        metaLabel.maximumNumberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        pinView.imageScaling = .scaleProportionallyDown
        pinView.isHidden = true
        if let pin = AppIcon.symbol("pin.fill", description: "Pinned") {
            pin.isTemplate = true
            pinView.image = pin
            if #available(macOS 10.14, *) {
                pinView.contentTintColor = AppPalette.accent.resolved(for: view.effectiveAppearance)
            }
        }

        for subview in [cardView, typeTile, titleLabel, previewLabel, metaLabel, pinView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
        }
        view.addSubview(cardView)
        cardView.addSubview(typeTile)
        cardView.addSubview(titleLabel)
        cardView.addSubview(previewLabel)
        cardView.addSubview(metaLabel)
        cardView.addSubview(pinView)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: view.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            typeTile.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 12),
            typeTile.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            typeTile.widthAnchor.constraint(equalToConstant: 30),
            typeTile.heightAnchor.constraint(equalToConstant: 30),

            pinView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),
            pinView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 10),
            pinView.widthAnchor.constraint(equalToConstant: 11),
            pinView.heightAnchor.constraint(equalToConstant: 11),

            titleLabel.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: typeTile.trailingAnchor, constant: 11),
            titleLabel.trailingAnchor.constraint(equalTo: pinView.leadingAnchor, constant: -8),

            previewLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            previewLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            previewLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),

            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),
            metaLabel.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -9)
        ])
    }

    override var isSelected: Bool {
        didSet {
            cardView.isSelected = isSelected
            applyColors()
        }
    }

    func configure(with viewModel: PopupItemViewModel) {
        titleLabel.stringValue = PopupFormatting.cardTitle(for: viewModel.item)
        previewLabel.stringValue = PopupFormatting.cardPreview(for: viewModel.item)
        metaLabel.stringValue = PopupFormatting.cardMetadata(for: viewModel.item)
        typeTile.configure(contentType: viewModel.item.primaryType, badge: viewModel.typeBadge)
        pinView.isHidden = !viewModel.item.isPinned || pinView.image == nil
        view.setAccessibilityLabel("\(viewModel.typeBadge), \(viewModel.title), \(viewModel.subtitle)")
        view.setAccessibilityHelp("Press Return to paste into the previous app.")
        applyColors()
    }

    private func applyColors() {
        let appearance: NSAppearance
        if #available(macOS 10.14, *) {
            appearance = view.effectiveAppearance
        } else {
            appearance = NSAppearance.current
        }
        titleLabel.textColor = AppPalette.preferredText.resolved(for: appearance)
        previewLabel.textColor = AppPalette.secondaryText.resolved(for: appearance)
        metaLabel.textColor = AppPalette.secondaryText.resolved(for: appearance)
    }
}

private final class IslandCardBackgroundView: NSView {
    var isSelected = false {
        didSet { needsDisplay = true }
    }
    private var hovered = false
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75),
            xRadius: AppMetrics.islandCardCornerRadius,
            yRadius: AppMetrics.islandCardCornerRadius
        )
        let base = AppPalette.islandCard.resolved(for: effectiveAppearance)
        let fill = isSelected
            ? AppPalette.rowSelected.resolved(for: effectiveAppearance).withAlphaComponent(0.16)
            : (hovered
                ? base.blended(withFraction: 0.10, of: AppPalette.preferredText.resolved(for: effectiveAppearance)) ?? base
                : base)
        fill.setFill()
        path.fill()

        if isSelected {
            AppPalette.rowSelected.resolved(for: effectiveAppearance).withAlphaComponent(0.55).setStroke()
            path.lineWidth = 1
            path.stroke()

            let accent = NSBezierPath(
                roundedRect: NSRect(x: 1.5, y: 12, width: 3, height: bounds.height - 24),
                xRadius: 1.5,
                yRadius: 1.5
            )
            AppPalette.rowSelected.resolved(for: effectiveAppearance).setFill()
            accent.fill()
        } else {
            AppPalette.islandStroke.resolved(for: effectiveAppearance).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

final class NotesEditorView: NSView, NSTextViewDelegate {
    var onChange: ((String?) -> Void)?

    private let scrollView = NSScrollView()
    private let textView = NSTextView()
    private let placeholderLabel = NSTextField(labelWithString: "Add a note…")
    private var isUpdating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = true

        textView.isRichText = false
        textView.isEditable = true
        textView.drawsBackground = false
        textView.font = NSFont.systemFont(ofSize: 12)
        textView.textColor = AppPalette.preferredText.resolved(for: effectiveAppearance)
        textView.textContainerInset = NSSize(width: 9, height: 8)
        textView.delegate = self
        textView.setAccessibilityLabel("Item note")

        textView.frame = scrollView.contentView.bounds
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(
            width: scrollView.contentView.bounds.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        placeholderLabel.font = NSFont.systemFont(ofSize: 12)
        placeholderLabel.textColor = AppPalette.secondaryText.resolved(for: effectiveAppearance)
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(scrollView)
        addSubview(placeholderLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            placeholderLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            placeholderLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("NotesEditorView does not support NSCoder")
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
        AppPalette.insetSurface.resolved(for: effectiveAppearance).setFill()
        path.fill()
        AppPalette.separator.resolved(for: effectiveAppearance).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    func setText(_ text: String?) {
        isUpdating = true
        textView.string = text ?? ""
        isUpdating = false
        updatePlaceholder()
    }

    var text: String {
        textView.string
    }

    var isEditable: Bool {
        get { textView.isEditable }
        set { textView.isEditable = newValue }
    }

    func textDidChange(_ notification: Notification) {
        updatePlaceholder()
        guard !isUpdating else {
            return
        }
        let trimmed = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        onChange?(trimmed.isEmpty ? nil : textView.string)
    }

    private func updatePlaceholder() {
        placeholderLabel.isHidden = !textView.string.isEmpty
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        textView.textColor = AppPalette.preferredText.resolved(for: effectiveAppearance)
        placeholderLabel.textColor = AppPalette.secondaryText.resolved(for: effectiveAppearance)
        needsDisplay = true
    }
}

final class ItemShortcutControlView: NSView {
    var onChange: ((HotKey?) -> Void)?

    private let label = NSTextField(labelWithString: "Shortcut")
    private let recorder: ShortcutRecorderButton
    private let clearButton: IconActionButton
    private var currentShortcut: HotKey?
    private let placeholder = HotKey(keyCode: 0, modifiers: HotKey.command)

    override init(frame frameRect: NSRect) {
        recorder = ShortcutRecorderButton(hotKey: placeholder)
        clearButton = IconActionButton(
            symbolName: "xmark.circle.fill",
            fallbackTitle: "Clear",
            accessibilityLabel: "Clear item shortcut",
            target: nil,
            action: nil
        )
        super.init(frame: frameRect)

        label.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        label.textColor = AppPalette.secondaryText.resolved(for: effectiveAppearance)

        recorder.onChange = { [weak self] hotKey in
            guard let self = self else {
                return
            }
            self.currentShortcut = hotKey
            self.refresh()
            self.onChange?(hotKey)
        }
        recorder.setAccessibilityLabel("Add item shortcut")
        clearButton.target = self
        clearButton.action = #selector(clearTapped)
        clearButton.isHidden = true

        for view in [label, recorder, clearButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            recorder.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 10),
            recorder.centerYAnchor.constraint(equalTo: centerYAnchor),
            recorder.heightAnchor.constraint(equalToConstant: 22),
            clearButton.leadingAnchor.constraint(equalTo: recorder.trailingAnchor, constant: 4),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: 20),
            clearButton.heightAnchor.constraint(equalToConstant: 20),
            clearButton.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])

        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("ItemShortcutControlView does not support NSCoder")
    }

    func setShortcut(_ shortcut: HotKey?) {
        currentShortcut = shortcut
        if let shortcut = shortcut {
            recorder.updateHotKey(shortcut)
            recorder.setAccessibilityLabel("Item shortcut: \(shortcut.displayString)")
        } else {
            recorder.updateHotKey(placeholder)
            recorder.title = "Add shortcut"
            recorder.setAccessibilityLabel("Add item shortcut")
        }
        refresh()
    }

    @objc private func clearTapped() {
        currentShortcut = nil
        recorder.updateHotKey(placeholder)
        recorder.title = "Add shortcut"
        refresh()
        onChange?(nil)
    }

    private func refresh() {
        clearButton.isHidden = currentShortcut == nil
        recorder.title = currentShortcut?.displayString ?? "Add shortcut"
    }
}

enum NativeViewFactory {
    static func sectionHeader(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = AppTypography.headline
        label.textColor = AppColors.label
        return label
    }

    static func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    static func detailTextView() -> (NSScrollView, NSTextView) {
        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = AppTypography.body
        textView.textColor = AppColors.label
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true

        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        return (scrollView, textView)
    }
}
