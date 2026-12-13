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

    private func configureTitle(_ title: String) {
        self.title = title
        refreshTitle()
    }

    private func refreshTitle() {
        let color: NSColor
        if isActive {
            color = .white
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
            AppPalette.chipStroke.resolved(for: effectiveAppearance).setStroke()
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
            drawRowFill(AppPalette.rowSelected)
        } else if isHovered {
            drawRowFill(AppPalette.rowHover)
        }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else {
            return
        }
        drawRowFill(AppPalette.rowSelected)
    }

    private func drawRowFill(_ pair: AppPalette.Pair) {
        let rect = bounds.insetBy(dx: 6, dy: 3)
        let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
        pair.resolved(for: effectiveAppearance).setFill()
        path.fill()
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
