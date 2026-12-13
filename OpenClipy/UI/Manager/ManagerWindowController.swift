import AppKit

enum ManagerViewMode {
    case list
    case grid
}

final class ManagerWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSCollectionViewDataSource, NSCollectionViewDelegate, NSWindowDelegate, NSMenuDelegate, NSToolbarDelegate {
    private let history: ManagerHistoryProviding
    private let writer: ClipboardItemWriting
    private let logger: Logging
    private let events: EventSubscribing?
    private let now: () -> Date
    private let loadQueue: DispatchQueue
    private let thumbnailCache: ManagerThumbnailCache

    private var category: ManagerCategory = .all
    private var viewMode: ManagerViewMode = .list
    private var allItems: [ClipboardItem] = []
    private var filteredItems: [ClipboardItem] = []
    private var viewModels: [PopupItemViewModel] = []
    private var selectedIDs: [UUID] = []
    private var isLoading = false
    private var loadError: AppError?
    private var generation = 0
    private var eventSubscription: EventSubscription?
    private var searchField: NSSearchField?
    private var datePopUp: NSPopUpButton?
    private var applicationPopUp: NSPopUpButton?
    private var dateFilter: SearchDateRange?
    private var applicationFilter: String?
    private var availableApplications: [(identifier: String, title: String)] = []
    private var searchWorkItem: DispatchWorkItem?
    private let organization: ManagerOrganizationProviding?
    private let pasteService: ClipboardPasting?
    private let attachments: SynchronousAttachmentStoring
    private let quickActions: QuickActionProviding?
    private let historySettings: HistorySettingsProviding?
    private let shortcuts: ShortcutConfiguring?
    private let settings: SettingsReading?
    private let itemShortcuts: ItemShortcutProviding?
    private let dropImporter: ClipboardDropping?
    private var pasteTargetBundleIdentifier: String?
    private var workspaceObserver: NSObjectProtocol?
    private var reloadWorkItem: DispatchWorkItem?
    private var collections: [ClipboardCollection] = []
    private var tags: [ClipboardTag] = []
    private var collectionFilter: UUID?
    private var tagFilter: UUID?
    private var sidebarRows: [ManagerSidebarRow] = ManagerCategory.allCases.map { .category($0) }
    private var sidebarContextMenu: NSMenu?
    private var contextSidebarRow: ManagerSidebarRow?

    private var sidebarTable: NSTableView?
    private var itemTable: NSTableView?
    private var collectionView: NSCollectionView?
    private var listScrollView: NSScrollView?
    private var gridScrollView: NSScrollView?
    private var statusLabel: NSTextField?
    private var spinner: NSProgressIndicator?
    private var countLabel: NSTextField?
    private var copyButton: NSButton?
    private var pinButton: NSButton?
    private var deleteButton: NSButton?
    private var clearButton: NSButton?
    private var segmentedControl: NSSegmentedControl?
    private var detailTitleLabel: NSTextField?
    private var detailMetaLabel: NSTextField?
    private var detailTextView: NSTextView?
    private var detailTextScrollView: NSScrollView?
    private var detailImageView: NSImageView?
    private var detailPlaceholderLabel: NSTextField?
    private var splitViewController: NSSplitViewController?
    private var tagChipStack: NSStackView?
    private var detailTagStack: NSStackView?
    private var pasteButton: PrimaryPasteButton?
    private var detailCopyButton: IconActionButton?
    private var detailPinButton: IconActionButton?
    private var detailDeleteButton: IconActionButton?
    private var footerSummaryLabel: NSTextField?
    private var footerSourceIcon: IconTileView?
    private var footerSourceLabel: NSTextField?
    private var notesEditor: NotesEditorView?
    private var shortcutControl: ItemShortcutControlView?
    private var metadataLabel: NSTextField?
    private var notesSaveWorkItem: DispatchWorkItem?
    private var currentDetailItemID: UUID?

    private static let toolbarIdentifier = NSToolbar.Identifier("OpenClipyManagerToolbar")
    private static let toggleSidebarIdentifier = NSToolbarItem.Identifier("OpenClipyToggleSidebar")

    init(
        history: ManagerHistoryProviding,
        writer: ClipboardItemWriting,
        attachments: SynchronousAttachmentStoring,
        logger: Logging,
        events: EventSubscribing? = nil,
        now: @escaping () -> Date = Date.init,
        loadQueue: DispatchQueue = DispatchQueue(label: "org.openclipy.manager.load", qos: .userInitiated),
        organization: ManagerOrganizationProviding? = nil,
        paste: ClipboardPasting? = nil,
        quickActions: QuickActionProviding? = nil,
        historySettings: HistorySettingsProviding? = nil,
        shortcuts: ShortcutConfiguring? = nil,
        settings: SettingsReading? = nil,
        itemShortcuts: ItemShortcutProviding? = nil,
        dropImporter: ClipboardDropping? = nil
    ) {
        self.history = history
        self.organization = organization
        self.pasteService = paste
        self.attachments = attachments
        self.quickActions = quickActions
        self.historySettings = historySettings
        self.shortcuts = shortcuts
        self.settings = settings
        self.itemShortcuts = itemShortcuts
        self.dropImporter = dropImporter
        self.writer = writer
        self.logger = logger
        self.events = events
        self.now = now
        self.loadQueue = loadQueue
        self.thumbnailCache = ManagerThumbnailCache(attachments: attachments)

        let window = ManagerShortcutWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1_200, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "OpenClipy"
        window.setAccessibilityLabel("OpenClipy clipboard manager")
        window.minSize = NSSize(width: 1_100, height: 520)
        window.setFrameAutosaveName("OpenClipyManagerWindow")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .windowBackgroundColor
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)

        window.delegate = self
        let splitViewController = makeSplitViewController()
        self.splitViewController = splitViewController
        window.contentViewController = splitViewController
        window.toolbar = makeToolbar()
        window.toolbar?.isVisible = false
        if #available(macOS 11.0, *) {
            window.toolbarStyle = .unified
        }
        window.onKeyDown = { [weak self] event in
            guard let self = self else {
                return false
            }
            guard self.shouldHandleKeyEvent(event) else {
                return false
            }
            return self.handleKeyEvent(event)
        }
        window.onCopy = { [weak self] in
            self?.copySelection()
        }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self,
                  let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleIdentifier = application.bundleIdentifier,
                  bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }
            self.pasteTargetBundleIdentifier = bundleIdentifier
        }
    }

    required init?(coder: NSCoder) {
        fatalError("ManagerWindowController does not support NSCoder")
    }

    deinit {
        eventSubscription?.cancel()
        if let workspaceObserver = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
    }

    override func showWindow(_ sender: Any?) {
        capturePasteTarget()
        subscribeToHistoryChanges()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        reload()
    }

    func windowWillClose(_ notification: Notification) {
        reloadWorkItem?.cancel()
        reloadWorkItem = nil
        eventSubscription?.cancel()
        eventSubscription = nil
    }

    // MARK: - Loading

    func reload() {
        generation += 1
        let currentGeneration = generation
        setLoading(true)

        loadQueue.async { [weak self] in
            guard let self = self else {
                return
            }

            let result: Result<[ClipboardItem], AppError>
            do {
                result = .success(try self.history.allItems())
            } catch let error as AppError {
                result = .failure(error)
            } catch {
                result = .failure(.storageFailure(operation: "load_history"))
            }

            DispatchQueue.main.async {
                guard currentGeneration == self.generation else {
                    return
                }
                self.apply(result)
            }
        }
    }

    func reloadSynchronously() {
        generation += 1
        do {
            apply(.success(try history.allItems()))
        } catch let error as AppError {
            apply(.failure(error))
        } catch {
            apply(.failure(.storageFailure(operation: "load_history")))
        }
    }

    private func apply(_ result: Result<[ClipboardItem], AppError>) {
        switch result {
        case .success(let items):
            allItems = items
            loadError = nil
        case .failure(let error):
            allItems = []
            loadError = error
        }

        setLoading(false)
        updateApplicationOptions()
        refreshOrganization()
        applyFilterPreservingSelection()
        updateSidebarCounts()
        updateState()
        updateSelectionUI()
    }

    private func applyFilterPreservingSelection() {
        if let settings = settings {
            itemTable?.rowHeight = settings.current().compactRows
                ? AppMetrics.compactRowHeight
                : AppMetrics.listRowHeight
        }

        let previous = Set(selectedIDs)
        var base = ManagerFilter.items(allItems, in: category)
        if let collectionFilter = collectionFilter {
            base = base.filter { $0.collectionIDs.contains(collectionFilter) }
        }
        if let tagFilter = tagFilter {
            base = base.filter { $0.tagIDs.contains(tagFilter) }
        }
        let query = SearchQuery(
            text: searchField?.stringValue ?? "",
            filters: SearchFilters(
                dateRange: dateFilter,
                applicationIdentifiers: applicationFilter.map { [$0] } ?? []
            )
        )
        filteredItems = SearchMatcher.search(
            base,
            query: query,
            now: now(),
            limit: max(base.count, 1)
        )
        viewModels = PopupFormatting.viewModels(for: filteredItems, now: now())
        selectedIDs = filteredItems.filter { previous.contains($0.id) }.map { $0.id }

        if viewMode == .list, let table = itemTable {
            let indexes = filteredItems.enumerated().compactMap { index, item in
                selectedIDs.contains(item.id) ? index : nil
            }
            table.reloadData()
            table.selectRowIndexes(IndexSet(indexes), byExtendingSelection: false)
        } else if viewMode == .grid, let collection = collectionView {
            collection.reloadData()
            let paths = filteredItems.enumerated().compactMap { index, item in
                selectedIDs.contains(item.id) ? IndexPath(item: index, section: 0) : nil
            }
            collection.selectItems(at: Set(paths), scrollPosition: [])
        }

        updateSelectionUI()
        updateCountLabel()
        updateStatusForContent()
    }

    // MARK: - Test and action hooks

    var displayedItemCount: Int {
        filteredItems.count
    }

    var displayedItemIDs: [UUID] {
        filteredItems.map { $0.id }
    }

    var listRowHeight: CGFloat {
        itemTable?.rowHeight ?? 0
    }

    var displayedCategory: ManagerCategory {
        category
    }

    var currentViewMode: ManagerViewMode {
        viewMode
    }

    var statusMessage: String? {
        guard let label = statusLabel, !label.isHidden else {
            return nil
        }
        return label.stringValue
    }

    var selectionSummary: String {
        makeSelection().summary
    }

    func setSearchQuery(_ text: String) {
        searchField?.stringValue = text
        applyFilterPreservingSelection()
        updateState()
    }

    func selectDateFilter(_ range: SearchDateRange?) {
        dateFilter = range
        datePopUp?.selectItem(at: datePopUpIndex(for: range))
        applyFilterPreservingSelection()
        updateState()
    }

    func selectApplicationFilter(_ identifier: String?) {
        applicationFilter = identifier
        syncApplicationSelection()
        applyFilterPreservingSelection()
        updateState()
    }

    var availableApplicationIdentifiers: [String] {
        availableApplications.map { $0.identifier }
    }

    private func datePopUpIndex(for range: SearchDateRange?) -> Int {
        switch range {
        case .none:
            return 0
        case .lastHour:
            return 1
        case .lastDay:
            return 2
        case .lastWeek:
            return 3
        case .lastMonth:
            return 4
        case .custom:
            return 0
        }
    }

    private func updateApplicationOptions() {
        var titles: [String: String] = [:]
        for item in allItems {
            if let identifier = item.source.bundleIdentifier ?? item.source.applicationName {
                titles[identifier] = item.source.applicationName ?? identifier
            }
        }
        availableApplications = titles
            .map { (identifier: $0.key, title: $0.value) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        applicationPopUp?.removeAllItems()
        applicationPopUp?.addItem(withTitle: "All Apps")
        for application in availableApplications {
            applicationPopUp?.addItem(withTitle: application.title)
            applicationPopUp?.lastItem?.representedObject = application.identifier
        }

        if let filter = applicationFilter, !availableApplications.contains(where: { $0.identifier == filter }) {
            applicationFilter = nil
        }
        syncApplicationSelection()
    }

    private func syncApplicationSelection() {
        guard let popUp = applicationPopUp else {
            return
        }

        guard let filter = applicationFilter,
              let index = availableApplications.firstIndex(where: { $0.identifier == filter }) else {
            popUp.selectItem(at: 0)
            return
        }

        popUp.selectItem(at: index + 1)
    }

    private func scheduleSearch() {
        searchWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self else {
                return
            }
            self.applyFilterPreservingSelection()
            self.updateState()
        }
        searchWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: workItem)
    }

    @discardableResult
    func createCollection(named name: String) throws -> ClipboardCollection {
        guard let organization = organization else {
            throw AppError.featureUnavailable(feature: "collections")
        }
        let collection = try organization.createCollection(named: name)
        reloadSynchronously()
        return collection
    }

    func renameCollection(_ id: UUID, to name: String) throws {
        guard let organization = organization else {
            throw AppError.featureUnavailable(feature: "collections")
        }
        try organization.renameCollection(id, to: name)
        reloadSynchronously()
    }

    func deleteCollection(_ id: UUID) throws {
        guard let organization = organization else {
            throw AppError.featureUnavailable(feature: "collections")
        }
        try organization.deleteCollection(id)
        reloadSynchronously()
    }

    @discardableResult
    func createTag(named name: String) throws -> ClipboardTag {
        guard let organization = organization else {
            throw AppError.featureUnavailable(feature: "tags")
        }
        let tag = try organization.createTag(named: name)
        reloadSynchronously()
        return tag
    }

    func renameTag(_ id: UUID, to name: String) throws {
        guard let organization = organization else {
            throw AppError.featureUnavailable(feature: "tags")
        }
        try organization.renameTag(id, to: name)
        reloadSynchronously()
    }

    func deleteTag(_ id: UUID) throws {
        guard let organization = organization else {
            throw AppError.featureUnavailable(feature: "tags")
        }
        try organization.deleteTag(id)
        reloadSynchronously()
    }

    func toggleCollection(_ id: UUID) {
        let selection = makeSelection()
        guard let organization = organization, selection.canModify else {
            return
        }

        let ids = selection.items.map { $0.id }
        let allContain = selection.items.allSatisfy { $0.collectionIDs.contains(id) }

        do {
            if allContain {
                try organization.removeItems(ids, fromCollection: id)
            } else {
                try organization.addItems(ids, toCollection: id)
            }
            reloadSynchronously()
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "update_collection"))
        }
    }

    func toggleTag(_ id: UUID) {
        let selection = makeSelection()
        guard let organization = organization, selection.canModify else {
            return
        }

        let ids = selection.items.map { $0.id }
        let allContain = selection.items.allSatisfy { $0.tagIDs.contains(id) }

        do {
            if allContain {
                try organization.unassignTag(id, fromItems: ids)
            } else {
                try organization.assignTag(id, toItems: ids)
            }
            reloadSynchronously()
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "update_tag"))
        }
    }

    func setCategoryForSelection(_ categoryKey: String?) {
        let ids = makeSelection().items.map { $0.id }
        guard !ids.isEmpty else {
            return
        }

        do {
            try history.setCategory(categoryKey, for: ids)
            reloadSynchronously()
            let title = categoryKey.flatMap { SystemCategory(rawValue: $0)?.displayName } ?? "Uncategorized"
            showTransientStatus("Category set to \(title)")
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "set_category"))
        }
    }

    func selectCategory(_ category: ManagerCategory) {
        self.category = category
        collectionFilter = nil
        tagFilter = nil
        selectedIDs = []
        selectSidebarRow(.category(category))
        applyFilterPreservingSelection()
        rebuildTagChips()
        updateState()
        updateSelectionUI()
    }

    func selectCollection(_ collectionID: UUID?) {
        collectionFilter = collectionID
        tagFilter = nil
        category = .all
        selectedIDs = []

        if let collectionID = collectionID,
           let collection = collections.first(where: { $0.id == collectionID }) {
            selectSidebarRow(.collection(collection))
        } else {
            selectSidebarRow(.category(.all))
        }

        applyFilterPreservingSelection()
        rebuildTagChips()
        updateState()
        updateSelectionUI()
    }

    func selectTag(_ tagID: UUID?) {
        tagFilter = tagID
        collectionFilter = nil
        category = .all
        selectedIDs = []

        if let tagID = tagID, let tag = tags.first(where: { $0.id == tagID }) {
            selectSidebarRow(.tag(tag))
        } else {
            selectSidebarRow(.category(.all))
        }

        applyFilterPreservingSelection()
        rebuildTagChips()
        updateState()
        updateSelectionUI()
    }

    var availableCollections: [ClipboardCollection] {
        collections
    }

    var availableTags: [ClipboardTag] {
        tags
    }

    private func selectSidebarRow(_ row: ManagerSidebarRow) {
        guard let index = sidebarRows.firstIndex(of: row) else {
            return
        }
        sidebarTable?.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        if let sidebarTable = sidebarTable {
            updateRowSelectionAppearance(sidebarTable)
        }
    }

    func setViewMode(_ mode: ManagerViewMode) {
        guard viewMode != mode else {
            return
        }
        viewMode = mode
        segmentedControl?.selectedSegment = mode == .list ? 0 : 1
        listScrollView?.isHidden = mode != .list
        gridScrollView?.isHidden = mode != .grid
        applyFilterPreservingSelection()
    }

    func selectItems(at indexes: [Int]) {
        let valid = indexes.filter { $0 >= 0 && $0 < filteredItems.count }
        selectedIDs = valid.map { filteredItems[$0].id }

        if viewMode == .list, let table = itemTable {
            table.selectRowIndexes(IndexSet(valid), byExtendingSelection: false)
        } else if viewMode == .grid, let collection = collectionView {
            collection.selectItems(
                at: Set(valid.map { IndexPath(item: $0, section: 0) }),
                scrollPosition: []
            )
        }

        updateSelectionUI()
    }

    func selectedItems() -> [ClipboardItem] {
        makeSelection().items
    }

    func copySelection() {
        let selection = makeSelection()
        guard let item = selection.singleItem else {
            return
        }

        do {
            try writer.write(item)
            showTransientStatus("Copied to clipboard")
            logger.log(LogEvent(category: "manager", name: "item_copied"))
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.clipboardFailure(operation: "copy_item"))
        }
    }

    func togglePinForSelection() {
        let selection = makeSelection()
        guard selection.canModify else {
            return
        }

        let target = !selection.allPinned
        do {
            for item in selection.items {
                try history.setPinned(target, for: item.id)
            }
            reloadSynchronously()
            showTransientStatus(target ? "Pinned" : "Unpinned")
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "update_pin"))
        }
    }

    func deleteSelection(confirming: Bool = true) {
        let selection = makeSelection()
        guard selection.canModify else {
            return
        }

        let ids = selection.items.map { $0.id }

        if confirming {
            confirmDestructive(
                title: ids.count == 1 ? "Delete this item?" : "Delete \(ids.count) items?",
                message: "This removes the clipboards and their stored attachments.",
                confirmTitle: "Delete"
            ) { [weak self] confirmed in
                guard confirmed else {
                    return
                }
                self?.performDelete(ids: ids)
            }
        } else {
            performDelete(ids: ids)
        }
    }

    func clearHistory(confirming: Bool = true) {
        guard !allItems.isEmpty else {
            return
        }

        if confirming {
            confirmDestructive(
                title: "Clear all clipboard history?",
                message: "Every entry and stored attachment will be deleted. Pinned items are included.",
                confirmTitle: "Clear History"
            ) { [weak self] confirmed in
                guard confirmed else {
                    return
                }
                self?.performClear()
            }
        } else {
            performClear()
        }
    }

    private func performDelete(ids: [UUID]) {
        do {
            try history.remove(ids: ids)
            reloadSynchronously()
            showTransientStatus("Deleted \(ids.count) item\(ids.count == 1 ? "" : "s")")
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "delete_items"))
        }
    }

    private func performClear() {
        do {
            try history.clearAll()
            reloadSynchronously()
            showTransientStatus("History cleared")
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "clear_history"))
        }
    }

    private func confirmDestructive(
        title: String,
        message: String,
        confirmTitle: String,
        completion: @escaping (Bool) -> Void
    ) {
        guard let window = window else {
            completion(false)
            return
        }

        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: confirmTitle)
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn)
        }
    }

    // MARK: - Selection

    private func makeSelection() -> ManagerSelection {
        let items = selectedIDs.compactMap { id in
            filteredItems.first { $0.id == id }
        }
        return ManagerSelection(items: items)
    }

    private func updateSelectionUI() {
        let selection = makeSelection()
        copyButton?.isEnabled = selection.canCopy
        pinButton?.isEnabled = selection.canModify
        pinButton?.title = selection.pinActionTitle
        deleteButton?.isEnabled = selection.canModify
        clearButton?.isEnabled = !allItems.isEmpty
        detailCopyButton?.isEnabled = selection.canCopy
        detailPinButton?.isEnabled = selection.canModify
        detailDeleteButton?.isEnabled = selection.canModify
        pasteButton?.isEnabled = selection.singleItem != nil && pasteService != nil
        updateDetail(for: selection)
        updateFooter(for: selection)
        rebuildDetailTagChips(for: selection)
        updateCountLabel()
    }

    private func updateFooter(for selection: ManagerSelection) {
        footerSummaryLabel?.stringValue = selection.isEmpty ? "" : selectionSummary
        footerSummaryLabel?.isHidden = selection.isEmpty

        guard let item = selection.singleItem,
              let applicationName = item.source.applicationName,
              !applicationName.isEmpty else {
            footerSourceLabel?.isHidden = true
            footerSourceIcon?.isHidden = true
            return
        }

        footerSourceLabel?.stringValue = applicationName
        footerSourceLabel?.isHidden = false
        if let image = AppIcon.sourceAppImage(bundleIdentifier: item.source.bundleIdentifier) {
            footerSourceIcon?.configure(image: image, accessibleText: applicationName)
            footerSourceIcon?.isHidden = false
        } else {
            footerSourceIcon?.isHidden = true
        }
    }

    private func rebuildTagChips() {
        guard let stack = tagChipStack else {
            return
        }

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        for (index, tag) in tags.enumerated() {
            let chip = TagChipButton(
                title: tag.name,
                target: self,
                action: #selector(tagChipTapped(_:))
            )
            chip.identifier = NSUserInterfaceItemIdentifier(tag.id.uuidString)
            chip.setActive(tagFilter == tag.id)
            chip.setTint(Self.tagTint(at: index))
            stack.addArrangedSubview(chip)
        }

        let addChip = TagChipButton(
            title: "+",
            style: .add,
            target: self,
            action: #selector(newTagTapped)
        )
        addChip.setAccessibilityLabel("New tag")
        addChip.widthAnchor.constraint(equalToConstant: 24).isActive = true
        stack.addArrangedSubview(addChip)
    }

    private func rebuildDetailTagChips(for selection: ManagerSelection) {
        guard let stack = detailTagStack else {
            return
        }

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let assigned = Set(selection.singleItem?.tagIDs ?? [])
        for (index, tag) in tags.enumerated() {
            let chip = TagChipButton(
                title: tag.name,
                target: self,
                action: #selector(detailTagChipTapped(_:))
            )
            chip.identifier = NSUserInterfaceItemIdentifier(tag.id.uuidString)
            chip.setActive(assigned.contains(tag.id))
            chip.setTint(Self.tagTint(at: index))
            stack.addArrangedSubview(chip)
        }

        let addChip = TagChipButton(
            title: "+ New tag",
            style: .add,
            target: self,
            action: #selector(newTagTapped)
        )
        addChip.setAccessibilityLabel("New tag")
        stack.addArrangedSubview(addChip)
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

    @objc private func tagChipTapped(_ sender: TagChipButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else {
            return
        }
        selectTag(tagFilter == id ? nil : id)
    }

    @objc private func detailTagChipTapped(_ sender: TagChipButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else {
            return
        }
        toggleTag(id)
    }

    @objc private func clearSelectionTapped() {
        selectedIDs = []
        itemTable?.deselectAll(nil)
        collectionView?.deselectAll(nil)
        updateSelectionUI()
    }

    private func updateDetail(for selection: ManagerSelection) {
        guard let item = selection.singleItem else {
            currentDetailItemID = nil
            detailTextView?.string = ""
            detailTextScrollView?.isHidden = true
            detailImageView?.isHidden = true
            detailImageView?.image = nil
            detailMetaLabel?.stringValue = ""
            metadataLabel?.stringValue = ""
            notesEditor?.setText(nil)
            notesEditor?.isEditable = false
            shortcutControl?.setShortcut(nil)
            detailPlaceholderLabel?.stringValue = selection.isEmpty
                ? "Select an item to preview."
                : "\(selection.count) items selected."
            detailPlaceholderLabel?.isHidden = false
            return
        }

        currentDetailItemID = item.id
        detailPlaceholderLabel?.isHidden = true
        detailMetaLabel?.stringValue = PopupFormatting.subtitle(for: item, now: now())
        metadataLabel?.stringValue = metadataDescription(for: item)
        notesEditor?.isEditable = true
        notesEditor?.setText(item.notes)
        shortcutControl?.setShortcut(item.shortcut ?? itemShortcuts?.shortcut(for: item.id))

        if let colorInfo = colorInfo(for: item) {
            detailTextScrollView?.isHidden = true
            detailImageView?.image = ColorSwatchRenderer.image(
                for: colorInfo,
                size: NSSize(width: 120, height: 120)
            )
            detailImageView?.isHidden = false
            return
        }

        if item.primaryType == .image {
            detailTextScrollView?.isHidden = true
            thumbnailCache.image(for: item) { [weak self] id, image in
                guard let self = self, self.selectedIDs == [id] else {
                    return
                }
                self.detailImageView?.image = image
                self.detailImageView?.isHidden = image == nil
            }
            return
        }

        if item.primaryType == .file {
            detailImageView?.isHidden = true
            detailTextScrollView?.isHidden = false
            detailTextView?.textStorage?.setAttributedString(
                filePreviewText(for: item)
            )
            return
        }

        detailImageView?.isHidden = true
        detailTextScrollView?.isHidden = false
        if let attributed = attributedPreview(for: item) {
            detailTextView?.textStorage?.setAttributedString(attributed)
        } else {
            detailTextView?.string = item.previewText
                ?? PopupFormatting.placeholderTitle(for: item.primaryType)
        }
    }

    private func metadataDescription(for item: ClipboardItem) -> String {
        var parts: [String] = []
        if let type = item.primaryType {
            parts.append(type.displayName)
        }
        if item.isScreenshot {
            parts.append("Screenshot")
        }
        if let file = item.fileMetadata {
            if file.isDirectory {
                parts.append("Folder")
            } else if let fileExtension = file.fileExtension, !fileExtension.isEmpty {
                parts.append(fileExtension.uppercased())
            }
            if let byteCount = file.byteCount {
                parts.append(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file))
            }
        }
        if let width = item.imageWidth, let height = item.imageHeight {
            parts.append("\(width) × \(height)")
        }
        if !item.representations.isEmpty {
            parts.append("\(item.representations.count) representations")
        }
        if let note = item.notes, !note.isEmpty {
            parts.append("Has note")
        }
        if let shortcut = item.shortcut {
            parts.append(shortcut.displayString)
        }
        return parts.joined(separator: " · ")
    }

    private func filePreviewText(for item: ClipboardItem) -> NSAttributedString {
        var lines: [String] = []
        if let reference = item.representation(ofType: ClipboardTypeDetector.fileType)?.textValue,
           let url = URL(string: reference) {
            lines.append(url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent)
            if let file = item.fileMetadata {
                if file.isDirectory {
                    lines.append("Folder")
                } else if let fileExtension = file.fileExtension {
                    lines.append(fileExtension.uppercased())
                }
                if let byteCount = file.byteCount {
                    lines.append(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file))
                }
            }
            lines.append(url.path)
        } else {
            lines.append(item.previewText ?? "File")
        }
        let text = lines.joined(separator: "\n")
        let appearance: NSAppearance
        if #available(macOS 10.14, *) {
            appearance = detailTextView?.effectiveAppearance ?? NSApp.effectiveAppearance
        } else {
            appearance = NSAppearance.current
        }
        return NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: AppPalette.preferredText.resolved(for: appearance)
            ]
        )
    }

    private func attributedPreview(for item: ClipboardItem) -> NSAttributedString? {
        let documentType: NSAttributedString.DocumentType?
        let pasteboardType: String?
        switch item.primaryType {
        case .richText:
            documentType = .rtf
            pasteboardType = ClipboardTypeDetector.rtfType
        case .html:
            documentType = .html
            pasteboardType = ClipboardTypeDetector.htmlType
        default:
            documentType = nil
            pasteboardType = nil
        }

        guard let type = documentType,
              let pasteboardType = pasteboardType,
              let representation = item.representation(ofType: pasteboardType),
              let data = representationData(representation) else {
            return nil
        }

        return try? NSAttributedString(
            data: data,
            options: [.documentType: type],
            documentAttributes: nil
        )
    }

    private func representationData(_ representation: ClipboardRepresentation) -> Data? {
        switch representation.storageKind {
        case .inline, .reference:
            return representation.textValue?.data(using: .utf8)
        case .attachment:
            guard let path = representation.attachmentRelativePath else {
                return nil
            }
            return try? attachments.load(relativePath: path)
        }
    }

    private func scheduleNotesSave(_ notes: String?) {
        notesSaveWorkItem?.cancel()
        guard let itemID = currentDetailItemID else {
            return
        }
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self else {
                return
            }
            do {
                try self.history.setNotes(notes, for: itemID)
            } catch let error as AppError {
                self.showErrorStatus(error)
            } catch {
                self.showErrorStatus(.storageFailure(operation: "save_note"))
            }
        }
        notesSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: workItem)
    }

    private func applyShortcut(_ hotKey: HotKey?) {
        guard let item = makeSelection().singleItem else {
            return
        }
        do {
            try itemShortcuts?.validate(hotKey, for: item.id)
            try history.setShortcut(hotKey, for: item.id)
            itemShortcuts?.refresh()
            reloadSynchronously()
            showTransientStatus(hotKey == nil ? "Shortcut removed" : "Shortcut assigned")
        } catch HotKeyError.registrationConflict {
            shortcutControl?.setShortcut(item.shortcut)
            showTransientStatus("That shortcut is already in use")
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.storageFailure(operation: "save_shortcut"))
        }
    }

    private func updateCountLabel() {
        let count = filteredItems.count
        countLabel?.stringValue = count == 1 ? "1 item" : "\(count) items"
    }

    private func updateSidebarCounts() {
        sidebarTable?.reloadData()
        selectSidebarRow(currentSidebarRow())
    }

    private func currentSidebarRow() -> ManagerSidebarRow {
        if let collectionFilter = collectionFilter,
           let collection = collections.first(where: { $0.id == collectionFilter }) {
            return .collection(collection)
        }
        if let tagFilter = tagFilter,
           let tag = tags.first(where: { $0.id == tagFilter }) {
            return .tag(tag)
        }
        return .category(category)
    }

    private func refreshOrganization() {
        guard let organization = organization else {
            collections = []
            tags = []
            rebuildSidebarRows()
            return
        }

        do {
            collections = try organization.collections()
            tags = try organization.tags()
        } catch let error as AppError {
            collections = []
            tags = []
            showErrorStatus(error)
        } catch {
            collections = []
            tags = []
            showErrorStatus(.storageFailure(operation: "load_organization"))
        }

        rebuildSidebarRows()
        rebuildTagChips()
    }

    private func rebuildSidebarRows() {
        var rows: [ManagerSidebarRow] = ManagerCategory.allCases.map { .category($0) }
        if !collections.isEmpty {
            rows.append(.header("Collections"))
            rows.append(contentsOf: collections.map { .collection($0) })
        }
        if !tags.isEmpty {
            rows.append(.header("Tags"))
            rows.append(contentsOf: tags.map { .tag($0) })
        }
        sidebarRows = rows
    }

    private func updateState() {
        clearButton?.isEnabled = !allItems.isEmpty

        if isLoading {
            showStatus("Loading…")
        } else if loadError != nil {
            showStatus("Couldn't load clipboard history.\nTry again in a moment.")
        } else if filteredItems.isEmpty {
            showStatus(emptyMessage())
        } else {
            hideStatus()
        }

        updateSelectionUI()
    }

    private func emptyMessage() -> String {
        let hasSearch = !(searchField?.stringValue.trimmingCharacters(in: .whitespaces) ?? "").isEmpty
        if hasSearch || dateFilter != nil || applicationFilter != nil {
            return "No items match your search or filters."
        }
        if collectionFilter != nil {
            return "No items in this collection."
        }
        if tagFilter != nil {
            return "No items with this tag."
        }
        return category == .all
            ? "No clipboard history yet.\nCopy something and it will appear here."
            : "No items in \(category.title)."
    }

    private func updateStatusForContent() {
        guard !isLoading, loadError == nil else {
            return
        }
        if filteredItems.isEmpty {
            showStatus(emptyMessage())
        } else {
            hideStatus()
        }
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

    private func showTransientStatus(_ message: String) {
        showStatus(message)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self, !self.isLoading, self.loadError == nil else {
                return
            }
            self.updateStatusForContent()
        }
    }

    private func showErrorStatus(_ error: AppError) {
        showStatus(error.errorDescription ?? "Something went wrong.")
        logger.log(
            LogEvent(
                category: "manager",
                name: "action_failed",
                level: .error,
                values: ["operation": .identifier("manager_action")]
            )
        )
    }

    private func scheduleReload() {
        reloadWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.reload()
        }
        reloadWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
    }

    private func subscribeToHistoryChanges() {
        guard eventSubscription == nil, let events = events else {
            return
        }

        eventSubscription = events.subscribe { [weak self] event in
            guard event == .historyChanged, let self = self, self.window?.isVisible == true else {
                return
            }
            self.scheduleReload()
        }
    }

    // MARK: - Table data source

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === sidebarTable ? sidebarRows.count : filteredItems.count
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        guard tableView === sidebarTable, row >= 0, row < sidebarRows.count else {
            return true
        }
        if case .header = sidebarRows[row] {
            return false
        }
        return true
    }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        guard tableView === sidebarTable, row >= 0, row < sidebarRows.count else {
            return false
        }
        if case .header = sidebarRows[row] {
            return true
        }
        return false
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard tableView === sidebarTable, row >= 0, row < sidebarRows.count else {
            return tableView.rowHeight
        }
        if case .header = sidebarRows[row] {
            return AppMetrics.sidebarGroupRowHeight
        }
        return AppMetrics.sidebarRowHeight
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        guard tableView === sidebarTable || tableView === itemTable else {
            return nil
        }
        if tableView === sidebarTable {
            return HoverRowView()
        }
        let rowView = SourceRowView()
        rowView.onHoverChanged = { [weak rowView] hovered in
            guard let rowView = rowView else {
                return
            }
            findItemCell(in: rowView)?.setHovered(hovered)
        }
        return rowView
    }

    func tableView(
        _ tableView: NSTableView,
        pasteboardWriterForRow row: Int
    ) -> NSPasteboardWriting? {
        guard tableView === itemTable, row < filteredItems.count else {
            return nil
        }
        return ClipboardDragPayload.pasteboardItem(
            for: filteredItems[row],
            attachments: attachments
        )
    }

    func tableView(
        _ tableView: NSTableView,
        validateDrop info: NSDraggingInfo,
        proposedRow row: Int,
        proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
        guard tableView === itemTable, dropImporter != nil else {
            return []
        }
        return .copy
    }

    func tableView(
        _ tableView: NSTableView,
        acceptDrop info: NSDraggingInfo,
        row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        guard tableView === itemTable else {
            return false
        }
        return importDraggedItems(from: info)
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        pasteboardWriterForItemAt indexPath: IndexPath
    ) -> NSPasteboardWriting? {
        guard indexPath.item < filteredItems.count else {
            return nil
        }
        return ClipboardDragPayload.pasteboardItem(
            for: filteredItems[indexPath.item],
            attachments: attachments
        )
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        validateDrop draggingInfo: NSDraggingInfo,
        proposedIndexPath proposedDropIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
        dropOperation proposedDropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        dropImporter != nil ? .copy : []
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        acceptDrop draggingInfo: NSDraggingInfo,
        indexPath: IndexPath,
        dropOperation: NSCollectionView.DropOperation
    ) -> Bool {
        importDraggedItems(from: draggingInfo)
    }

    private func importDraggedItems(from info: NSDraggingInfo) -> Bool {
        guard let dropImporter = dropImporter else {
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
            if (try? dropImporter.record(snapshot: snapshot)) != nil {
                imported += 1
            }
        }
        guard imported > 0 else {
            return false
        }
        reloadSynchronously()
        showTransientStatus("Imported \(imported) item\(imported == 1 ? "" : "s")")
        return true
    }

    func tableView(
        _ tableView: NSTableView,
        viewFor tableColumn: NSTableColumn?,
        row: Int
    ) -> NSView? {
        if tableView === sidebarTable {
            guard row < sidebarRows.count else {
                return nil
            }

            let identifier = NSUserInterfaceItemIdentifier("SidebarCell")
            let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? ManagerSidebarCell
                ?? ManagerSidebarCell(identifier: identifier)

            switch sidebarRows[row] {
            case .category(let category):
                let count = ManagerFilter.counts(allItems)[category] ?? 0
                cell.configure(title: category.title, count: count, category: category)
            case .header(let title):
                cell.configure(title: title, count: nil, isHeader: true)
            case .collection(let collection):
                let count = allItems.reduce(into: 0) { result, item in
                    if item.collectionIDs.contains(collection.id) {
                        result += 1
                    }
                }
                cell.configure(
                    title: collection.name,
                    count: count,
                    symbolName: "folder",
                    tint: AppIcon.categoryTint(for: .files)
                )
            case .tag(let tag):
                let count = allItems.reduce(into: 0) { result, item in
                    if item.tagIDs.contains(tag.id) {
                        result += 1
                    }
                }
                cell.configure(
                    title: tag.name,
                    count: count,
                    symbolName: "tag",
                    tint: AppIcon.categoryTint(for: .pinned)
                )
            }
            cell.setRowSelected(tableView.selectedRowIndexes.contains(row))
            return cell
        }

        guard row < viewModels.count else {
            return nil
        }

        let identifier = NSUserInterfaceItemIdentifier("ManagerItemCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? ManagerItemCell
            ?? ManagerItemCell(identifier: identifier)
        let viewModel = viewModels[row]
        let itemID = viewModel.item.id
        cell.configure(
            with: viewModel,
            onCopy: { [weak self] in self?.copyItem(id: itemID) },
            onDelete: { [weak self] in self?.deleteItem(id: itemID) }
        )
        if viewModel.item.primaryType == .image {
            if let cached = thumbnailCache.cachedImage(for: itemID) {
                cell.setThumbnail(cached, for: itemID)
            } else {
                thumbnailCache.image(for: viewModel.item) { [weak cell] id, image in
                    guard let image = image else {
                        return
                    }
                    cell?.setThumbnail(image, for: id)
                }
            }
        }
        cell.setRowSelected(tableView.selectedRowIndexes.contains(row))
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = notification.object as? NSTableView else {
            return
        }

        if table === sidebarTable {
            let index = table.selectedRow
            guard index >= 0, index < sidebarRows.count else {
                return
            }

            switch sidebarRows[index] {
            case .header:
                return
            case .category(let newCategory):
                guard newCategory != category || collectionFilter != nil || tagFilter != nil else {
                    return
                }
                category = newCategory
                collectionFilter = nil
                tagFilter = nil
            case .collection(let collection):
                category = .all
                collectionFilter = collection.id
                tagFilter = nil
            case .tag(let tag):
                category = .all
                tagFilter = tag.id
                collectionFilter = nil
            }

            selectedIDs = []
            applyFilterPreservingSelection()
            updateState()
            updateRowSelectionAppearance(table)
            return
        }

        guard table === itemTable else {
            return
        }

        selectedIDs = table.selectedRowIndexes.compactMap { index in
            index < filteredItems.count ? filteredItems[index].id : nil
        }
        updateSelectionUI()
        updateRowSelectionAppearance(table)
    }

    private func updateRowSelectionAppearance(_ table: NSTableView) {
        for row in 0..<table.numberOfRows {
            guard let view = table.view(atColumn: 0, row: row, makeIfNecessary: false) else {
                continue
            }
            let selected = table.selectedRowIndexes.contains(row)
            (view as? SelectableRowCell)?.setRowSelected(selected)
        }
    }

    private func copyItem(id: UUID) {
        guard let item = allItems.first(where: { $0.id == id }) else {
            return
        }
        do {
            try writer.write(item)
            showTransientStatus("Copied to clipboard")
            logger.log(LogEvent(category: "manager", name: "item_copied"))
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.clipboardFailure(operation: "copy_item"))
        }
    }

    private func deleteItem(id: UUID) {
        guard let index = filteredItems.firstIndex(where: { $0.id == id }) else {
            return
        }
        selectItems(at: [index])
        deleteSelection(confirming: true)
    }

    func tableViewSelectionIsChanging(_ notification: Notification) {
        tableViewSelectionDidChange(notification)
    }

    // MARK: - Collection data source

    func collectionView(
        _ collectionView: NSCollectionView,
        numberOfItemsInSection section: Int
    ) -> Int {
        viewModels.count
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let item = collectionView.makeItem(
            withIdentifier: ManagerGridItem.reuseIdentifier,
            for: indexPath
        )
        if let gridItem = item as? ManagerGridItem, indexPath.item < viewModels.count {
            gridItem.configure(with: viewModels[indexPath.item], cache: thumbnailCache)
        }
        return item
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        didSelectItemsAt indexPaths: Set<IndexPath>
    ) {
        selectedIDs = collectionView.selectionIndexPaths.compactMap { path in
            path.item < filteredItems.count ? filteredItems[path.item].id : nil
        }
        updateSelectionUI()
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        didDeselectItemsAt indexPaths: Set<IndexPath>
    ) {
        selectedIDs = collectionView.selectionIndexPaths.compactMap { path in
            path.item < filteredItems.count ? filteredItems[path.item].id : nil
        }
        updateSelectionUI()
    }

    func handleKeyEvent(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           let characters = event.charactersIgnoringModifiers?.lowercased() {
            switch characters {
            case "c":
                guard makeSelection().canCopy else {
                    return false
                }
                copySelection()
                return true
            case "p":
                guard makeSelection().canModify else {
                    return false
                }
                togglePinForSelection()
                return true
            case "f":
                window?.makeFirstResponder(searchField)
                return true
            default:
                break
            }
        }

        if event.keyCode == 51 || event.keyCode == 117 {
            guard makeSelection().canModify else {
                return false
            }
            deleteSelection()
            return true
        }

        return false
    }

    func applyShortcuts(popup: HotKey, manager: HotKey) throws {
        guard let shortcuts = shortcuts else {
            throw AppError.featureUnavailable(feature: "shortcuts")
        }

        try shortcuts.updateShortcut(popup, for: .showPopup)
        try shortcuts.updateShortcut(manager, for: .showManager)
        showTransientStatus("Shortcuts updated")
    }

    @objc private func shortcutsTapped() {
        guard let shortcuts = shortcuts else {
            showErrorStatus(.featureUnavailable(feature: "shortcuts"))
            return
        }

        let popupRecorder = ShortcutRecorderButton(hotKey: shortcuts.currentHotKey(for: .showPopup))
        let managerRecorder = ShortcutRecorderButton(hotKey: shortcuts.currentHotKey(for: .showManager))

        guard let window = window else {
            return
        }

        let alert = NSAlert()
        alert.messageText = "Keyboard Shortcuts"
        alert.informativeText = "Click a shortcut, then press a new combination. Escape cancels recording."
        alert.alertStyle = .informational

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 76))

        let popupLabel = NSTextField(labelWithString: ShortcutAction.showPopup.title)
        popupLabel.frame = NSRect(x: 0, y: 46, width: 190, height: 20)
        popupRecorder.frame = NSRect(x: 196, y: 42, width: 160, height: 26)

        let managerLabel = NSTextField(labelWithString: ShortcutAction.showManager.title)
        managerLabel.frame = NSRect(x: 0, y: 10, width: 190, height: 20)
        managerRecorder.frame = NSRect(x: 196, y: 6, width: 160, height: 26)

        for view in [popupLabel, popupRecorder, managerLabel, managerRecorder] {
            container.addSubview(view)
        }

        alert.accessoryView = container
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Reset")

        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self else {
                return
            }

            switch response {
            case .alertFirstButtonReturn:
                self.performQuickAction {
                    try self.applyShortcuts(
                        popup: popupRecorder.hotKey,
                        manager: managerRecorder.hotKey
                    )
                }
            case .alertThirdButtonReturn:
                do {
                    try shortcuts.resetShortcuts()
                    self.showTransientStatus("Shortcuts reset")
                } catch let error as AppError {
                    self.showErrorStatus(error)
                } catch {
                    self.showErrorStatus(.featureUnavailable(feature: "shortcuts"))
                }
            default:
                break
            }
        }
    }

    func editTextForSelection(_ text: String) throws {
        guard let item = makeSelection().singleItem else {
            throw AppError.featureUnavailable(feature: "text_editing")
        }

        _ = try history.editText(text, for: item.id)
        reloadSynchronously()
        showTransientStatus("Item updated")
    }

    func copyAsPlainTextForSelection() throws {
        guard let quickActions = quickActions,
              let item = makeSelection().singleItem,
              let text = item.previewText else {
            throw AppError.featureUnavailable(feature: "copy_text")
        }

        try quickActions.copyPlainText(text)
        showTransientStatus("Copied as plain text")
    }

    func openLinkForSelection() throws {
        guard let quickActions = quickActions,
              let item = makeSelection().singleItem,
              let url = linkURL(for: item) else {
            throw AppError.featureUnavailable(feature: "open_link")
        }

        quickActions.openURL(url)
        showTransientStatus("Opened link")
    }

    func revealFileForSelection() throws {
        guard let quickActions = quickActions,
              let item = makeSelection().singleItem,
              let url = fileURL(for: item) else {
            throw AppError.featureUnavailable(feature: "reveal_file")
        }

        quickActions.revealFile(url)
        showTransientStatus("Revealed in Finder")
    }

    func copyImagePNGForSelection() throws {
        guard let quickActions = quickActions,
              let item = makeSelection().singleItem else {
            throw AppError.featureUnavailable(feature: "copy_image")
        }

        try quickActions.copyImageAsPNG(item)
        showTransientStatus("Copied image")
    }

    func copyColorForSelection(_ format: ColorCopyFormat) throws {
        guard let quickActions = quickActions,
              let item = makeSelection().singleItem,
              let info = colorInfo(for: item) else {
            throw AppError.featureUnavailable(feature: "copy_color")
        }

        try quickActions.copyColor(info, format: format)
        showTransientStatus("Copied color")
    }

    func applyHistorySettings(maximumItems: Int, days: Int) throws {
        guard let historySettings = historySettings else {
            throw AppError.featureUnavailable(feature: "settings")
        }

        try historySettings.updateSettings(
            HistorySettings(maximumItemCount: maximumItems, maximumAgeDays: days)
        )
        reloadSynchronously()
        showTransientStatus("History settings updated")
    }

    private func performQuickAction(_ action: () throws -> Void) {
        do {
            try action()
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.clipboardFailure(operation: "quick_action"))
        }
    }

    @objc private func editTextTapped() {
        guard let item = makeSelection().singleItem,
              let text = item.representations.first(where: {
                  $0.pasteboardType == ClipboardTypeDetector.textType && $0.storageKind == .inline
              })?.textValue else {
            return
        }

        promptForTextEditing(initialValue: text) { [weak self] newText in
            guard let self = self, let newText = newText, newText != text else {
                return
            }
            self.performQuickAction { try self.editTextForSelection(newText) }
        }
    }

    @objc private func copyPlainTextAction() {
        performQuickAction { try self.copyAsPlainTextForSelection() }
    }

    @objc private func openLinkAction() {
        performQuickAction { try self.openLinkForSelection() }
    }

    @objc private func revealFileAction() {
        performQuickAction { try self.revealFileForSelection() }
    }

    @objc private func copyImageAction() {
        performQuickAction { try self.copyImagePNGForSelection() }
    }

    @objc private func copyColorHexAction() {
        performQuickAction { try self.copyColorForSelection(.hex) }
    }

    @objc private func copyColorRGBAction() {
        performQuickAction { try self.copyColorForSelection(.rgb) }
    }

    @objc private func copyColorHSLAction() {
        performQuickAction { try self.copyColorForSelection(.hsl) }
    }

    @objc private func historySettingsTapped() {
        guard let historySettings = historySettings else {
            showErrorStatus(.featureUnavailable(feature: "settings"))
            return
        }

        promptForHistorySettings(current: historySettings.currentSettings()) { [weak self] limit, days in
            guard let self = self, let limit = limit, let days = days else {
                return
            }
            self.performQuickAction { try self.applyHistorySettings(maximumItems: limit, days: days) }
        }
    }

    private func promptForTextEditing(
        initialValue: String,
        completion: @escaping (String?) -> Void
    ) {
        guard let window = window else {
            completion(nil)
            return
        }

        let alert = NSAlert()
        alert.messageText = "Edit Text"
        alert.informativeText = "Changes replace the stored plain-text representation."
        alert.alertStyle = .informational

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 160))
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        let textView = NSTextView(frame: scrollView.bounds)
        textView.isEditable = true
        textView.isRichText = false
        textView.string = initialValue
        textView.font = NSFont.userFixedPitchFont(ofSize: 12)
        scrollView.documentView = textView
        alert.accessoryView = scrollView
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn ? textView.string : nil)
        }
    }

    private func promptForHistorySettings(
        current: HistorySettings,
        completion: @escaping (Int?, Int?) -> Void
    ) {
        guard let window = window else {
            completion(nil, nil)
            return
        }

        let alert = NSAlert()
        alert.messageText = "History Settings"
        alert.informativeText = "Limits apply to unpinned items. Pinned items are always kept."
        alert.alertStyle = .informational

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 60))

        let limitLabel = NSTextField(labelWithString: "Maximum items")
        limitLabel.frame = NSRect(x: 0, y: 32, width: 130, height: 20)
        let limitField = NSTextField(frame: NSRect(x: 140, y: 32, width: 120, height: 22))
        limitField.stringValue = "\(current.maximumItemCount)"

        let daysLabel = NSTextField(labelWithString: "Retention days")
        daysLabel.frame = NSRect(x: 0, y: 2, width: 130, height: 20)
        let daysField = NSTextField(frame: NSRect(x: 140, y: 2, width: 120, height: 22))
        daysField.stringValue = "\(current.maximumAgeDays)"

        for view in [limitLabel, limitField, daysLabel, daysField] {
            container.addSubview(view)
        }
        alert.accessoryView = container
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn,
                  let limit = Int(limitField.stringValue),
                  let days = Int(daysField.stringValue) else {
                completion(nil, nil)
                return
            }
            completion(limit, days)
        }
    }

    private func capturePasteTarget() {
        guard let application = NSWorkspace.shared.frontmostApplication,
              let bundleIdentifier = application.bundleIdentifier,
              bundleIdentifier != Bundle.main.bundleIdentifier else {
            return
        }
        pasteTargetBundleIdentifier = bundleIdentifier
    }

    func pasteSelection() {
        guard let item = makeSelection().singleItem else {
            return
        }

        guard let pasteService = pasteService else {
            showErrorStatus(.featureUnavailable(feature: "paste"))
            return
        }

        do {
            try pasteService.paste(
                item,
                targetBundleIdentifier: pasteTargetBundleIdentifier
            )
            showTransientStatus("Pasted into previous app")
        } catch let error as AppError {
            showErrorStatus(error)
        } catch {
            showErrorStatus(.clipboardFailure(operation: "paste_item"))
        }
    }

    @objc private func pasteTapped() {
        pasteSelection()
    }

    // MARK: - UI construction

    private func makeSplitViewController() -> NSSplitViewController {
        let split = NSSplitViewController()
        split.splitView.dividerStyle = .thin

        let sidebarController = NSViewController()
        sidebarController.view = makePanelHost(
            content: makeSidebar(),
            fill: AppPalette.panelSurface,
            corners: .left,
            insets: NSEdgeInsets(
                top: AppMetrics.panelInset,
                left: AppMetrics.panelInset,
                bottom: AppMetrics.panelInset,
                right: 0
            )
        )
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarController)
        sidebarItem.canCollapse = true
        sidebarItem.minimumThickness = AppMetrics.sidebarMinimumWidth
        sidebarItem.maximumThickness = AppMetrics.sidebarMaximumWidth
        split.addSplitViewItem(sidebarItem)

        let centerController = NSViewController()
        centerController.view = makePanelHost(
            content: makeCenter(),
            fill: AppPalette.panelSurface,
            corners: .right,
            insets: NSEdgeInsets(
                top: AppMetrics.panelInset,
                left: 0,
                bottom: AppMetrics.panelInset,
                right: AppMetrics.panelInset
            )
        )
        let centerItem = NSSplitViewItem(viewController: centerController)
        centerItem.minimumThickness = 420
        split.addSplitViewItem(centerItem)

        let detailController = NSViewController()
        detailController.view = makePanelHost(
            content: makeDetail(),
            fill: AppPalette.elevatedSurface,
            corners: .all,
            insets: NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12),
            stroke: AppPalette.separator
        )
        let detailItem = NSSplitViewItem(viewController: detailController)
        detailItem.canCollapse = true
        detailItem.minimumThickness = AppMetrics.detailMinimumWidth
        detailItem.maximumThickness = 420
        split.addSplitViewItem(detailItem)

        return split
    }

    private func makePanelHost(
        content: NSView,
        fill: AppPalette.Pair,
        corners: ThemedPanelCorners,
        insets: NSEdgeInsets,
        stroke: AppPalette.Pair? = nil
    ) -> NSView {
        let root = NSView()
        let panel = ThemedPanelView()
        panel.fill = fill
        panel.corners = corners
        panel.strokeColor = stroke
        panel.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(panel)
        panel.addSubview(content)

        NSLayoutConstraint.activate([
            panel.topAnchor.constraint(equalTo: root.topAnchor, constant: insets.top),
            panel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: insets.left),
            panel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -insets.right),
            panel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -insets.bottom),

            content.topAnchor.constraint(equalTo: panel.topAnchor),
            content.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: panel.bottomAnchor)
        ])

        return root
    }

    private func makeToolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: Self.toolbarIdentifier)
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        return toolbar
    }

    private func shouldHandleKeyEvent(_ event: NSEvent) -> Bool {
        guard let responder = window?.firstResponder else {
            return true
        }
        if responder is NSTextView {
            return false
        }
        return true
    }

    @objc private func toggleSidebarAction() {
        splitViewController?.toggleSidebar(nil)
    }

    // MARK: - NSToolbarDelegate

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.toggleSidebarIdentifier, .flexibleSpace]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.toggleSidebarIdentifier, .flexibleSpace]
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard itemIdentifier == Self.toggleSidebarIdentifier else {
            return nil
        }

        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = "Toggle Sidebar"
        item.paletteLabel = "Toggle Sidebar"
        item.toolTip = "Show or hide the sidebar"
        item.target = self
        item.action = #selector(toggleSidebarAction)

        if let image = AppIcon.symbol("sidebar.left", description: "Toggle Sidebar") {
            item.image = image
        } else {
            let button = NSButton(title: "Sidebar", target: self, action: #selector(toggleSidebarAction))
            button.bezelStyle = .texturedRounded
            item.view = button
        }
        return item
    }

    private func makeSidebar() -> NSView {
        let container = NSView()

        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = AppMetrics.sidebarRowHeight
        table.backgroundColor = .clear
        table.usesAlternatingRowBackgroundColors = false
        table.focusRingType = .none
        table.allowsEmptySelection = false
        table.delegate = self
        table.dataSource = self
        if #available(macOS 11.0, *) {
            table.style = .sourceList
        }
        table.setAccessibilityLabel("Library")
        table.setAccessibilityIdentifier("manager.sidebar")
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("sidebar")))
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let sidebarMenu = NSMenu()
        sidebarMenu.delegate = self
        table.menu = sidebarMenu
        sidebarContextMenu = sidebarMenu

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(
                equalTo: container.topAnchor,
                constant: AppMetrics.windowTopInset - 8
            ),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -AppSpacing.small)
        ])

        sidebarTable = table
        return container
    }

    private func makeCenter() -> NSView {
        let container = NSView()

        let segmented = NSSegmentedControl(
            labels: ["List", "Grid"],
            trackingMode: .selectOne,
            target: self,
            action: #selector(viewModeChanged)
        )
        segmented.selectedSegment = 0
        segmented.segmentStyle = .rounded
        segmented.controlSize = .small
        segmented.setAccessibilityLabel("View mode")
        segmented.setAccessibilityIdentifier("manager.viewMode")

        let countLabel = NSTextField(labelWithString: "0 items")
        countLabel.font = AppTypography.footnote
        countLabel.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)

        let searchField = NSSearchField()
        searchField.placeholderString = "Search clipboard history"
        searchField.setAccessibilityLabel("Search clipboard history")
        searchField.setAccessibilityIdentifier("manager.search")
        searchField.delegate = self
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = false
        self.searchField = searchField

        let datePopUp = NSPopUpButton()
        datePopUp.addItems(withTitles: ["Any time", "Last hour", "Last 24 hours", "Last 7 days", "Last 30 days"])
        datePopUp.controlSize = .small
        datePopUp.bezelStyle = .rounded
        datePopUp.target = self
        datePopUp.action = #selector(dateFilterChanged)
        datePopUp.setAccessibilityLabel("Date filter")
        datePopUp.setAccessibilityIdentifier("manager.dateFilter")
        self.datePopUp = datePopUp

        let applicationPopUp = NSPopUpButton()
        applicationPopUp.addItem(withTitle: "All Apps")
        applicationPopUp.controlSize = .small
        applicationPopUp.bezelStyle = .rounded
        applicationPopUp.target = self
        applicationPopUp.action = #selector(applicationFilterChanged)
        applicationPopUp.setAccessibilityLabel("Application filter")
        applicationPopUp.setAccessibilityIdentifier("manager.appFilter")
        self.applicationPopUp = applicationPopUp

        let tagStack = NSStackView()
        tagStack.orientation = .horizontal
        tagStack.spacing = 8
        tagStack.alignment = .centerY
        tagStack.setAccessibilityIdentifier("manager.tags")
        tagStack.setAccessibilityLabel("Tags")
        tagChipStack = tagStack

        let addTagButton = TagChipButton(
            title: "+",
            style: .add,
            target: self,
            action: #selector(newTagTapped)
        )
        addTagButton.setAccessibilityLabel("New tag")
        addTagButton.setTint(AppPalette.tagBlue)

        let header = NSView()
        for view in [segmented, tagStack, addTagButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
        }

        NSLayoutConstraint.activate([
            segmented.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16),
            segmented.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            tagStack.leadingAnchor.constraint(equalTo: segmented.trailingAnchor, constant: 16),
            tagStack.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            tagStack.trailingAnchor.constraint(lessThanOrEqualTo: addTagButton.leadingAnchor, constant: -8),

            addTagButton.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            addTagButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            addTagButton.widthAnchor.constraint(equalToConstant: 26),
            addTagButton.heightAnchor.constraint(equalToConstant: 24)
        ])

        let contextMenu = NSMenu()
        contextMenu.delegate = self

        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = AppMetrics.listRowHeight
        table.menu = contextMenu
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.usesAlternatingRowBackgroundColors = false
        table.allowsMultipleSelection = true
        table.allowsEmptySelection = true
        table.focusRingType = .none
        table.selectionHighlightStyle = .none
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(copyTapped)
        if #available(macOS 11.0, *) {
            table.style = .plain
        }
        table.setAccessibilityLabel("Clipboard history")
        table.setAccessibilityIdentifier("manager.list")
        table.registerForDraggedTypes([.fileURL, .png, .tiff, .string])
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)

        let listScroll = NSScrollView()
        listScroll.documentView = table
        listScroll.hasVerticalScroller = true
        listScroll.drawsBackground = false
        listScroll.borderType = .noBorder
        listScroll.scrollerStyle = .overlay

        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(
            width: AppMetrics.gridItemWidth,
            height: AppMetrics.gridItemHeight
        )
        layout.minimumInteritemSpacing = AppSpacing.small
        layout.minimumLineSpacing = AppSpacing.small
        layout.sectionInset = NSEdgeInsets(
            top: AppSpacing.medium,
            left: AppSpacing.large,
            bottom: AppSpacing.medium,
            right: AppSpacing.large
        )

        let collection = NSCollectionView()
        collection.collectionViewLayout = layout
        collection.dataSource = self
        collection.delegate = self
        collection.isSelectable = true
        collection.allowsMultipleSelection = true
        collection.allowsEmptySelection = true
        collection.backgroundColors = [.clear]
        collection.menu = contextMenu
        collection.register(
            ManagerGridItem.self,
            forItemWithIdentifier: ManagerGridItem.reuseIdentifier
        )
        collection.setAccessibilityLabel("Clipboard history grid")
        collection.setAccessibilityIdentifier("manager.grid")
        collection.registerForDraggedTypes([.fileURL, .png, .tiff, .string])

        let gridScroll = NSScrollView()
        gridScroll.documentView = collection
        gridScroll.hasVerticalScroller = true
        gridScroll.drawsBackground = false
        gridScroll.borderType = .noBorder
        gridScroll.isHidden = true

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.alignment = .center
        statusLabel.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)
        statusLabel.font = AppTypography.callout
        statusLabel.maximumNumberOfLines = 2
        statusLabel.isHidden = true
        statusLabel.setAccessibilityLabel("Status")
        statusLabel.setAccessibilityIdentifier("manager.status")

        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isHidden = true

        let footer = makeFooter()

        for view in [header, listScroll, gridScroll, footer, statusLabel, spinner] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }

        for view in [countLabel, searchField, datePopUp, applicationPopUp] {
            view.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(view)
        }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: container.topAnchor),
            header.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: AppMetrics.headerHeight),

            footer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),

            listScroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            listScroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            listScroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            listScroll.bottomAnchor.constraint(equalTo: footer.topAnchor),

            gridScroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            gridScroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            gridScroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            gridScroll.bottomAnchor.constraint(equalTo: footer.topAnchor),

            countLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 16),
            countLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            searchField.leadingAnchor.constraint(equalTo: countLabel.trailingAnchor, constant: 12),
            searchField.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            searchField.widthAnchor.constraint(equalToConstant: 200),
            searchField.heightAnchor.constraint(equalToConstant: 26),

            datePopUp.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 8),
            datePopUp.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            datePopUp.widthAnchor.constraint(equalToConstant: 110),

            applicationPopUp.leadingAnchor.constraint(equalTo: datePopUp.trailingAnchor, constant: 8),
            applicationPopUp.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            applicationPopUp.widthAnchor.constraint(equalToConstant: 130),
            applicationPopUp.trailingAnchor.constraint(
                lessThanOrEqualTo: footer.trailingAnchor,
                constant: -100
            ),

            statusLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -24),

            spinner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            spinner.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -8)
        ])

        itemTable = table
        collectionView = collection
        listScrollView = listScroll
        gridScrollView = gridScroll
        self.statusLabel = statusLabel
        self.spinner = spinner
        self.countLabel = countLabel
        segmentedControl = segmented

        rebuildTagChips()
        return container
    }

    private func makeFooter() -> NSView {
        let footer = NSView()
        footer.setAccessibilityIdentifier("manager.footer")

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        let shortcutsButton = IconActionButton(
            symbolName: "keyboard",
            fallbackTitle: "Keys",
            accessibilityLabel: "Keyboard shortcuts",
            target: self,
            action: #selector(shortcutsTapped)
        )
        let addButton = IconActionButton(
            symbolName: "plus",
            fallbackTitle: "+",
            accessibilityLabel: "New tag",
            target: self,
            action: #selector(newTagTapped)
        )
        let sidebarButton = IconActionButton(
            symbolName: "sidebar.left",
            fallbackTitle: "Sidebar",
            accessibilityLabel: "Toggle sidebar",
            target: self,
            action: #selector(toggleSidebarAction)
        )

        for view in [separator, shortcutsButton, addButton, sidebarButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(view)
        }

        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: footer.topAnchor),
            separator.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: footer.trailingAnchor),

            sidebarButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -14),
            sidebarButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            sidebarButton.widthAnchor.constraint(equalToConstant: 24),
            sidebarButton.heightAnchor.constraint(equalToConstant: 24),
            addButton.trailingAnchor.constraint(equalTo: sidebarButton.leadingAnchor, constant: -6),
            addButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            addButton.widthAnchor.constraint(equalToConstant: 24),
            addButton.heightAnchor.constraint(equalToConstant: 24),
            shortcutsButton.trailingAnchor.constraint(equalTo: addButton.leadingAnchor, constant: -6),
            shortcutsButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            shortcutsButton.widthAnchor.constraint(equalToConstant: 24),
            shortcutsButton.heightAnchor.constraint(equalToConstant: 24)
        ])

        return footer
    }

    private func makeDetail() -> NSView {
        let container = NSView()

        let title = NSTextField(labelWithString: "Preview")
        title.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        title.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)
        detailTitleLabel = title
        title.setAccessibilityIdentifier("manager.detailTitle")

        let meta = NSTextField(labelWithString: "")
        meta.font = AppTypography.footnote
        meta.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)
        meta.lineBreakMode = .byTruncatingTail
        detailMetaLabel = meta

        let contentCard = ThemedPanelView()
        contentCard.fill = AppPalette.insetSurface
        contentCard.corners = .all
        contentCard.cornerRadius = 12
        contentCard.strokeColor = AppPalette.separator

        let (textScroll, textView) = NativeViewFactory.detailTextView()
        textScroll.isHidden = true
        detailTextScrollView = textScroll
        detailTextView = textView
        textView.setAccessibilityLabel("Preview")
        textView.setAccessibilityIdentifier("manager.preview")

        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyDown
        imageView.isHidden = true
        detailImageView = imageView
        imageView.setAccessibilityLabel("Preview image")
        imageView.setAccessibilityIdentifier("manager.previewImage")

        let placeholder = NSTextField(wrappingLabelWithString: "Select an item to preview.")
        placeholder.font = AppTypography.callout
        placeholder.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)
        placeholder.alignment = .center
        detailPlaceholderLabel = placeholder

        let previewCopy = IconActionButton(
            symbolName: "doc.on.doc",
            fallbackTitle: "Copy",
            accessibilityLabel: "Copy selected item",
            target: self,
            action: #selector(copyTapped)
        )
        previewCopy.setAccessibilityIdentifier("manager.previewCopy")
        detailCopyButton = previewCopy

        let copyButton = IconActionButton(
            symbolName: "doc.on.doc",
            fallbackTitle: "Copy",
            accessibilityLabel: "Copy selected item",
            target: self,
            action: #selector(copyTapped)
        )
        copyButton.setAccessibilityIdentifier("manager.copy")
        self.copyButton = copyButton

        let pinButton = IconActionButton(
            symbolName: "pin",
            fallbackTitle: "Pin",
            accessibilityLabel: "Pin selected item",
            target: self,
            action: #selector(pinTapped)
        )
        pinButton.setAccessibilityIdentifier("manager.pin")
        self.pinButton = pinButton
        detailPinButton = pinButton

        let deleteButton = IconActionButton(
            symbolName: "trash",
            fallbackTitle: "Del",
            accessibilityLabel: "Delete selected item",
            tint: AppPalette.destructive,
            target: self,
            action: #selector(deleteTapped)
        )
        deleteButton.setAccessibilityIdentifier("manager.delete")
        self.deleteButton = deleteButton
        detailDeleteButton = deleteButton

        let clearButton = IconActionButton(
            symbolName: "trash.slash",
            fallbackTitle: "Clear",
            accessibilityLabel: "Clear clipboard history",
            tint: AppPalette.destructive,
            target: self,
            action: #selector(clearTapped)
        )
        clearButton.setAccessibilityIdentifier("manager.clear")
        self.clearButton = clearButton

        let organizeButton = NSPopUpButton(frame: .zero, pullsDown: true)
        organizeButton.addItem(withTitle: "⋯")
        organizeButton.setAccessibilityLabel("Organize")
        organizeButton.setAccessibilityIdentifier("manager.organize")
        organizeButton.controlSize = .small
        organizeButton.isBordered = false
        organizeButton.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        let newCollectionItem = NSMenuItem(
            title: "New Collection…",
            action: #selector(newCollectionTapped),
            keyEquivalent: ""
        )
        newCollectionItem.target = self
        organizeButton.menu?.addItem(newCollectionItem)
        let newTagItem = NSMenuItem(
            title: "New Tag…",
            action: #selector(newTagTapped),
            keyEquivalent: ""
        )
        newTagItem.target = self
        organizeButton.menu?.addItem(newTagItem)
        let settingsItem = NSMenuItem(
            title: "History Settings…",
            action: #selector(historySettingsTapped),
            keyEquivalent: ""
        )
        settingsItem.target = self
        organizeButton.menu?.addItem(settingsItem)
        let shortcutsItem = NSMenuItem(
            title: "Keyboard Shortcuts…",
            action: #selector(shortcutsTapped),
            keyEquivalent: ""
        )
        shortcutsItem.target = self
        organizeButton.menu?.addItem(shortcutsItem)

        let actionRow = NSStackView(
            views: [copyButton, pinButton, deleteButton, organizeButton, clearButton]
        )
        actionRow.orientation = .horizontal
        actionRow.spacing = 8
        actionRow.alignment = .centerY

        let tagStack = NSStackView()
        tagStack.orientation = .horizontal
        tagStack.spacing = 6
        tagStack.alignment = .centerY
        tagStack.setAccessibilityIdentifier("manager.detailTags")
        tagStack.setAccessibilityLabel("Item tags")
        detailTagStack = tagStack

        let notesLabel = NSTextField(labelWithString: "Notes")
        notesLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        notesLabel.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)

        let notes = NotesEditorView()
        notes.setAccessibilityIdentifier("manager.notes")
        notes.onChange = { [weak self] text in
            self?.scheduleNotesSave(text)
        }
        notesEditor = notes

        let shortcut = ItemShortcutControlView()
        shortcut.setAccessibilityIdentifier("manager.shortcut")
        shortcut.onChange = { [weak self] hotKey in
            self?.applyShortcut(hotKey)
        }
        shortcutControl = shortcut

        let metadata = NSTextField(labelWithString: "")
        metadata.font = AppTypography.footnote
        metadata.textColor = AppPalette.secondaryText.resolved(for: container.effectiveAppearance)
        metadata.lineBreakMode = .byTruncatingTail
        metadata.maximumNumberOfLines = 2
        metadata.setAccessibilityIdentifier("manager.metadata")
        metadataLabel = metadata

        let paste = PrimaryPasteButton()
        paste.title = "Click to paste"
        paste.attributedTitle = NSAttributedString(
            string: "Click to paste",
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
        )
        paste.target = self
        paste.action = #selector(pasteTapped)
        paste.setAccessibilityIdentifier("manager.paste")
        pasteButton = paste

        for view in [title, meta, contentCard, metadata, notesLabel, notes, tagStack, shortcut, actionRow, paste] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        for view in [textScroll, imageView, previewCopy, placeholder] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentCard.addSubview(view)
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            title.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            title.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),

            meta.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 3),
            meta.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            meta.trailingAnchor.constraint(equalTo: title.trailingAnchor),

            contentCard.topAnchor.constraint(equalTo: meta.bottomAnchor, constant: 10),
            contentCard.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            contentCard.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            contentCard.bottomAnchor.constraint(equalTo: metadata.topAnchor, constant: -10),
            contentCard.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),

            metadata.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            metadata.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            metadata.bottomAnchor.constraint(equalTo: notesLabel.topAnchor, constant: -10),

            notesLabel.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            notesLabel.bottomAnchor.constraint(equalTo: notes.topAnchor, constant: -4),
            notes.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            notes.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            notes.heightAnchor.constraint(equalToConstant: 64),
            notes.bottomAnchor.constraint(equalTo: tagStack.topAnchor, constant: -10),

            textScroll.topAnchor.constraint(equalTo: contentCard.topAnchor, constant: 12),
            textScroll.leadingAnchor.constraint(equalTo: contentCard.leadingAnchor, constant: 12),
            textScroll.trailingAnchor.constraint(equalTo: contentCard.trailingAnchor, constant: -12),
            textScroll.bottomAnchor.constraint(equalTo: contentCard.bottomAnchor, constant: -34),

            imageView.topAnchor.constraint(equalTo: contentCard.topAnchor, constant: 12),
            imageView.leadingAnchor.constraint(equalTo: contentCard.leadingAnchor, constant: 12),
            imageView.trailingAnchor.constraint(equalTo: contentCard.trailingAnchor, constant: -12),
            imageView.heightAnchor.constraint(equalToConstant: AppMetrics.previewImageHeight),

            previewCopy.trailingAnchor.constraint(equalTo: contentCard.trailingAnchor, constant: -8),
            previewCopy.bottomAnchor.constraint(equalTo: contentCard.bottomAnchor, constant: -8),
            previewCopy.widthAnchor.constraint(equalToConstant: 22),
            previewCopy.heightAnchor.constraint(equalToConstant: 22),

            placeholder.centerXAnchor.constraint(equalTo: contentCard.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: contentCard.centerYAnchor),
            placeholder.leadingAnchor.constraint(greaterThanOrEqualTo: contentCard.leadingAnchor, constant: 16),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: contentCard.trailingAnchor, constant: -16),

            tagStack.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            tagStack.trailingAnchor.constraint(lessThanOrEqualTo: title.trailingAnchor),
            tagStack.bottomAnchor.constraint(equalTo: shortcut.topAnchor, constant: -8),
            tagStack.heightAnchor.constraint(equalToConstant: AppMetrics.tagChipHeight),

            shortcut.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            shortcut.trailingAnchor.constraint(lessThanOrEqualTo: title.trailingAnchor),
            shortcut.bottomAnchor.constraint(equalTo: actionRow.topAnchor, constant: -8),
            shortcut.heightAnchor.constraint(equalToConstant: 24),

            actionRow.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            actionRow.bottomAnchor.constraint(equalTo: paste.topAnchor, constant: -12),
            actionRow.heightAnchor.constraint(equalToConstant: 24),

            paste.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            paste.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            paste.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16),
            paste.heightAnchor.constraint(equalToConstant: AppMetrics.pasteButtonHeight)
        ])

        return container
    }

    private func makeActionButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = AppTypography.subheadline
        return button
    }

    @objc private func dateFilterChanged() {
        let index = datePopUp?.indexOfSelectedItem ?? 0
        switch index {
        case 1:
            dateFilter = .lastHour
        case 2:
            dateFilter = .lastDay
        case 3:
            dateFilter = .lastWeek
        case 4:
            dateFilter = .lastMonth
        default:
            dateFilter = nil
        }
        applyFilterPreservingSelection()
        updateState()
    }

    @objc private func applicationFilterChanged() {
        applicationFilter = applicationPopUp?.selectedItem?.representedObject as? String
        applyFilterPreservingSelection()
        updateState()
    }

    func selectedColorInfo() -> ColorInfo? {
        guard let item = makeSelection().singleItem else {
            return nil
        }
        return colorInfo(for: item)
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

    private func linkURL(for item: ClipboardItem) -> URL? {
        let candidates = [
            item.previewText,
            item.representations.first(where: { $0.pasteboardType == ClipboardTypeDetector.urlType })?.textValue
        ]

        for candidate in candidates {
            if let text = candidate, let url = URL(string: text), url.scheme != nil {
                return url
            }
        }
        return nil
    }

    private func fileURL(for item: ClipboardItem) -> URL? {
        guard let text = item.representations.first(where: {
            $0.pasteboardType == ClipboardTypeDetector.fileType
        })?.textValue, let url = URL(string: text), url.isFileURL else {
            return nil
        }
        return url
    }

    private func makeEditTextMenuItem() -> NSMenuItem? {
        guard let item = makeSelection().singleItem,
              item.primaryType == .text,
              item.representations.contains(where: {
                  $0.pasteboardType == ClipboardTypeDetector.textType && $0.storageKind == .inline
              }) else {
            return nil
        }

        let menuItem = NSMenuItem(
            title: "Edit Text…",
            action: #selector(editTextTapped),
            keyEquivalent: ""
        )
        menuItem.target = self
        return menuItem
    }

    private func makeQuickActionsMenuItem() -> NSMenuItem? {
        guard quickActions != nil, let item = makeSelection().singleItem else {
            return nil
        }

        let submenu = NSMenu()
        var hasActions = false

        if let text = item.previewText, !text.isEmpty {
            let menuItem = NSMenuItem(
                title: "Copy as Plain Text",
                action: #selector(copyPlainTextAction),
                keyEquivalent: ""
            )
            menuItem.target = self
            submenu.addItem(menuItem)
            hasActions = true
        }

        if linkURL(for: item) != nil {
            let menuItem = NSMenuItem(title: "Open Link", action: #selector(openLinkAction), keyEquivalent: "")
            menuItem.target = self
            submenu.addItem(menuItem)
            hasActions = true
        }

        if fileURL(for: item) != nil {
            let menuItem = NSMenuItem(
                title: "Reveal in Finder",
                action: #selector(revealFileAction),
                keyEquivalent: ""
            )
            menuItem.target = self
            submenu.addItem(menuItem)
            hasActions = true
        }

        if item.primaryType == .image {
            let menuItem = NSMenuItem(
                title: "Copy Image as PNG",
                action: #selector(copyImageAction),
                keyEquivalent: ""
            )
            menuItem.target = self
            submenu.addItem(menuItem)
            hasActions = true
        }

        if colorInfo(for: item) != nil {
            if hasActions {
                submenu.addItem(.separator())
            }
            for (title, selector) in [
                ("Copy Color as Hex", #selector(copyColorHexAction)),
                ("Copy Color as RGB", #selector(copyColorRGBAction)),
                ("Copy Color as HSL", #selector(copyColorHSLAction))
            ] {
                let menuItem = NSMenuItem(title: title, action: selector, keyEquivalent: "")
                menuItem.target = self
                submenu.addItem(menuItem)
            }
            hasActions = true
        }

        guard hasActions else {
            return nil
        }

        let root = NSMenuItem(title: "Quick Actions", action: nil, keyEquivalent: "")
        root.submenu = submenu
        return root
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === sidebarContextMenu {
            buildSidebarContextMenu(menu)
            return
        }

        selectItemUnderPointer()
        menu.removeAllItems()

        let selection = makeSelection()

        let copyItem = NSMenuItem(title: "Copy", action: #selector(copyTapped), keyEquivalent: "")
        copyItem.target = self
        copyItem.isEnabled = selection.canCopy
        menu.addItem(copyItem)

        let pasteItem = NSMenuItem(
            title: "Paste into Previous App",
            action: #selector(pasteTapped),
            keyEquivalent: ""
        )
        pasteItem.target = self
        pasteItem.isEnabled = selection.canCopy && pasteService != nil
        menu.addItem(pasteItem)

        let pinItem = NSMenuItem(title: selection.pinActionTitle, action: #selector(pinTapped), keyEquivalent: "")
        pinItem.target = self
        pinItem.isEnabled = selection.canModify
        menu.addItem(pinItem)

        let deleteItem = NSMenuItem(title: "Delete", action: #selector(deleteTapped), keyEquivalent: "")
        deleteItem.target = self
        deleteItem.isEnabled = selection.canModify
        menu.addItem(deleteItem)

        menu.addItem(.separator())

        let categoryItem = NSMenuItem(title: "Set Category", action: nil, keyEquivalent: "")
        categoryItem.isEnabled = selection.canModify
        let categoryMenu = NSMenu()
        for category in SystemCategory.allCases {
            let item = NSMenuItem(
                title: category.displayName,
                action: #selector(categoryChosen(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = category.rawValue
            categoryMenu.addItem(item)
        }
        categoryMenu.addItem(.separator())
        let uncategorized = NSMenuItem(
            title: "Uncategorized",
            action: #selector(categoryChosen(_:)),
            keyEquivalent: ""
        )
        uncategorized.target = self
        uncategorized.representedObject = ""
        categoryMenu.addItem(uncategorized)
        categoryItem.submenu = categoryMenu
        menu.addItem(categoryItem)

        if let editItem = makeEditTextMenuItem() {
            menu.addItem(editItem)
        }

        if let quickActionsItem = makeQuickActionsMenuItem() {
            menu.addItem(quickActionsItem)
        }

        menu.addItem(makeCollectionsMenuItem())
        menu.addItem(makeTagsMenuItem())

        menu.addItem(.separator())

        let clearItem = NSMenuItem(title: "Clear History…", action: #selector(clearTapped), keyEquivalent: "")
        clearItem.target = self
        clearItem.isEnabled = !allItems.isEmpty
        menu.addItem(clearItem)
    }

    private func selectItemUnderPointer() {
        guard let window = window else {
            return
        }

        let location = window.mouseLocationOutsideOfEventStream

        if viewMode == .list, let table = itemTable {
            let point = table.convert(location, from: nil)
            let row = table.row(at: point)
            if row >= 0 {
                table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
        } else if let collection = collectionView {
            let point = collection.convert(location, from: nil)
            if let indexPath = collection.indexPathForItem(at: point) {
                collection.selectItems(at: [indexPath], scrollPosition: [])
            }
        }
    }

    private func makeCollectionsMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Add to Collection", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        let selection = makeSelection()

        for collection in collections {
            let item = NSMenuItem(
                title: collection.name,
                action: #selector(collectionMenuAction(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = collection.id.uuidString
            let allContain = !selection.items.isEmpty && selection.items.allSatisfy {
                $0.collectionIDs.contains(collection.id)
            }
            item.state = allContain ? .on : .off
            submenu.addItem(item)
        }

        if !collections.isEmpty {
            submenu.addItem(.separator())
        }

        let createItem = NSMenuItem(
            title: "New Collection…",
            action: #selector(newCollectionTapped),
            keyEquivalent: ""
        )
        createItem.target = self
        submenu.addItem(createItem)

        root.submenu = submenu
        root.isEnabled = selection.canModify
        return root
    }

    private func makeTagsMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Tags", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        let selection = makeSelection()

        for tag in tags {
            let item = NSMenuItem(
                title: tag.name,
                action: #selector(tagMenuAction(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = tag.id.uuidString
            let allContain = !selection.items.isEmpty && selection.items.allSatisfy {
                $0.tagIDs.contains(tag.id)
            }
            item.state = allContain ? .on : .off
            submenu.addItem(item)
        }

        if !tags.isEmpty {
            submenu.addItem(.separator())
        }

        let createItem = NSMenuItem(
            title: "New Tag…",
            action: #selector(newTagTapped),
            keyEquivalent: ""
        )
        createItem.target = self
        submenu.addItem(createItem)

        root.submenu = submenu
        root.isEnabled = selection.canModify
        return root
    }

    private func buildSidebarContextMenu(_ menu: NSMenu) {
        updateContextSidebarRow()
        menu.removeAllItems()

        switch contextSidebarRow {
        case .collection, .tag:
            let renameItem = NSMenuItem(
                title: "Rename…",
                action: #selector(renameSidebarItemTapped),
                keyEquivalent: ""
            )
            renameItem.target = self
            menu.addItem(renameItem)

            let deleteItem = NSMenuItem(
                title: "Delete…",
                action: #selector(deleteSidebarItemTapped),
                keyEquivalent: ""
            )
            deleteItem.target = self
            menu.addItem(deleteItem)
        default:
            break
        }
    }

    private func updateContextSidebarRow() {
        guard let table = sidebarTable, let window = window else {
            contextSidebarRow = nil
            return
        }

        let point = table.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let row = table.row(at: point)
        contextSidebarRow = row >= 0 && row < sidebarRows.count ? sidebarRows[row] : nil
    }

    @objc private func collectionMenuAction(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let identifier = UUID(uuidString: rawValue) else {
            return
        }
        toggleCollection(identifier)
    }

    @objc private func tagMenuAction(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let identifier = UUID(uuidString: rawValue) else {
            return
        }
        toggleTag(identifier)
    }

    @objc private func newCollectionTapped() {
        promptForName(title: "New Collection", message: "Name this collection.") { [weak self] name in
            guard let self = self, let name = name else {
                return
            }
            do {
                _ = try self.createCollection(named: name)
            } catch let error as AppError {
                self.showErrorStatus(error)
            } catch {
                self.showErrorStatus(.storageFailure(operation: "create_collection"))
            }
        }
    }

    @objc private func newTagTapped() {
        promptForName(title: "New Tag", message: "Name this tag.") { [weak self] name in
            guard let self = self, let name = name else {
                return
            }
            do {
                _ = try self.createTag(named: name)
            } catch let error as AppError {
                self.showErrorStatus(error)
            } catch {
                self.showErrorStatus(.storageFailure(operation: "create_tag"))
            }
        }
    }

    @objc private func renameSidebarItemTapped() {
        guard let row = contextSidebarRow else {
            return
        }

        switch row {
        case .collection(let collection):
            promptForName(
                title: "Rename Collection",
                message: "Enter a new name.",
                initialValue: collection.name
            ) { [weak self] name in
                guard let self = self, let name = name else {
                    return
                }
                do {
                    try self.renameCollection(collection.id, to: name)
                } catch let error as AppError {
                    self.showErrorStatus(error)
                } catch {
                    self.showErrorStatus(.storageFailure(operation: "rename_collection"))
                }
            }
        case .tag(let tag):
            promptForName(
                title: "Rename Tag",
                message: "Enter a new name.",
                initialValue: tag.name
            ) { [weak self] name in
                guard let self = self, let name = name else {
                    return
                }
                do {
                    try self.renameTag(tag.id, to: name)
                } catch let error as AppError {
                    self.showErrorStatus(error)
                } catch {
                    self.showErrorStatus(.storageFailure(operation: "rename_tag"))
                }
            }
        default:
            break
        }
    }

    @objc private func deleteSidebarItemTapped() {
        guard let row = contextSidebarRow else {
            return
        }

        switch row {
        case .collection(let collection):
            confirmDestructive(
                title: "Delete collection “\(collection.name)”?",
                message: "Items stay in history; only the collection is removed.",
                confirmTitle: "Delete"
            ) { [weak self] confirmed in
                guard let self = self, confirmed else {
                    return
                }
                do {
                    try self.deleteCollection(collection.id)
                } catch let error as AppError {
                    self.showErrorStatus(error)
                } catch {
                    self.showErrorStatus(.storageFailure(operation: "delete_collection"))
                }
            }
        case .tag(let tag):
            confirmDestructive(
                title: "Delete tag “\(tag.name)”?",
                message: "Items stay in history; only the tag is removed.",
                confirmTitle: "Delete"
            ) { [weak self] confirmed in
                guard let self = self, confirmed else {
                    return
                }
                do {
                    try self.deleteTag(tag.id)
                } catch let error as AppError {
                    self.showErrorStatus(error)
                } catch {
                    self.showErrorStatus(.storageFailure(operation: "delete_tag"))
                }
            }
        default:
            break
        }
    }

    private func promptForName(
        title: String,
        message: String,
        initialValue: String = "",
        completion: @escaping (String?) -> Void
    ) {
        guard let window = window else {
            completion(nil)
            return
        }

        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .informational
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = initialValue
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn ? field.stringValue : nil)
        }
    }

    @objc private func categoryChosen(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String else {
            return
        }
        setCategoryForSelection(rawValue.isEmpty ? nil : rawValue)
    }

    @objc private func viewModeChanged() {
        setViewMode(segmentedControl?.selectedSegment == 1 ? .grid : .list)
    }

    @objc private func copyTapped() {
        copySelection()
    }

    @objc private func pinTapped() {
        togglePinForSelection()
    }

    @objc private func deleteTapped() {
        deleteSelection()
    }

    @objc private func clearTapped() {
        clearHistory()
    }
}

extension ManagerWindowController: NSSearchFieldDelegate {
    func controlTextDidChange(_ notification: Notification) {
        scheduleSearch()
    }
}

private final class ManagerShortcutWindow: NSWindow {
    var onKeyDown: ((NSEvent) -> Bool)?
    var onCopy: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) == true {
            return
        }
        super.keyDown(with: event)
    }

    @objc func copy(_ sender: Any?) {
        onCopy?()
    }
}

private protocol SelectableRowCell: AnyObject {
    func setRowSelected(_ selected: Bool)
}

private func findItemCell(in view: NSView) -> ManagerItemCell? {
    if let cell = view as? ManagerItemCell {
        return cell
    }
    for subview in view.subviews {
        if let found = findItemCell(in: subview) {
            return found
        }
    }
    return nil
}

private final class ManagerSidebarCell: NSTableCellView, SelectableRowCell {
    private let iconTile = IconTileView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private var rowSelected = false

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        iconTile.isHidden = true

        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail

        countLabel.font = AppTypography.footnote
        countLabel.alignment = .right

        for view in [iconTile, titleLabel, countLabel] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            iconTile.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            iconTile.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconTile.widthAnchor.constraint(equalToConstant: AppMetrics.categoryTileSize),
            iconTile.heightAnchor.constraint(equalToConstant: AppMetrics.categoryTileSize),

            titleLabel.leadingAnchor.constraint(equalTo: iconTile.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 6)
        ])

        applyTextColors()
    }

    required init?(coder: NSCoder) {
        fatalError("ManagerSidebarCell does not support NSCoder")
    }

    func configure(
        title: String,
        count: Int?,
        isHeader: Bool = false,
        category: ManagerCategory? = nil,
        symbolName: String? = nil,
        tint: NSColor? = nil
    ) {
        titleLabel.stringValue = title
        titleLabel.font = isHeader
            ? NSFont.systemFont(ofSize: 11, weight: .semibold)
            : NSFont.systemFont(ofSize: 13, weight: .medium)

        if isHeader {
            iconTile.isHidden = true
        } else if let category = category {
            iconTile.configure(category: category)
            iconTile.isHidden = false
        } else if let symbolName = symbolName {
            iconTile.configure(
                symbolName: symbolName,
                fallback: String(title.prefix(1)),
                tint: tint ?? AppPalette.accent.resolved(for: effectiveAppearance),
                accessibleText: title
            )
            iconTile.isHidden = false
        } else {
            iconTile.isHidden = true
        }

        countLabel.stringValue = count.map { "\($0)" } ?? ""
        applyTextColors()
        setAccessibilityLabel(
            count.map { "\(title), \($0) items" } ?? title
        )
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            applyTextColors()
        }
    }

    func setRowSelected(_ selected: Bool) {
        rowSelected = selected
        applyTextColors()
    }

    private func applyTextColors() {
        let emphasized = rowSelected && (window?.isKeyWindow ?? false)
        if emphasized {
            titleLabel.textColor = .white
            countLabel.textColor = NSColor.white.withAlphaComponent(0.8)
        } else {
            titleLabel.textColor = AppPalette.preferredText.resolved(for: effectiveAppearance)
            countLabel.textColor = AppPalette.secondaryText.resolved(for: effectiveAppearance)
        }
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTextColors()
    }
}

private final class ManagerItemCell: NSTableCellView, SelectableRowCell {
    private let iconTile = IconTileView()
    private let thumbnailView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let sourceIcon = NSImageView()
    private let pinImageView = NSImageView()
    private let pinFallbackLabel = NSTextField(labelWithString: "●")
    private let copyButton = IconActionButton(
        symbolName: "doc.on.doc",
        fallbackTitle: "Copy",
        accessibilityLabel: "Copy item",
        target: nil,
        action: nil
    )
    private let deleteButton = IconActionButton(
        symbolName: "trash",
        fallbackTitle: "Del",
        accessibilityLabel: "Delete item",
        tint: AppPalette.destructive,
        target: nil,
        action: nil
    )

    private var onCopy: (() -> Void)?
    private var onDelete: (() -> Void)?
    private var hovered = false
    private var rowSelected = false
    private(set) var currentItemID: UUID?

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = NSFont.systemFont(ofSize: 11)
        subtitleLabel.lineBreakMode = .byTruncatingTail

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailView.wantsLayer = true
        thumbnailView.layer?.cornerRadius = 7
        thumbnailView.layer?.masksToBounds = true
        thumbnailView.isHidden = true

        sourceIcon.imageScaling = .scaleProportionallyDown
        sourceIcon.isHidden = true

        pinImageView.imageScaling = .scaleProportionallyDown
        pinImageView.isHidden = true
        if let pin = AppIcon.symbol("pin.fill", description: "Pinned") {
            pin.isTemplate = true
            pinImageView.image = pin
            if #available(macOS 10.14, *) {
                pinImageView.contentTintColor = AppPalette.accent.resolved(for: effectiveAppearance)
            }
        }

        pinFallbackLabel.font = AppTypography.smallCaption
        pinFallbackLabel.textColor = AppPalette.accent.resolved(for: effectiveAppearance)
        pinFallbackLabel.alignment = .right
        pinFallbackLabel.isHidden = true

        copyButton.target = self
        copyButton.action = #selector(copyTapped)
        deleteButton.target = self
        deleteButton.action = #selector(deleteTapped)
        copyButton.isHidden = true
        deleteButton.isHidden = true

        for view in [
            iconTile, thumbnailView, titleLabel, subtitleLabel, sourceIcon,
            pinImageView, pinFallbackLabel, copyButton, deleteButton
        ] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            iconTile.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconTile.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconTile.widthAnchor.constraint(equalToConstant: AppMetrics.listThumbnailSize),
            iconTile.heightAnchor.constraint(equalToConstant: AppMetrics.listThumbnailSize),

            thumbnailView.leadingAnchor.constraint(equalTo: iconTile.leadingAnchor),
            thumbnailView.centerYAnchor.constraint(equalTo: centerYAnchor),
            thumbnailView.widthAnchor.constraint(equalToConstant: AppMetrics.listThumbnailSize),
            thumbnailView.heightAnchor.constraint(equalToConstant: AppMetrics.listThumbnailSize),

            titleLabel.leadingAnchor.constraint(equalTo: iconTile.trailingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -78),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 1),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -78),

            sourceIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            sourceIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            sourceIcon.widthAnchor.constraint(equalToConstant: 18),
            sourceIcon.heightAnchor.constraint(equalToConstant: 18),

            pinImageView.trailingAnchor.constraint(equalTo: sourceIcon.leadingAnchor, constant: -6),
            pinImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinImageView.widthAnchor.constraint(equalToConstant: 12),
            pinImageView.heightAnchor.constraint(equalToConstant: 12),

            pinFallbackLabel.trailingAnchor.constraint(equalTo: pinImageView.trailingAnchor),
            pinFallbackLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinFallbackLabel.widthAnchor.constraint(equalToConstant: 10),

            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            deleteButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            deleteButton.widthAnchor.constraint(equalToConstant: 22),
            deleteButton.heightAnchor.constraint(equalToConstant: 22),

            copyButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -4),
            copyButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            copyButton.widthAnchor.constraint(equalToConstant: 22),
            copyButton.heightAnchor.constraint(equalToConstant: 22)
        ])

        applyTextColors()
    }

    required init?(coder: NSCoder) {
        fatalError("ManagerItemCell does not support NSCoder")
    }

    func configure(
        with viewModel: PopupItemViewModel,
        onCopy: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.onCopy = onCopy
        self.onDelete = onDelete
        currentItemID = viewModel.item.id
        thumbnailView.image = nil
        thumbnailView.isHidden = true
        iconTile.isHidden = false

        iconTile.configure(
            contentType: viewModel.item.primaryType,
            badge: viewModel.typeBadge
        )

        if let image = AppIcon.sourceAppImage(bundleIdentifier: viewModel.item.source.bundleIdentifier) {
            sourceIcon.image = image
            sourceIcon.isHidden = false
        } else {
            sourceIcon.image = nil
            sourceIcon.isHidden = true
        }

        titleLabel.stringValue = viewModel.title
        let subtitle = listSubtitle(for: viewModel)
        subtitleLabel.stringValue = subtitle
        toolTip = viewModel.subtitle

        let hasSymbol = pinImageView.image != nil
        pinImageView.isHidden = !viewModel.isPinned || !hasSymbol
        pinFallbackLabel.isHidden = !viewModel.isPinned || hasSymbol
        setAccessibilityLabel("\(viewModel.typeBadge), \(viewModel.title), \(viewModel.subtitle)")
        applyTextColors()
        updateActionVisibility()
    }

    private func listSubtitle(for viewModel: PopupItemViewModel) -> String {
        let item = viewModel.item
        var parts: [String] = []
        if item.isScreenshot {
            parts.append("Screenshot")
        }
        if let file = item.fileMetadata {
            if file.isDirectory {
                parts.append("Folder")
            } else if let fileExtension = file.fileExtension, !fileExtension.isEmpty {
                parts.append(fileExtension.uppercased())
            }
            if let byteCount = file.byteCount {
                parts.append(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file))
            }
        } else if let width = item.imageWidth, let height = item.imageHeight {
            parts.append("\(width) × \(height)")
        }

        parts.append(PopupFormatting.relativeTimestamp(from: item.capturedAt))
        if let applicationName = item.source.applicationName, !applicationName.isEmpty {
            parts.append(applicationName)
        }
        if item.notes?.isEmpty == false {
            parts.append("Note")
        }
        if let shortcut = item.shortcut {
            parts.append(shortcut.displayString)
        }
        return parts.isEmpty ? viewModel.subtitle : parts.joined(separator: " · ")
    }

    func setThumbnail(_ image: NSImage?, for itemID: UUID) {
        guard currentItemID == itemID else {
            return
        }
        thumbnailView.image = image
        thumbnailView.isHidden = image == nil
        iconTile.isHidden = image != nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        hovered = false
        currentItemID = nil
        updateActionVisibility()
    }

    func setHovered(_ hovered: Bool) {
        self.hovered = hovered
        updateActionVisibility()
    }

    func setRowSelected(_ selected: Bool) {
        rowSelected = selected
        applyTextColors()
        updateActionVisibility()
    }

    private func updateActionVisibility() {
        let visible = hovered || rowSelected
        copyButton.isHidden = !visible
        deleteButton.isHidden = !visible
        sourceIcon.isHidden = visible || sourceIcon.image == nil
        copyButton.setTintOverride(nil)
        deleteButton.setTintOverride(nil)
    }

    private func applyTextColors() {
        titleLabel.textColor = AppPalette.preferredText.resolved(for: effectiveAppearance)
        subtitleLabel.textColor = AppPalette.secondaryText.resolved(for: effectiveAppearance)
        if #available(macOS 10.14, *) {
            pinImageView.contentTintColor = AppPalette.accent.resolved(for: effectiveAppearance)
        }
        pinFallbackLabel.textColor = AppPalette.accent.resolved(for: effectiveAppearance)
    }

    @objc private func copyTapped() {
        onCopy?()
    }

    @objc private func deleteTapped() {
        onDelete?()
    }

    @available(macOS 10.14, *)
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTextColors()
        if let pin = pinImageView.image {
            pin.isTemplate = true
        }
    }
}
