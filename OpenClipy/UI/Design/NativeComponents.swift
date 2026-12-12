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
