import AppKit

final class ManagerGridItem: NSCollectionViewItem {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("ManagerGridItem")

    private let cardView = GridCardView()
    private let badgeView = ContentTypeBadgeView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let thumbnailView = NSImageView()

    private var itemID: UUID?

    override func loadView() {
        view = NSView()

        titleLabel.font = AppTypography.itemSubtitle
        titleLabel.textColor = AppColors.label
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = AppTypography.footnote
        subtitleLabel.textColor = AppColors.secondaryLabel
        subtitleLabel.lineBreakMode = .byTruncatingTail

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailView.isHidden = true

        for subview in [cardView, badgeView, titleLabel, subtitleLabel, thumbnailView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
        }
        view.addSubview(cardView)
        cardView.addSubview(badgeView)
        cardView.addSubview(titleLabel)
        cardView.addSubview(subtitleLabel)
        cardView.addSubview(thumbnailView)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: view.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            badgeView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: AppSpacing.small),
            badgeView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: AppSpacing.small),
            badgeView.widthAnchor.constraint(equalToConstant: 24),
            badgeView.heightAnchor.constraint(equalToConstant: 20),

            thumbnailView.topAnchor.constraint(equalTo: badgeView.bottomAnchor, constant: AppSpacing.tight),
            thumbnailView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: AppSpacing.small),
            thumbnailView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -AppSpacing.small),
            thumbnailView.heightAnchor.constraint(equalToConstant: 48),

            titleLabel.topAnchor.constraint(equalTo: thumbnailView.bottomAnchor, constant: AppSpacing.tight),
            titleLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: AppSpacing.small),
            titleLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -AppSpacing.small),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            subtitleLabel.bottomAnchor.constraint(
                lessThanOrEqualTo: cardView.bottomAnchor,
                constant: -AppSpacing.small
            )
        ])
    }

    override var isSelected: Bool {
        didSet {
            cardView.isSelected = isSelected
        }
    }

    func configure(
        with viewModel: PopupItemViewModel,
        cache: ManagerThumbnailCache
    ) {
        itemID = viewModel.id
        badgeView.configure(
            contentType: viewModel.item.primaryType,
            fallbackText: viewModel.typeBadge,
            accessibleText: viewModel.typeBadge
        )
        titleLabel.stringValue = viewModel.title
        subtitleLabel.stringValue = viewModel.subtitle
        thumbnailView.image = nil
        thumbnailView.isHidden = true
        view.setAccessibilityLabel("\(viewModel.typeBadge), \(viewModel.title), \(viewModel.subtitle)")

        cache.image(for: viewModel.item) { [weak self] id, image in
            guard let self = self, self.itemID == id, let image = image else {
                return
            }
            self.thumbnailView.image = image
            self.thumbnailView.isHidden = false
        }
    }
}

private final class GridCardView: NSView {
    var isSelected = false {
        didSet {
            needsDisplay = true
        }
    }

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

    override func draw(_ dirtyRect: NSRect) {
        let lineWidth: CGFloat = isSelected ? 2 : 1
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
            xRadius: AppMetrics.cardCornerRadius,
            yRadius: AppMetrics.cardCornerRadius
        )

        (isHovered ? AppPalette.rowHover : AppPalette.elevatedSurface)
            .resolved(for: effectiveAppearance)
            .setFill()
        path.fill()

        (isSelected ? AppPalette.rowSelected : AppPalette.separator)
            .resolved(for: effectiveAppearance)
            .setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
