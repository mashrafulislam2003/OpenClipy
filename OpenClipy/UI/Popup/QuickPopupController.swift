import AppKit

final class QuickPopupController: NSObject, PopupPresenting, NSTableViewDataSource, NSTableViewDelegate {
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

    private var panel: QuickPopupPanel?
    private var tableView: NSTableView?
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
        settings: SettingsReading? = nil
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
        if let tableView = tableView {
            panel.makeFirstResponder(tableView)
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
        tableView?.rowHeight = settings?.current().compactRows == true
            ? AppMetrics.compactRowHeight
            : AppMetrics.listRowHeight
    }

    private func makeQuery() -> SearchQuery {
        SearchQuery(text: searchField?.stringValue ?? "")
    }

    private func loadItems(for query: SearchQuery) -> Result<[ClipboardItem], AppError> {
        do {
            let limit = currentItemLimit

            if !query.trimmedText.isEmpty, let searchService = searchService {
                return .success(try searchService.search(query, limit: limit))
            }

            let recent = try history.recentItems(limit: limit)
            if query.trimmedText.isEmpty {
                return .success(recent)
            }
            return .success(SearchMatcher.search(recent, query: query, limit: limit))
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
        if let tableView = tableView {
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }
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
        applyAppearanceSettings()
        tableView?.reloadData()

        if items.isEmpty {
            selectedIndex = -1
            tableView?.deselectAll(nil)
            showStatus(emptyMessage(for: query))
        } else {
            selectedIndex = 0
            tableView?.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView?.scrollRowToVisible(0)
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
        let row = tableView.map { $0.selectedRow >= 0 ? $0.selectedRow : selectedIndex } ?? selectedIndex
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

        let titleLabel = NSTextField(labelWithString: "OpenClipy")
        titleLabel.font = AppTypography.headline

        let countLabel = NSTextField(labelWithString: "")
        countLabel.font = AppTypography.subheadline
        countLabel.textColor = AppColors.secondaryLabel
        countLabel.alignment = .right
        countLabel.setAccessibilityIdentifier("popup.count")

        let header = NSView()
        header.addSubview(titleLabel)
        header.addSubview(countLabel)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.translatesAutoresizingMaskIntoConstraints = false

        let searchField = NSSearchField()
        searchField.placeholderString = "Search clipboard history"
        searchField.setAccessibilityLabel("Search clipboard history")
        searchField.setAccessibilityIdentifier("popup.search")
        searchField.delegate = self
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = false
        self.searchField = searchField

        let previewContainer = makePreviewContainer()

        let tableView = NSTableView()
        tableView.headerView = nil
        tableView.rowHeight = AppMetrics.listRowHeight
        tableView.intercellSpacing = .zero
        tableView.backgroundColor = .clear
        tableView.focusRingType = .none
        tableView.selectionHighlightStyle = .regular
        tableView.delegate = self
        tableView.dataSource = self
        tableView.target = self
        tableView.doubleAction = #selector(tableDoubleClicked)
        tableView.setAccessibilityLabel("Clipboard history")
        tableView.setAccessibilityIdentifier("popup.list")
        let menu = NSMenu()
        menu.delegate = self
        tableView.menu = menu
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.alignment = .center
        statusLabel.textColor = AppColors.secondaryLabel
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
            labelWithString: "↑ ↓ navigate    ↩ paste    ⌘C copy    ⌘P pin    esc close"
        )
        hintLabel.alignment = .center
        hintLabel.font = AppTypography.footnote
        hintLabel.textColor = AppColors.secondaryLabel
        hintLabel.setAccessibilityIdentifier("popup.hint")

        for view in [header, searchField, previewContainer, scrollView, statusLabel, spinner, hintLabel] {
            effectView.addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: effectView.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 16),
            header.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -16),
            header.heightAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            countLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),

            searchField.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            searchField.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -16),
            searchField.heightAnchor.constraint(equalToConstant: 26),

            previewContainer.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            previewContainer.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 16),
            previewContainer.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -16),
            previewContainer.heightAnchor.constraint(equalToConstant: 72),

            scrollView.topAnchor.constraint(equalTo: previewContainer.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -10),
            scrollView.bottomAnchor.constraint(equalTo: hintLabel.topAnchor, constant: -6),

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

        self.tableView = tableView
        self.scrollView = scrollView
        self.statusLabel = statusLabel
        self.spinner = spinner
        self.countLabel = countLabel

        return container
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
        guard let tableView = tableView else {
            return
        }

        let location = tableView.convert(
            panel?.mouseLocationOutsideOfEventStream ?? .zero,
            from: nil
        )
        let row = tableView.row(at: location)
        if row >= 0 {
            selectItem(at: row)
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
