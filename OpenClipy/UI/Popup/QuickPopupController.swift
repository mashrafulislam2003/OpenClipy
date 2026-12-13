import AppKit

final class QuickPopupController: NSObject, PopupPresenting, NSTableViewDataSource, NSTableViewDelegate, NSCollectionViewDataSource, NSCollectionViewDelegate {
    private let history: PopupHistoryProviding
    private let searchService: ClipboardSearching?
    private let writer: ClipboardItemWriting
    private let pasteService: ClipboardPasting?
    private let actions: PopupItemActioning?
    private let attachments: SynchronousAttachmentStoring
    private let logger: Logging
    private let events: EventSubscribing?
    private let now: () -> Date
    private let loadQueue: DispatchQueue
    private let previewQueue: DispatchQueue
    private let itemLimit: Int
    private let settings: SettingsReading?
    private let tagProvider: PopupTagProviding?
    private let importer: PopupItemImporting?

    private var panel: QuickPopupPanel?
    private var tableView: NSTableView?
    private var collectionView: NSCollectionView?
    private var filterCategory: ManagerCategory = .all
    private var selectedTagID: UUID?
    private var filterStack: NSStackView?
    private var tagStrip: NSStackView?
    private var tags: [ClipboardTag] = []
    var onOpenLibrary: (() -> Void)?
    private var scrollView: NSScrollView?
    private var searchField: NSSearchField?
    private var statusLabel: NSTextField?
    private var spinner: NSProgressIndicator?
    private var countLabel: NSTextField?
    private var previewTextLabel: NSTextField?
    private var previewMetaLabel: NSTextField?
    private var previewImageView: NSImageView?
    private var previewLeadingConstraint: NSLayoutConstraint?

    private var items: [PopupItemViewModel] = []
    private var selectedIndex = -1
    private var isLoading = false
    private var loadError: AppError?
    private var generation = 0
    private var previewGeneration = 0
    private var searchWorkItem: DispatchWorkItem?
    private var reloadWorkItem: DispatchWorkItem?
    private var pasteTargetBundleIdentifier: String?
    private var previewImageCache: [UUID: NSImage] = [:]
    private var previewCacheOrder: [UUID] = []
    private var eventSubscription: EventSubscription?
    private var globalMonitor: Any?
    private var workspaceObserver: NSObjectProtocol?

    init(
        history: PopupHistoryProviding,
        search: ClipboardSearching? = nil,
        paste: ClipboardPasting? = nil,
        actions: PopupItemActioning? = nil,
        writer: ClipboardItemWriting,
        attachments: SynchronousAttachmentStoring,
        logger: Logging,
        events: EventSubscribing? = nil,
        now: @escaping () -> Date = Date.init,
        loadQueue: DispatchQueue = DispatchQueue(label: "org.openclipy.popup.load", qos: .userInitiated),
        previewQueue: DispatchQueue = DispatchQueue(label: "org.openclipy.popup.preview", qos: .utility),
        itemLimit: Int = 100,
        settings: SettingsReading? = nil,
        tags: PopupTagProviding? = nil,
        importer: PopupItemImporting? = nil
    ) {
        self.history = history
        self.searchService = search
        self.pasteService = paste
        self.actions = actions
        self.writer = writer
        self.attachments = attachments
        self.logger = logger
        self.events = events
        self.now = now
        self.loadQueue = loadQueue
        self.previewQueue = previewQueue
        self.itemLimit = itemLimit
        self.settings = settings
        self.tagProvider = tags
        self.importer = importer
        super.init()
        observePasteTargetChanges()
    }

    deinit {
        removeGlobalMonitor()
        if let workspaceObserver = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
    }

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    var windowForTesting: NSWindow? {
        panel
    }

    func show() {
        let panel = makePanelIfNeeded()
        capturePasteTarget()
        position(panel)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        reloadTags()
        if let collectionView = collectionView {
            panel.makeFirstResponder(collectionView)
        }
        installGlobalMonitor()
        subscribeToHistoryChanges()
        reload()
    }

    func hide() {
        reloadWorkItem?.cancel()
        reloadWorkItem = nil
        previewGeneration += 1
        panel?.orderOut(nil)
        removeGlobalMonitor()
        eventSubscription?.cancel()
        eventSubscription = nil
    }

    func close() {
        hide()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let item = collectionView.makeItem(
            withIdentifier: IslandCardItem.reuseIdentifier,
            for: indexPath
        )
        if let card = item as? IslandCardItem, indexPath.item < items.count {
            card.configure(with: items[indexPath.item])
        }
        return item
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        didSelectItemsAt indexPaths: Set<IndexPath>
    ) {
        if let index = indexPaths.first?.item {
            selectedIndex = index
        }
        updatePreviewForSelection()
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        pasteboardWriterForItemAt indexPath: IndexPath
    ) -> NSPasteboardWriting? {
        guard indexPath.item < items.count else {
            return nil
        }
        return ClipboardDragPayload.pasteboardItem(
            for: items[indexPath.item].item,
            attachments: attachments
        )
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        validateDrop draggingInfo: NSDraggingInfo,
        proposedIndexPath proposedDropIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
        dropOperation proposedDropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        importer != nil ? .copy : []
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        acceptDrop draggingInfo: NSDraggingInfo,
        indexPath: IndexPath,
        dropOperation: NSCollectionView.DropOperation
    ) -> Bool {
        importDroppedItems(from: draggingInfo)
    }

    private func importDroppedItems(from info: NSDraggingInfo) -> Bool {
        guard let importer = importer else {
            return false
        }
        let pasteboard = info.draggingPasteboard
        if pasteboard.types?.contains(ClipboardDragPayload.historyItemType) == true {
            return false
        }
        let snapshots = ClipboardDragPayload.snapshots(from: pasteboard)
        guard !snapshots.isEmpty else {
            return false
        }

        var imported = 0
        for snapshot in snapshots {
            if (try? importer.record(snapshot: snapshot)) != nil {
                imported += 1
            }
        }
        guard imported > 0 else {
            return false
        }
        reloadSynchronously()
        showStatus("Imported \(imported) item\(imported == 1 ? "" : "s")")
        return true
    }

    func tableView(
        _ tableView: NSTableView,
        viewFor tableColumn: NSTableColumn?,
        row: Int
    ) -> NSView? {
        guard row < items.count else {
            return nil
        }

        let identifier = NSUserInterfaceItemIdentifier("PopupItemCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? PopupItemCellView
            ?? PopupItemCellView(identifier: identifier)
        cell.configure(with: items[row])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if let tableView = tableView, tableView.selectedRow >= 0 {
            selectedIndex = tableView.selectedRow
        }
        updatePreviewForSelection()
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        HoverRowView()
    }

    var currentQueryText: String {
        searchField?.stringValue ?? ""
    }

    func reload() {
        guard isVisible else {
            return
        }

        reloadTags()
        generation += 1
        let currentGeneration = generation
        let query = makeQuery()
        setLoading(true)

        loadQueue.async { [weak self] in
            guard let self = self else {
                return
            }

            let result = self.loadItems(for: query)

            DispatchQueue.main.async {
                guard currentGeneration == self.generation else {
                    return
                }
                self.apply(result, query: query)
            }
        }
    }

    func reloadSynchronously() {
        reloadTags()
        generation += 1
        let query = makeQuery()
        apply(loadItems(for: query), query: query)
    }

    func setSearchText(_ text: String) {
        searchField?.stringValue = text
        searchWorkItem?.cancel()
        searchWorkItem = nil
        reloadSynchronously()
    }

    private var currentItemLimit: Int {
        settings?.current().popupItemLimit ?? itemLimit
    }

    private var closesAfterSelection: Bool {
        settings?.current().popupClosesAfterSelection ?? true
    }

    private func applyAppearanceSettings() {
        collectionView?.reloadData()
    }

    private func makeQuery() -> SearchQuery {
        var filters = SearchFilters()
        if let selectedTagID = selectedTagID,
           let tag = tags.first(where: { $0.id == selectedTagID }) {
            filters.tagNames = [tag.normalizedName]
        }
        return SearchQuery(text: searchField?.stringValue ?? "", filters: filters)
    }

    private func loadItems(for query: SearchQuery) -> Result<[ClipboardItem], AppError> {
        do {
            let limit = currentItemLimit
            let rawItems: [ClipboardItem]
            if !query.trimmedText.isEmpty, let searchService = searchService {
                rawItems = try searchService.search(query, limit: limit)
            } else {
                let recent = try history.recentItems(limit: limit)
                rawItems = query.trimmedText.isEmpty
                    ? recent
                    : SearchMatcher.search(recent, query: query, limit: limit)
            }

            let filtered = rawItems.filter { item in
                guard filterCategory.matches(item) else {
                    return false
                }
                if let selectedTagID = selectedTagID {
                    return item.tagIDs.contains(selectedTagID)
                }
                return true
            }
            return .success(filtered)
        } catch let error as AppError {
            return .failure(error)
        } catch {
            return .failure(.storageFailure(operation: "load_history"))
        }
    }

    var displayedItemCount: Int {
        items.count
    }

    var displayedItemIDs: [UUID] {
        items.map { $0.id }
    }

    var statusMessage: String? {
        guard let statusLabel = statusLabel, !statusLabel.isHidden else {
            return nil
        }
        return statusLabel.stringValue
    }

    func selectItem(at index: Int) {
        guard index >= 0, index < items.count else {
            return
        }

        selectedIndex = index
        let indexPath = IndexPath(item: index, section: 0)
        collectionView?.selectItems(
            at: [indexPath],
            scrollPosition: .nearestHorizontalEdge
        )
        collectionView?.scrollToItems(
            at: [indexPath],
            scrollPosition: .nearestHorizontalEdge
        )
        updatePreviewForSelection()
    }

    func restoreSelection() {
        guard selectedIndex >= 0, selectedIndex < items.count else {
            return
        }

        restore(items[selectedIndex])
    }

    func pasteSelection() {
        guard selectedIndex >= 0, selectedIndex < items.count else {
            return
        }

        guard let pasteService = pasteService else {
            showError(.featureUnavailable(feature: "paste"))
            return
        }

        let record = items[selectedIndex]

        do {
            try pasteService.paste(
                record.item,
                targetBundleIdentifier: pasteTargetBundleIdentifier
            )
            logger.log(
                LogEvent(
                    category: "popup",
                    name: "item_pasted",
                    values: ["representations": .count(record.item.representations.count)]
                )
            )
            hide()
        } catch let error as AppError {
            showError(error)
        } catch {
            showError(.clipboardFailure(operation: "paste_item"))
        }
    }

    private var selectedRecord: PopupItemViewModel? {
        guard selectedIndex >= 0, selectedIndex < items.count else {
            return nil
        }
        return items[selectedIndex]
    }

    private func reloadKeepingSelection() {
        let selectedID = selectedRecord?.id
        reloadSynchronously()
        if let selectedID = selectedID,
           let index = items.firstIndex(where: { $0.id == selectedID }) {
            selectItem(at: index)
        }
    }

    func togglePinSelection() {
        guard let actions = actions, let record = selectedRecord else {
            return
        }

        do {
            try actions.setPinned(!record.item.isPinned, for: record.item.id)
            reloadKeepingSelection()
            showStatus(record.item.isPinned ? "Unpinned" : "Pinned")
            AccessibilitySupport.announceChange(of: statusLabel)
        } catch let error as AppError {
            showError(error)
        } catch {
            showError(.storageFailure(operation: "update_pin"))
        }
    }

    func deleteSelection() {
        guard let actions = actions, let record = selectedRecord else {
            return
        }

        let alert = NSAlert()
        alert.messageText = "Delete this item?"
        alert.informativeText = "This clipboard item will be removed from history. This cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        if #available(macOS 11.0, *) {
            alert.buttons.first?.hasDestructiveAction = true
        }

        let performDelete = { [weak self] in
            guard let self = self else {
                return
            }
            do {
                try actions.remove(itemID: record.item.id)
                self.reloadSynchronously()
                self.showStatus("Deleted")
                AccessibilitySupport.announceChange(of: self.statusLabel)
            } catch let error as AppError {
                self.showError(error)
            } catch {
                self.showError(.storageFailure(operation: "delete_item"))
            }
        }

        if let panel = panel {
            alert.beginSheetModal(for: panel) { response in
                if response == .alertFirstButtonReturn {
                    performDelete()
                }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            performDelete()
        }
    }

    private func focusSearch() {
        guard let searchField = searchField else {
            return
        }
        panel?.makeFirstResponder(searchField)
    }

    private func capturePasteTarget() {
        guard let application = NSWorkspace.shared.frontmostApplication,
              let bundleIdentifier = application.bundleIdentifier,
              bundleIdentifier != Bundle.main.bundleIdentifier else {
            return
        }
        pasteTargetBundleIdentifier = bundleIdentifier
    }

    private func observePasteTargetChanges() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self,
                  let application = notification.userInfo?[
                      NSWorkspace.applicationUserInfoKey
                  ] as? NSRunningApplication,
                  let bundleIdentifier = application.bundleIdentifier,
                  bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }
            self.pasteTargetBundleIdentifier = bundleIdentifier
        }
    }

    private func restore(_ record: PopupItemViewModel) {
        do {
            try writer.write(record.item)
            logger.log(
                LogEvent(
                    category: "popup",
                    name: "item_restored",
                    values: ["representations": .count(record.item.representations.count)]
                )
            )
            if closesAfterSelection {
                hide()
            } else {
                showStatus("Copied to clipboard")
            }
        } catch let error as AppError {
            showError(error)
        } catch {
            showError(.clipboardFailure(operation: "restore_item"))
        }
    }

    @objc private func tableDoubleClicked() {
        restoreSelection()
    }

    private func apply(_ result: Result<[ClipboardItem], AppError>, query: SearchQuery) {
        switch result {
        case .success(let items):
            self.items = PopupFormatting.viewModels(for: items, now: now())
            loadError = nil
        case .failure(let error):
            self.items = []
            loadError = error
        }

        setLoading(false)
        collectionView?.reloadData()

        if items.isEmpty {
            selectedIndex = -1
            collectionView?.deselectAll(nil)
            showStatus(emptyMessage(for: query))
        } else {
            selectedIndex = 0
            let indexPath = IndexPath(item: 0, section: 0)
            collectionView?.selectItems(
                at: [indexPath],
                scrollPosition: .nearestHorizontalEdge
            )
            hideStatus()
        }

        updateCountLabel()
        updatePreviewForSelection()
    }

    private func emptyMessage(for query: SearchQuery) -> String {
        if loadError != nil {
            return "Couldn't load clipboard history.\nTry again in a moment."
        }
        if !query.trimmedText.isEmpty {
            return "No items match \"\(query.trimmedText)\".\nTry a different search."
        }
        return "No clipboard history yet.\nCopy something and it will appear here."
    }

    private func setLoading(_ loading: Bool) {
        isLoading = loading
        if loading {
            spinner?.startAnimation(nil)
            showStatus("Loading…")
        } else {
            spinner?.stopAnimation(nil)
        }
    }

    private func showStatus(_ message: String) {
        statusLabel?.stringValue = message
        statusLabel?.isHidden = false
        spinner?.isHidden = !isLoading
    }

    private func hideStatus() {
        statusLabel?.isHidden = true
        spinner?.isHidden = true
    }

    private func showError(_ error: AppError) {
        loadError = error
        let description = error.errorDescription ?? "Something went wrong."
        showStatus(description)
        logger.log(
            LogEvent(
                category: "popup",
                name: "restore_failed",
                level: .error,
                values: ["operation": .identifier("restore_item")]
            )
        )
    }

    private func updateCountLabel() {
        guard !isLoading else {
            countLabel?.stringValue = ""
            return
        }
        countLabel?.stringValue = items.count == 1 ? "1 item" : "\(items.count) items"
    }

    private func updatePreviewForSelection() {
        let collectionRow = collectionView?.selectionIndexPaths.first?.item
        let row = collectionRow ?? selectedIndex
        guard row >= 0, row < items.count else {
            clearPreview()
            return
        }

        let record = items[row]
        let item = record.item

        previewTextLabel?.stringValue = item.previewText
            ?? PopupFormatting.placeholderTitle(for: item.primaryType)
        previewMetaLabel?.stringValue = record.subtitle

        if let colorInfo = colorInfo(for: item) {
            previewGeneration += 1
            previewImageView?.image = ColorSwatchRenderer.image(
                for: colorInfo,
                size: NSSize(width: 56, height: 56)
            )
            previewImageView?.isHidden = false
            previewLeadingConstraint?.constant = 66
            return
        }

        guard let path = imageAttachmentPath(for: item) else {
            previewGeneration += 1
            previewImageView?.isHidden = true
            previewLeadingConstraint?.constant = 0
            return
        }

        if let cached = previewImageCache[item.id] {
            previewGeneration += 1
            previewImageView?.image = cached
            previewImageView?.isHidden = false
            previewLeadingConstraint?.constant = 66
            return
        }

        previewGeneration += 1
        let currentGeneration = previewGeneration
        previewImageView?.isHidden = true
        previewLeadingConstraint?.constant = 0

        previewQueue.async { [weak self] in
            guard let self = self else {
                return
            }

            let image: NSImage?
            if let data = try? self.attachments.load(relativePath: path),
               let thumbnail = ThumbnailGenerator.makeThumbnail(from: data, maxPixelSize: 96) {
                image = NSImage(data: thumbnail.pngData)
            } else {
                image = nil
            }

            DispatchQueue.main.async {
                guard currentGeneration == self.previewGeneration else {
                    return
                }

                if let image = image {
                    self.cachePreviewImage(image, for: item.id)
                    self.previewImageView?.image = image
                    self.previewImageView?.isHidden = false
                    self.previewLeadingConstraint?.constant = 66
                } else {
                    self.previewImageView?.isHidden = true
                    self.previewLeadingConstraint?.constant = 0
                }
            }
        }
    }

    private func cachePreviewImage(_ image: NSImage, for id: UUID) {
        if previewImageCache[id] == nil {
            previewCacheOrder.append(id)
        }
        previewImageCache[id] = image

        while previewCacheOrder.count > 20 {
            let evicted = previewCacheOrder.removeFirst()
            previewImageCache[evicted] = nil
        }
    }

    private func clearPreview() {
        previewGeneration += 1
        previewTextLabel?.stringValue = ""
        previewMetaLabel?.stringValue = ""
        previewImageView?.isHidden = true
        previewImageView?.image = nil
        previewLeadingConstraint?.constant = 0
    }

    private func colorInfo(for item: ClipboardItem) -> ColorInfo? {
        guard let representation = item.representations.first(where: {
            $0.pasteboardType == ClipboardTypeDetector.colorType
        }) else {
            return nil
        }

        let data: Data?
        switch representation.storageKind {
        case .attachment:
            data = representation.attachmentRelativePath.flatMap {
                try? attachments.load(relativePath: $0)
            }
        case .inline, .reference:
            data = representation.textValue.flatMap { $0.data(using: .utf8) }
        }

        return data.flatMap { ColorInspector.color(from: $0) }
    }

    private func imageAttachmentPath(for item: ClipboardItem) -> String? {
        item.representations.first { representation in
            guard representation.attachmentRelativePath != nil else {
                return false
            }
            return representation.pasteboardType == ClipboardTypeDetector.pngType
                || representation.pasteboardType == ClipboardTypeDetector.tiffType
        }?.attachmentRelativePath
    }

    private func scheduleSearch() {
        searchWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.reload()
        }
        searchWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
    }

    private func scheduleReload() {
        reloadWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.reload()
        }
        reloadWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    private func subscribeToHistoryChanges() {
        guard eventSubscription == nil, let events = events else {
            return
        }

        eventSubscription = events.subscribe { [weak self] event in
            guard event == .historyChanged, let self = self, self.isVisible else {
                return
            }
            self.scheduleReload()
        }
    }

    private func installGlobalMonitor() {
        guard globalMonitor == nil else {
            return
        }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.hide()
            }
        }
    }

    private func removeGlobalMonitor() {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
    }

    private func position(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first {
            NSMouseInRect(mouseLocation, $0.frame, false)
        } ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1_440, height: 900)
        panel.setFrame(PopupLayout.frame(inVisibleFrame: visibleFrame), display: false)
    }

    private func makePanelIfNeeded() -> QuickPopupPanel {
        if let panel = panel {
            return panel
        }

        let panel = QuickPopupPanel(
            contentRect: NSRect(origin: .zero, size: PopupLayout.defaultSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = AppMotion.popupAnimationBehavior
        panel.setAccessibilityLabel("OpenClipy clipboard popup")
        panel.onPaste = { [weak self] in self?.pasteSelection() }
        panel.onCancel = { [weak self] in self?.hide() }
        panel.onCopyShortcut = { [weak self] in self?.restoreSelection() }
        panel.onSearchShortcut = { [weak self] in self?.focusSearch() }
        panel.onPinShortcut = { [weak self] in self?.togglePinSelection() }
        panel.onMoveSelection = { [weak self] delta in self?.moveSelection(by: delta) }
        panel.onOpenLibrary = { [weak self] in self?.onOpenLibrary?() }
        panel.contentView = makeContentView()
        panel.configureRoundedChrome()

        self.panel = panel
        return panel
    }

    private func makeContentView() -> NSView {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = QuickPopupPanel.cornerRadius
        container.layer?.masksToBounds = true

        let effectView = NSVisualEffectView()
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = QuickPopupPanel.cornerRadius
        effectView.layer?.masksToBounds = true
        effectView.maskImage = Self.roundedMaskImage(radius: QuickPopupPanel.cornerRadius)
        effectView.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(effectView)
        NSLayoutConstraint.activate([
            effectView.topAnchor.constraint(equalTo: container.topAnchor),
            effectView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            effectView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        let islandBackground = ThemedPanelView()
        islandBackground.fill = AppPalette.islandSurface
        islandBackground.corners = .all
        islandBackground.cornerRadius = QuickPopupPanel.cornerRadius
        islandBackground.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(islandBackground)
        NSLayoutConstraint.activate([
            islandBackground.topAnchor.constraint(equalTo: effectView.topAnchor),
            islandBackground.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            islandBackground.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            islandBackground.bottomAnchor.constraint(equalTo: effectView.bottomAnchor)
        ])

        let brandTile = IconTileView()
        brandTile.configure(
            symbolName: "square.grid.2x2.fill",
            fallback: "O",
            tint: AppPalette.tagBlue.resolved(for: effectView.effectiveAppearance),
            accessibleText: "OpenClipy"
        )

        let titleLabel = NSTextField(labelWithString: "OpenClipy")
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = AppPalette.preferredText.resolved(for: effectView.effectiveAppearance)

        let countLabel = NSTextField(labelWithString: "")
        countLabel.font = AppTypography.footnote
        countLabel.textColor = AppPalette.secondaryText.resolved(for: effectView.effectiveAppearance)
        countLabel.setAccessibilityIdentifier("popup.count")

        let header = NSView()
        for view in [brandTile, titleLabel, countLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
        }

        let searchField = NSSearchField()
        searchField.placeholderString = "Search…"
        searchField.setAccessibilityLabel("Search clipboard history")
        searchField.setAccessibilityIdentifier("popup.search")
        searchField.delegate = self
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = false
        self.searchField = searchField

        let openLibrary = IconActionButton(
            symbolName: "macwindow",
            fallbackTitle: "Library",
            accessibilityLabel: "Open clipboard library",
            target: self,
            action: #selector(openLibraryTapped)
        )
        openLibrary.setAccessibilityIdentifier("popup.openLibrary")

        let filterRow = NSView()
        let tagStack = NSStackView()
        tagStack.orientation = .horizontal
        tagStack.spacing = 6
        tagStack.alignment = .centerY
        tagStack.setAccessibilityIdentifier("popup.tags")
        tagStrip = tagStack

        let filterStack = NSStackView()
        filterStack.orientation = .horizontal
        filterStack.spacing = 6
        filterStack.alignment = .centerY
        filterStack.setAccessibilityIdentifier("popup.filters")
        self.filterStack = filterStack

        for view in [tagStack, filterStack] {
            view.translatesAutoresizingMaskIntoConstraints = false
            filterRow.addSubview(view)
        }

        let layout = NSCollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = NSSize(
            width: AppMetrics.islandCardWidth,
            height: AppMetrics.islandCardHeight
        )
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)

        let collection = NSCollectionView()
        collection.collectionViewLayout = layout
        collection.dataSource = self
        collection.delegate = self
        collection.isSelectable = true
        collection.allowsMultipleSelection = false
        collection.allowsEmptySelection = true
        collection.backgroundColors = [.clear]
        collection.register(
            IslandCardItem.self,
            forItemWithIdentifier: IslandCardItem.reuseIdentifier
        )
        collection.setAccessibilityLabel("Clipboard history")
        collection.setAccessibilityIdentifier("popup.list")
        collection.registerForDraggedTypes([.fileURL, .png, .tiff, .string])
        let menu = NSMenu()
        menu.delegate = self
        collection.menu = menu
        let doubleClick = NSClickGestureRecognizer(
            target: self,
            action: #selector(tableDoubleClicked)
        )
        doubleClick.numberOfClicksRequired = 2
        collection.addGestureRecognizer(doubleClick)
        self.collectionView = collection

        let scrollView = NSScrollView()
        scrollView.documentView = collection
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        self.scrollView = scrollView

        let previewTextLabel = NSTextField(wrappingLabelWithString: "")
        previewTextLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        previewTextLabel.textColor = AppPalette.preferredText.resolved(for: effectView.effectiveAppearance)
        previewTextLabel.maximumNumberOfLines = 2
        previewTextLabel.lineBreakMode = .byTruncatingTail
        previewTextLabel.setAccessibilityIdentifier("popup.preview")
        self.previewTextLabel = previewTextLabel

        let previewMetaLabel = NSTextField(labelWithString: "")
        previewMetaLabel.font = AppTypography.footnote
        previewMetaLabel.textColor = AppPalette.secondaryText.resolved(for: effectView.effectiveAppearance)
        previewMetaLabel.lineBreakMode = .byTruncatingTail
        self.previewMetaLabel = previewMetaLabel

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.alignment = .center
        statusLabel.textColor = AppPalette.secondaryText.resolved(for: effectView.effectiveAppearance)
        statusLabel.font = AppTypography.callout
        statusLabel.maximumNumberOfLines = 2
        statusLabel.isHidden = true
        statusLabel.setAccessibilityLabel("Status")
        statusLabel.setAccessibilityIdentifier("popup.status")

        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isHidden = true

        let hintLabel = NSTextField(
            labelWithString: "← → navigate    ↩ paste    ⌘C copy    ⌘P pin    esc close"
        )
        hintLabel.alignment = .center
        hintLabel.font = AppTypography.footnote
        hintLabel.textColor = AppPalette.secondaryText.resolved(for: effectView.effectiveAppearance)
        hintLabel.setAccessibilityIdentifier("popup.hint")

        for view in [
            header, searchField, openLibrary, filterRow, scrollView,
            previewTextLabel, previewMetaLabel, statusLabel, spinner, hintLabel
        ] {
            view.translatesAutoresizingMaskIntoConstraints = false
            effectView.addSubview(view)
        }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: effectView.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 14),
            header.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -14),
            header.heightAnchor.constraint(equalToConstant: 26),

            brandTile.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            brandTile.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            brandTile.widthAnchor.constraint(equalToConstant: 22),
            brandTile.heightAnchor.constraint(equalToConstant: 22),
            titleLabel.leadingAnchor.constraint(equalTo: brandTile.trailingAnchor, constant: 7),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            countLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 8),
            countLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            searchField.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            searchField.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            searchField.widthAnchor.constraint(equalToConstant: 280),
            searchField.heightAnchor.constraint(equalToConstant: 24),

            openLibrary.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            openLibrary.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            openLibrary.widthAnchor.constraint(equalToConstant: 22),
            openLibrary.heightAnchor.constraint(equalToConstant: 22),

            filterRow.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4),
            filterRow.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 14),
            filterRow.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -14),
            filterRow.heightAnchor.constraint(equalToConstant: 26),

            tagStack.leadingAnchor.constraint(equalTo: filterRow.leadingAnchor),
            tagStack.centerYAnchor.constraint(equalTo: filterRow.centerYAnchor),
            tagStack.trailingAnchor.constraint(lessThanOrEqualTo: filterStack.leadingAnchor, constant: -10),
            filterStack.leadingAnchor.constraint(greaterThanOrEqualTo: tagStack.trailingAnchor, constant: 10),
            filterStack.centerYAnchor.constraint(equalTo: filterRow.centerYAnchor),
            filterStack.trailingAnchor.constraint(lessThanOrEqualTo: filterRow.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: filterRow.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            scrollView.heightAnchor.constraint(equalToConstant: 148),

            previewTextLabel.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 2),
            previewTextLabel.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 16),
            previewTextLabel.trailingAnchor.constraint(equalTo: previewMetaLabel.leadingAnchor, constant: -10),
            previewTextLabel.heightAnchor.constraint(equalToConstant: 30),

            previewMetaLabel.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -16),
            previewMetaLabel.centerYAnchor.constraint(equalTo: previewTextLabel.centerYAnchor),
            previewMetaLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 170),

            statusLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.trailingAnchor, constant: -24),

            spinner.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            spinner.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -8),

            hintLabel.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 16),
            hintLabel.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -16),
            hintLabel.bottomAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -8),
            hintLabel.heightAnchor.constraint(equalToConstant: 14)
        ])

        self.statusLabel = statusLabel
        self.spinner = spinner
        self.countLabel = countLabel

        rebuildFilterPills()
        rebuildTagStrip()
        return container
    }

    private func rebuildFilterPills() {
        guard let stack = filterStack else {
            return
        }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let categories: [ManagerCategory] = [
            .all, .screenshots, .text, .links, .email, .images, .folders
        ]
        for category in categories {
            let pill = FilterPillButton(
                title: category.title,
                symbolName: AppIcon.categorySymbol(for: category),
                tint: filterTint(for: category),
                target: self,
                action: #selector(filterPillTapped(_:))
            )
            pill.identifier = NSUserInterfaceItemIdentifier(category.rawValue)
            pill.setActive(category == filterCategory)
            stack.addArrangedSubview(pill)
        }

        let more = NSPopUpButton(frame: .zero, pullsDown: true)
        more.addItem(withTitle: "More")
        more.isBordered = false
        more.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        for category in ManagerCategory.allCases where !categories.contains(category) {
            let item = NSMenuItem(
                title: category.title,
                action: #selector(moreFilterChosen(_:)),
                keyEquivalent: ""
            )
            item.representedObject = category.rawValue
            item.target = self
            more.menu?.addItem(item)
        }
        stack.addArrangedSubview(more)
    }

    private func rebuildTagStrip() {
        guard let stack = tagStrip else {
            return
        }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        for (index, tag) in tags.prefix(4).enumerated() {
            let chip = TagChipButton(
                title: tag.name,
                target: self,
                action: #selector(tagFilterTapped(_:))
            )
            chip.identifier = NSUserInterfaceItemIdentifier(tag.id.uuidString)
            chip.setActive(selectedTagID == tag.id)
            chip.setTint(Self.tagTint(at: index))
            stack.addArrangedSubview(chip)
        }

        if selectedTagID != nil {
            let clear = TagChipButton(
                title: "×",
                style: .add,
                target: self,
                action: #selector(clearTagFilter)
            )
            clear.setAccessibilityLabel("Clear tag filter")
            stack.addArrangedSubview(clear)
        }
    }

    private func filterTint(for category: ManagerCategory) -> AppPalette.Pair? {
        guard category != .all else {
            return nil
        }
        let tint = AppIcon.categoryTint(for: category)
        return AppPalette.Pair(light: tint, dark: tint)
    }

    private static func tagTint(at index: Int) -> AppPalette.Pair {
        let tints = [
            AppPalette.tagBlue,
            AppPalette.tagGreen,
            AppPalette.tagOrange,
            AppPalette.tagPurple,
            AppPalette.tagRed,
            AppPalette.tagTeal
        ]
        return tints[index % tints.count]
    }

    @objc private func filterPillTapped(_ sender: FilterPillButton) {
        guard let raw = sender.identifier?.rawValue,
              let category = ManagerCategory(rawValue: raw) else {
            return
        }
        filterCategory = category
        rebuildFilterPills()
        reloadSynchronously()
    }

    @objc private func moreFilterChosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let category = ManagerCategory(rawValue: raw) else {
            return
        }
        filterCategory = category
        rebuildFilterPills()
        reloadSynchronously()
    }

    @objc private func tagFilterTapped(_ sender: TagChipButton) {
        guard let raw = sender.identifier?.rawValue,
              let id = UUID(uuidString: raw) else {
            return
        }
        selectedTagID = selectedTagID == id ? nil : id
        rebuildTagStrip()
        reloadSynchronously()
    }

    @objc private func clearTagFilter() {
        selectedTagID = nil
        rebuildTagStrip()
        reloadSynchronously()
    }

    @objc private func openLibraryTapped() {
        hide()
        onOpenLibrary?()
    }

    private func reloadTags() {
        do {
            tags = try tagProvider?.tags() ?? []
        } catch {
            tags = []
        }
        rebuildTagStrip()
    }

    private func moveSelection(by delta: Int) {
        guard !items.isEmpty else {
            return
        }
        let next = min(max(selectedIndex + delta, 0), items.count - 1)
        selectItem(at: next)
    }

    private static func roundedMaskImage(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let size = NSSize(width: edge, height: edge)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    private func makePreviewContainer() -> NSView {
        let container = NSView()

        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.isHidden = true
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 4
        imageView.layer?.masksToBounds = true

        let textLabel = NSTextField(wrappingLabelWithString: "")
        textLabel.font = AppTypography.callout
        textLabel.maximumNumberOfLines = 2
        textLabel.lineBreakMode = .byTruncatingTail
        textLabel.usesSingleLineMode = false
        textLabel.cell?.wraps = true
        textLabel.setAccessibilityLabel("Preview")
        textLabel.setAccessibilityIdentifier("popup.preview")

        let metaLabel = NSTextField(labelWithString: "")
        metaLabel.font = AppTypography.footnote
        metaLabel.textColor = AppColors.secondaryLabel
        metaLabel.lineBreakMode = .byTruncatingTail

        container.addSubview(imageView)
        container.addSubview(textLabel)
        container.addSubview(metaLabel)
        for view in [imageView, textLabel, metaLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        let leading = textLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor)

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            imageView.topAnchor.constraint(equalTo: container.topAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 56),
            imageView.heightAnchor.constraint(equalToConstant: 56),

            leading,
            textLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            textLabel.topAnchor.constraint(equalTo: container.topAnchor),
            textLabel.bottomAnchor.constraint(lessThanOrEqualTo: metaLabel.topAnchor, constant: -4),

            metaLabel.leadingAnchor.constraint(equalTo: textLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            metaLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        self.previewImageView = imageView
        self.previewTextLabel = textLabel
        self.previewMetaLabel = metaLabel
        self.previewLeadingConstraint = leading

        return container
    }
}

extension QuickPopupController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let collectionView = collectionView else {
            return
        }

        let location = collectionView.convert(
            panel?.mouseLocationOutsideOfEventStream ?? .zero,
            from: nil
        )
        if let indexPath = collectionView.indexPathForItem(at: location) {
            selectItem(at: indexPath.item)
        }

        let copyItem = NSMenuItem(title: "Copy", action: #selector(contextCopy), keyEquivalent: "")
        copyItem.target = self
        copyItem.isEnabled = selectedRecord != nil
        menu.addItem(copyItem)

        let pasteItem = NSMenuItem(title: "Paste", action: #selector(contextPaste), keyEquivalent: "")
        pasteItem.target = self
        pasteItem.isEnabled = selectedRecord != nil
        menu.addItem(pasteItem)

        menu.addItem(.separator())

        let pinTitle = selectedRecord?.item.isPinned == true ? "Unpin" : "Pin"
        let pinItem = NSMenuItem(title: pinTitle, action: #selector(contextPin), keyEquivalent: "")
        pinItem.target = self
        pinItem.isEnabled = actions != nil && selectedRecord != nil
        menu.addItem(pinItem)

        menu.addItem(.separator())

        let deleteItem = NSMenuItem(
            title: "Delete…",
            action: #selector(contextDelete),
            keyEquivalent: ""
        )
        deleteItem.target = self
        deleteItem.isEnabled = actions != nil && selectedRecord != nil
        menu.addItem(deleteItem)
    }

    @objc private func contextCopy() {
        restoreSelection()
    }

    @objc private func contextPaste() {
        pasteSelection()
    }

    @objc private func contextPin() {
        togglePinSelection()
    }

    @objc private func contextDelete() {
        deleteSelection()
    }
}

extension QuickPopupController: NSSearchFieldDelegate {
    func controlTextDidChange(_ notification: Notification) {
        scheduleSearch()
    }

    func control(
        _ control: NSControl,
        textView: NSTextView,
        doCommandBy commandSelector: Selector
    ) -> Bool {
        guard commandSelector == #selector(NSResponder.insertNewline(_:)) else {
            return false
        }
        pasteSelection()
        return true
    }
}

private final class PopupItemCellView: NSTableCellView {
    private let badgeView = ContentTypeBadgeView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let pinImageView = NSImageView()
    private let pinFallbackLabel = NSTextField(labelWithString: "●")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        titleLabel.font = AppTypography.itemTitle
        titleLabel.textColor = AppColors.label
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = AppTypography.itemSubtitle
        subtitleLabel.textColor = AppColors.secondaryLabel
        subtitleLabel.lineBreakMode = .byTruncatingTail

        pinImageView.imageScaling = .scaleProportionallyDown
        pinImageView.isHidden = true
        if let pin = AppIcon.symbol("pin.fill", description: "Pinned") {
            pin.isTemplate = true
            pinImageView.image = pin
            if #available(macOS 10.14, *) {
                pinImageView.contentTintColor = AppColors.accent
            }
        }

        pinFallbackLabel.font = AppTypography.smallCaption
        pinFallbackLabel.textColor = AppColors.accent
        pinFallbackLabel.alignment = .right
        pinFallbackLabel.isHidden = true

        for view in [badgeView, titleLabel, subtitleLabel, pinImageView, pinFallbackLabel] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            badgeView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppSpacing.medium),
            badgeView.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeView.widthAnchor.constraint(equalToConstant: 28),
            badgeView.heightAnchor.constraint(equalToConstant: 22),

            titleLabel.leadingAnchor.constraint(equalTo: badgeView.trailingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            titleLabel.trailingAnchor.constraint(equalTo: pinImageView.leadingAnchor, constant: -8),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),

            pinImageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            pinImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinImageView.widthAnchor.constraint(equalToConstant: 14),
            pinImageView.heightAnchor.constraint(equalToConstant: 14),

            pinFallbackLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            pinFallbackLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinFallbackLabel.widthAnchor.constraint(equalToConstant: 10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("PopupItemCellView does not support NSCoder")
    }

    func configure(with viewModel: PopupItemViewModel) {
        badgeView.configure(
            contentType: viewModel.item.primaryType,
            fallbackText: viewModel.typeBadge,
            accessibleText: viewModel.typeBadge
        )
        titleLabel.stringValue = viewModel.title
        subtitleLabel.stringValue = viewModel.subtitle

        let hasSymbol = pinImageView.image != nil
        pinImageView.isHidden = !viewModel.isPinned || !hasSymbol
        pinFallbackLabel.isHidden = !viewModel.isPinned || hasSymbol
        setAccessibilityLabel("\(viewModel.typeBadge), \(viewModel.title), \(viewModel.subtitle)")
        setAccessibilityHelp("Press Return to paste into the previous app.")
    }
}
