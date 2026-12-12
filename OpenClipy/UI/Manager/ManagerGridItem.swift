import AppKit

final class ManagerGridItem: NSCollectionViewItem {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("ManagerGridItem")

    private let cardView = GridCardView()
    private let badgeLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let thumbnailView = NSImageView()

    private var itemID: UUID?

    override func loadView() {
        view = NSView()

        badgeLabel.font = NSFont.userFixedPitchFont(ofSize: 9)
        badgeLabel.textColor = .secondaryLabelColor

        titleLabel.font = NSFont.systemFont(ofSize: 12)
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = NSFont.systemFont(ofSize: 9)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailView.isHidden = true

        for subview in [cardView, badgeLabel, titleLabel, subtitleLabel, thumbnailView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
        }
        view.addSubview(cardView)
        cardView.addSubview(badgeLabel)
        cardView.addSubview(titleLabel)
        cardView.addSubview(subtitleLabel)
        cardView.addSubview(thumbnailView)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: view.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            badgeLabel.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 8),
            badgeLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),

            thumbnailView.topAnchor.constraint(equalTo: badgeLabel.bottomAnchor, constant: 4),
            thumbnailView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
            thumbnailView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -8),
            thumbnailView.heightAnchor.constraint(equalToConstant: 46),

            titleLabel.topAnchor.constraint(equalTo: thumbnailView.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -6)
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
        badgeLabel.stringValue = viewModel.typeBadge
        titleLabel.stringValue = viewModel.title
        subtitleLabel.stringValue = viewModel.subtitle
        thumbnailView.image = nil
        thumbnailView.isHidden = true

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

    override func draw(_ dirtyRect: NSRect) {
        let lineWidth: CGFloat = isSelected ? 2 : 1
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
            xRadius: 8,
            yRadius: 8
        )

        NSColor.controlBackgroundColor.setFill()
        path.fill()

        (isSelected ? NSColor.systemBlue : NSColor.gridColor).setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
