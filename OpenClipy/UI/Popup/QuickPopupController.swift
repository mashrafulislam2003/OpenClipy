import AppKit

final class QuickPopupController: NSObject, PopupPresenting, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout {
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
    private let permission: PastePermissionChecking?

    private var panel: QuickPopupPanel?
    private var collectionView: NSCollectionView?
    private var filterCategory: ManagerCategory = .all
    private var selectedTagID: UUID?
    private var filterStack: NSStackView?
    private var tagStrip: NSStackView?
    private var categoryScroll: NSScrollView?
    private var moreButton: FilterPillButton?
    private var tags: [ClipboardTag] = []
    var onOpenLibrary: (() -> Void)?
    private var scrollView: NSScrollView?
    private var searchField: NSSearchField?
    private var statusLabel: NSTextField?
    private var spinner: NSProgressIndicator?
    private var countLabel: NSTextField?
    private var previewView: PopupPreviewView?
    private var permissionBanner: NSView?
    private var permissionBannerHeight: NSLayoutConstraint?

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
    private var localKeyMonitor: Any?
    private var workspaceObserver: NSObjectProtocol?
    private var activationObserver: NSObjectProtocol?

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
        permission: PastePermissionChecking? = nil,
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
        self.permission = permission
        self.tagProvider = tags
        self.importer = importer
        super.init()
        observePasteTargetChanges()
        observeActivation()
    }

    deinit {
        removeGlobalMonitor()
        removeLocalKeyMonitor()
        if let workspaceObserver = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        if let activationObserver = activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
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
        // Activation is asynchronous; a nonactivating panel can otherwise be
        // ordered beneath the previously active application's windows.
        panel.orderFrontRegardless()
        reloadTags()
        refreshPermissionState()
        if let collectionView = collectionView {
            panel.makeFirstResponder(collectionView)
        }
        installGlobalMonitor()
        installLocalKeyMonitor()
        subscribeToHistoryChanges()
        reload()
    }

    func hide() {
        hide(restoringFocus: true)
    }

    private func hide(restoringFocus: Bool) {
        reloadWorkItem?.cancel()
        reloadWorkItem = nil
        previewGeneration += 1
        let wasVisible = panel?.isVisible ?? false
        panel?.orderOut(nil)
        removeGlobalMonitor()
        removeLocalKeyMonitor()
        eventSubscription?.cancel()
        eventSubscription = nil
        if restoringFocus, wasVisible {
            restoreFocusToPreviousApp()
        }
    }

    func close() {
        hide()
    }

    // MARK: - Collection view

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
        layout collectionViewLayout: NSCollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> NSSize {
        let width = collectionView.bounds.width > 1
            ? collectionView.bounds.width
            : AppMetrics.islandCardWidth
        return NSSize(width: width, height: AppMetrics.islandCardHeight)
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
            scrollPosition: .nearestVerticalEdge
        )
        collectionView?.scrollToItems(
            at: [indexPath],
            scrollPosition: .nearestVerticalEdge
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
            if case .permissionDenied = error {
                refreshPermissionState()
            }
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

    @objc private func clearHistoryTapped() {
        clearHistory(confirming: true)
    }

    func clearHistory(confirming: Bool) {
        guard confirming else {
            performClearHistory()
            return
        }

        let alert = NSAlert()
        alert.messageText = "Clear all clipboard history?"
        alert.informativeText = "Every entry and stored attachment will be deleted. Pinned items are included."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Clear History")
        alert.addButton(withTitle: "Cancel")
        if #available(macOS 11.0, *) {
            alert.buttons.first?.hasDestructiveAction = true
        }

        let performClear = { [weak self] in
            self?.performClearHistory()
        }
        if let panel = panel {
            alert.beginSheetModal(for: panel) { response in
                if response == .alertFirstButtonReturn {
                    performClear()
                }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            performClear()
        }
    }

    private func performClearHistory() {
        do {
            try history.clearAll()
            logger.log(LogEvent(category: "popup", name: "history_cleared"))
            reloadSynchronously()
            showStatus("History cleared")
            AccessibilitySupport.announceChange(of: statusLabel)
        } catch let error as AppError {
            showError(error)
        } catch {
            showError(.storageFailure(operation: "clear_history"))
        }
    }

    private func focusSearch() {
        guard let searchField = searchField else {
            return
        }
        panel?.makeFirstResponder(searchField)
    }

    // MARK: - Paste target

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
            if self.isVisible {
                self.refreshPermissionState()
            }
        }
    }

    private func observeActivation() {
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, self.isVisible else {
                return
            }
            self.refreshPermissionState()
        }
    }

    private func restoreFocusToPreviousApp() {
        guard let target = pasteTargetBundleIdentifier,
              target != Bundle.main.bundleIdentifier else {
            return
        }
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier else {
            return
        }
        WorkspacePasteTargetActivator().activateApplication(bundleIdentifier: target)
    }

    // MARK: - Permission

    func refreshPermissionState() {
        guard let banner = permissionBanner else {
            return
        }
        let granted = permission?.isTrusted ?? true
        banner.isHidden = granted
        permissionBannerHeight?.constant = granted ? 0 : AppMetrics.popupPermissionHeight
    }

    @objc private func permissionActionTapped() {
        permission?.requestPermission()
        permission?.openSystemSettings()
        showStatus("Enable OpenClipy in System Settings → Privacy & Security → Accessibility.")
    }

    // MARK: - Restore / copy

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
        pasteSelection()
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
                scrollPosition: .nearestVerticalEdge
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
        let description: String
        if case .permissionDenied = error {
            description = "Permission denied: Accessibility. Enable OpenClipy in System Settings → "
                + "Privacy & Security → Accessibility, then try again."
        } else {
            description = error.errorDescription ?? "Something went wrong."
        }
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

    // MARK: - Preview

    private func updatePreviewForSelection() {
        let collectionRow = collectionView?.selectionIndexPaths.first?.item
        let row = collectionRow ?? selectedIndex
        guard row >= 0, row < items.count else {
            clearPreview()
            return
        }

        let record = items[row]
        let item = record.item

        if let colorInfo = colorInfo(for: item) {
            previewGeneration += 1
            let image = ColorSwatchRenderer.image(
                for: colorInfo,
                size: NSSize(width: 228, height: 118)
            )
            let rgb = "\(Int((colorInfo.red * 255).rounded())), "
                + "\(Int((colorInfo.green * 255).rounded())), "
                + "\(Int((colorInfo.blue * 255).rounded()))"
            previewView?.configure(
                record: record,
                image: image,
                detailOverride: "\(colorInfo.hexString)  ·  RGB \(rgb)"
            )
            return
        }

        guard let path = imageAttachmentPath(for: item) else {
            previewGeneration += 1
            previewView?.configure(record: record, image: nil)
            return
        }

        if let cached = previewImageCache[item.id] {
            previewGeneration += 1
            previewView?.configure(record: record, image: cached)
            return
        }

        previewGeneration += 1
        let currentGeneration = previewGeneration
        previewView?.configure(record: record, image: nil)

        previewQueue.async { [weak self] in
            guard let self = self else {
                return
            }

            let image: NSImage?
            if let data = try? self.attachments.load(relativePath: path),
               let thumbnail = ThumbnailGenerator.makeThumbnail(from: data, maxPixelSize: 420) {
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
                    self.previewView?.setImage(image)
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
        previewView?.clear()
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

    private func installLocalKeyMonitor() {
        guard localKeyMonitor == nil else {
            return
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isVisible, event.window === self.panel else {
                return event
            }
            // Escape must close the popup even while the search field's field
            // editor is first responder and would otherwise swallow it.
            if event.keyCode == 53, !event.modifierFlags.contains(.command) {
                self.hide()
                return nil
            }
            return event
        }
    }

    private func removeLocalKeyMonitor() {
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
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

    // MARK: - Layout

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

        let surface = ThemedPanelView()
        surface.fill = AppPalette.popupSurface
        surface.strokeColor = AppPalette.islandStroke
        surface.corners = .all
        surface.cornerRadius = QuickPopupPanel.cornerRadius
        surface.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(surface)
        NSLayoutConstraint.activate([
            surface.topAnchor.constraint(equalTo: effectView.topAnchor),
            surface.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            surface.bottomAnchor.constraint(equalTo: effectView.bottomAnchor)
        ])

        let header = makeHeader()
        let categoryRow = makeCategoryRow()
        let listScroll = makeHistoryList()
        let preview = PopupPreviewView()
        preview.translatesAutoresizingMaskIntoConstraints = false
        previewView = preview

        let banner = makePermissionBanner()
        permissionBanner = banner

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.alignment = .center
        statusLabel.textColor = AppPalette.secondaryText.resolved(for: effectView.effectiveAppearance)
        statusLabel.font = AppTypography.callout
        statusLabel.maximumNumberOfLines = 3
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.isHidden = true
        statusLabel.setAccessibilityLabel("Status")
        statusLabel.setAccessibilityIdentifier("popup.status")
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        self.statusLabel = statusLabel

        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isHidden = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        self.spinner = spinner

        let footer = makeFooter()

        for view in [header, categoryRow, listScroll, preview, banner, statusLabel, spinner, footer] {
            view.translatesAutoresizingMaskIntoConstraints = false
            surface.addSubview(view)
        }

        let bannerHeight = banner.heightAnchor.constraint(
            equalToConstant: AppMetrics.popupPermissionHeight
        )
        bannerHeight.isActive = true
        permissionBannerHeight = bannerHeight

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: surface.topAnchor, constant: 14),
            header.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: AppMetrics.popupInset),
            header.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -AppMetrics.popupInset),
            header.heightAnchor.constraint(equalToConstant: AppMetrics.popupHeaderHeight),

            categoryRow.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            categoryRow.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 14),
            categoryRow.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -14),
            categoryRow.heightAnchor.constraint(equalToConstant: AppMetrics.popupCategoryHeight),

            listScroll.topAnchor.constraint(equalTo: categoryRow.bottomAnchor, constant: 10),
            listScroll.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: AppMetrics.popupInset),
            listScroll.trailingAnchor.constraint(equalTo: preview.leadingAnchor, constant: -12),
            listScroll.bottomAnchor.constraint(equalTo: banner.topAnchor, constant: -10),

            preview.topAnchor.constraint(equalTo: listScroll.topAnchor),
            preview.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -AppMetrics.popupInset),
            preview.widthAnchor.constraint(equalToConstant: AppMetrics.popupPreviewWidth),
            preview.bottomAnchor.constraint(equalTo: listScroll.bottomAnchor),

            banner.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: AppMetrics.popupInset),
            banner.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -AppMetrics.popupInset),
            banner.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),

            footer.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: AppMetrics.popupInset),
            footer.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -AppMetrics.popupInset),
            footer.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -14),
            footer.heightAnchor.constraint(equalToConstant: AppMetrics.popupFooterHeight),

            statusLabel.centerXAnchor.constraint(equalTo: listScroll.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: listScroll.centerYAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: listScroll.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: listScroll.trailingAnchor, constant: -20),

            spinner.centerXAnchor.constraint(equalTo: listScroll.centerXAnchor),
            spinner.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -10)
        ])

        rebuildFilterPills()
        rebuildTagStrip()
        return container
    }

    private func makeHeader() -> NSView {
        let header = NSView()

        let brandTile = IconTileView()
        brandTile.configure(
            symbolName: "square.grid.2x2.fill",
            fallback: "O",
            tint: AppPalette.tagBlue.resolved(for: .current),
            accessibleText: "OpenClipy"
        )

        let titleLabel = NSTextField(labelWithString: "OpenClipy")
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = AppPalette.preferredText.resolved(for: .current)

        let countLabel = NSTextField(labelWithString: "")
        countLabel.font = AppTypography.footnote
        countLabel.textColor = AppPalette.secondaryText.resolved(for: .current)
        countLabel.setAccessibilityIdentifier("popup.count")
        self.countLabel = countLabel

        let searchField = NSSearchField()
        searchField.placeholderString = "Search clipboard…"
        searchField.setAccessibilityLabel("Search clipboard history")
        searchField.setAccessibilityIdentifier("popup.search")
        searchField.delegate = self
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = false
        if let cell = searchField.cell as? NSSearchFieldCell,
           let searchIcon = AppIcon.symbol("magnifyingglass", description: "Search") {
            searchIcon.size = NSSize(width: 14, height: 14)
            cell.searchButtonCell?.image = searchIcon
            cell.searchButtonCell?.imagePosition = .imageOnly
        }
        self.searchField = searchField

        let library = IconActionButton(
            symbolName: "macwindow",
            fallbackTitle: "Library",
            accessibilityLabel: "Open clipboard library",
            target: self,
            action: #selector(openLibraryTapped)
        )
        library.setAccessibilityIdentifier("popup.openLibrary")

        let close = IconActionButton(
            symbolName: "xmark",
            fallbackTitle: "Close",
            accessibilityLabel: "Close popup",
            target: self,
            action: #selector(closeTapped)
        )
        close.setAccessibilityIdentifier("popup.close")

        for view in [brandTile, titleLabel, countLabel, searchField, library, close] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
        }

        NSLayoutConstraint.activate([
            brandTile.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            brandTile.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            brandTile.widthAnchor.constraint(equalToConstant: 24),
            brandTile.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: brandTile.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            countLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 8),
            countLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            close.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            close.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: 20),
            close.heightAnchor.constraint(equalToConstant: 20),

            library.trailingAnchor.constraint(equalTo: close.leadingAnchor, constant: -10),
            library.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            library.widthAnchor.constraint(equalToConstant: 20),
            library.heightAnchor.constraint(equalToConstant: 20),

            searchField.trailingAnchor.constraint(equalTo: library.leadingAnchor, constant: -12),
            searchField.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            searchField.widthAnchor.constraint(equalToConstant: 220),
            searchField.heightAnchor.constraint(equalToConstant: 24),
            searchField.leadingAnchor.constraint(greaterThanOrEqualTo: countLabel.trailingAnchor, constant: 16)
        ])

        return header
    }

    private func makeCategoryRow() -> NSView {
        let container = NSView()

        let scroll = NSScrollView()
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.horizontalScrollElasticity = .automatic
        scroll.verticalScrollElasticity = .none
        scroll.translatesAutoresizingMaskIntoConstraints = false
        categoryScroll = scroll

        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 5
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        row.setAccessibilityIdentifier("popup.filters")
        filterStack = row

        let tags = NSStackView()
        tags.orientation = .horizontal
        tags.spacing = 6
        tags.alignment = .centerY
        tags.translatesAutoresizingMaskIntoConstraints = false
        tags.setAccessibilityIdentifier("popup.tags")
        tagStrip = tags

        let content = NSStackView(views: [row, tags])
        content.orientation = .horizontal
        content.spacing = 10
        content.alignment = .centerY
        content.translatesAutoresizingMaskIntoConstraints = false

        scroll.documentView = content

        // "More" stays outside the scroll view so it is always reachable.
        let more = FilterPillButton(
            title: "More",
            symbolName: "chevron.down",
            tint: nil,
            target: self,
            action: #selector(moreTapped(_:)),
            imagePosition: .imageTrailing
        )
        more.identifier = NSUserInterfaceItemIdentifier("popup.filters.more")
        more.translatesAutoresizingMaskIntoConstraints = false
        moreButton = more

        for view in [scroll, more] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -8),
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            more.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            more.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            more.heightAnchor.constraint(equalToConstant: 24),

            content.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentView.bottomAnchor)
        ])

        return container
    }

    private func makeHistoryList() -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.itemSize = NSSize(
            width: AppMetrics.islandCardWidth,
            height: AppMetrics.islandCardHeight
        )
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = AppMetrics.popupCardSpacing
        layout.sectionInset = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)

        let collection = PopupCollectionView()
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
        collection.onKeyEvent = { [weak self] event in
            self?.handleCollectionKeyEvent(event) ?? false
        }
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
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        self.scrollView = scrollView
        return scrollView
    }

    private func makePermissionBanner() -> NSView {
        let banner = NSView()
        banner.isHidden = true
        banner.setAccessibilityIdentifier("popup.permission")

        let icon = NSImageView()
        icon.image = AppIcon.symbol("exclamationmark.triangle.fill", description: "Permission required")
        icon.imageScaling = .scaleProportionallyDown
        if #available(macOS 10.14, *) {
            icon.contentTintColor = AppPalette.tagOrange.resolved(for: .current)
        }

        let label = NSTextField(labelWithString: "Accessibility access is required to paste into other apps.")
        label.font = AppTypography.footnote
        label.textColor = AppPalette.secondaryText.resolved(for: .current)
        label.lineBreakMode = .byTruncatingTail

        let button = NSButton(
            title: "Enable…",
            target: self,
            action: #selector(permissionActionTapped)
        )
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        button.setAccessibilityLabel("Enable Accessibility permission")

        for view in [icon, label, button] {
            view.translatesAutoresizingMaskIntoConstraints = false
            banner.addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 10),
            icon.centerYAnchor.constraint(equalTo: banner.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 13),
            icon.heightAnchor.constraint(equalToConstant: 13),

            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            label.centerYAnchor.constraint(equalTo: banner.centerYAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -8),

            button.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -4),
            button.centerYAnchor.constraint(equalTo: banner.centerYAnchor),
            button.heightAnchor.constraint(equalToConstant: 20)
        ])

        banner.wantsLayer = true
        banner.layer?.cornerRadius = 8
        banner.layer?.backgroundColor = AppPalette.tagOrange.resolved(for: .current)
            .withAlphaComponent(0.12)
            .cgColor
        return banner
    }

    private func makeFooter() -> NSView {
        let footer = NSView()

        let hint = NSTextField(labelWithString: "")
        hint.attributedStringValue = Self.footerHint()
        hint.lineBreakMode = .byTruncatingTail
        hint.setAccessibilityIdentifier("popup.hint")
        hint.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(hint)

        let clearButton = FooterActionButton(
            title: "Clear History",
            symbolName: "trash",
            target: self,
            action: #selector(clearHistoryTapped)
        )
        clearButton.setAccessibilityIdentifier("popup.clearHistory")
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(clearButton)

        NSLayoutConstraint.activate([
            hint.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: clearButton.leadingAnchor, constant: -12),
            hint.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            clearButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            clearButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            clearButton.heightAnchor.constraint(equalToConstant: 24)
        ])
        return footer
    }

    private static func footerHint() -> NSAttributedString {
        let keyAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: AppPalette.preferredText.resolved(for: .current)
        ]
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: AppPalette.secondaryText.resolved(for: .current)
        ]
        let result = NSMutableAttributedString()
        let items: [(key: String, label: String)] = [
            ("↑↓", "Navigate"),
            ("↵", "Paste"),
            ("⌘C", "Copy"),
            ("⌘P", "Pin"),
            ("esc", "Close")
        ]
        for (index, item) in items.enumerated() {
            if index > 0 {
                result.append(NSAttributedString(string: "     ", attributes: labelAttributes))
            }
            result.append(NSAttributedString(string: item.key, attributes: keyAttributes))
            result.append(NSAttributedString(string: " " + item.label, attributes: labelAttributes))
        }
        return result
    }

    private static let primaryCategories: [ManagerCategory] = [
        .all, .text, .links, .images, .files, .colors, .snippets, .pinned
    ]

    private func rebuildFilterPills() {
        guard let stack = filterStack else {
            return
        }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        // Keep the row calm: show the common categories plus whichever
        // secondary category is currently active, so the selection is visible.
        var categories = Self.primaryCategories
        if !categories.contains(filterCategory) {
            categories.append(filterCategory)
        }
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
    }

    @objc private func moreTapped(_ sender: FilterPillButton) {
        let menu = NSMenu()
        for category in ManagerCategory.allCases
        where !Self.primaryCategories.contains(category) {
            let item = NSMenuItem(
                title: category.title,
                action: #selector(moreFilterChosen(_:)),
                keyEquivalent: ""
            )
            item.representedObject = category.rawValue
            item.target = self
            if category == filterCategory {
                item.state = .on
            }
            menu.addItem(item)
        }
        menu.popUp(
            positioning: nil,
            at: NSPoint(x: 0, y: sender.bounds.height + 4),
            in: sender
        )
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
        hide(restoringFocus: false)
        onOpenLibrary?()
    }

    @objc private func closeTapped() {
        hide()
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

    private func handleCollectionKeyEvent(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            guard let characters = event.charactersIgnoringModifiers?.lowercased() else {
                return false
            }
            switch characters {
            case "c":
                restoreSelection()
                return true
            case "v":
                pasteSelection()
                return true
            case "p":
                togglePinSelection()
                return true
            case "f":
                focusSearch()
                return true
            case "o":
                openLibraryTapped()
                return true
            default:
                return false
            }
        }

        switch event.keyCode {
        case 36, 76:
            pasteSelection()
            return true
        case 53:
            hide()
            return true
        case 123, 126:
            moveSelection(by: -1)
            return true
        case 124, 125:
            moveSelection(by: 1)
            return true
        default:
            return false
        }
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
}

// MARK: - Menu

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

// MARK: - Search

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

// MARK: - Popup-specific views

private final class PopupCollectionView: NSCollectionView {
    var onKeyEvent: ((NSEvent) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if onKeyEvent?(event) == true {
            return
        }
        super.keyDown(with: event)
    }
}

private final class PopupPreviewView: NSView {
    private let background = ThemedPanelView()
    private let imageView = NSImageView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let metaLabel = NSTextField(wrappingLabelWithString: "")
    private let detailLabel = NSTextField(wrappingLabelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "↵ Paste     ⌘C Copy")
    private let stack = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        background.fill = AppPalette.islandCard
        background.strokeColor = AppPalette.islandStroke
        background.corners = .all
        background.cornerRadius = 12
        background.translatesAutoresizingMaskIntoConstraints = false
        addSubview(background)

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 8
        imageView.layer?.masksToBounds = true
        imageView.isHidden = true

        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = AppPalette.preferredText.resolved(for: .current)
        titleLabel.maximumNumberOfLines = 8
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isSelectable = true
        titleLabel.setAccessibilityIdentifier("popup.preview")

        metaLabel.font = AppTypography.footnote
        metaLabel.textColor = AppPalette.secondaryText.resolved(for: .current)
        metaLabel.maximumNumberOfLines = 2
        metaLabel.lineBreakMode = .byTruncatingTail

        detailLabel.font = AppTypography.footnote
        detailLabel.textColor = AppPalette.secondaryText.resolved(for: .current)
        detailLabel.maximumNumberOfLines = 3
        detailLabel.lineBreakMode = .byTruncatingTail

        hintLabel.font = AppTypography.smallCaption
        hintLabel.textColor = AppPalette.secondaryText.resolved(for: .current)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 7
        stack.detachesHiddenViews = true
        stack.addArrangedSubview(imageView)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(metaLabel)
        stack.addArrangedSubview(detailLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        addSubview(hintLabel)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: topAnchor),
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),

            imageView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            imageView.heightAnchor.constraint(equalToConstant: 118),

            titleLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            metaLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            detailLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),

            hintLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            hintLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            hintLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: hintLabel.topAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("PopupPreviewView does not support NSCoder")
    }

    func configure(record: PopupItemViewModel, image: NSImage?, detailOverride: String? = nil) {
        titleLabel.stringValue = PopupFormatting.previewTitle(for: record.item)
        metaLabel.stringValue = PopupFormatting.previewMetadata(for: record.item)
        let detail = detailOverride ?? PopupFormatting.previewDetail(for: record.item)
        detailLabel.stringValue = detail
        detailLabel.isHidden = detail.isEmpty
        imageView.image = image
        imageView.isHidden = image == nil
        setAccessibilityLabel("\(record.typeBadge), \(titleLabel.stringValue)")
    }

    func setImage(_ image: NSImage?) {
        imageView.image = image
        imageView.isHidden = image == nil
    }

    func clear() {
        titleLabel.stringValue = ""
        metaLabel.stringValue = ""
        detailLabel.stringValue = ""
        imageView.image = nil
        imageView.isHidden = true
    }
}
