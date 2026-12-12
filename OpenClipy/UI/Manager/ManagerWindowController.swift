import AppKit

enum ManagerViewMode {
    case list
    case grid
}

final class ManagerWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSCollectionViewDataSource, NSCollectionViewDelegate, NSWindowDelegate, NSMenuDelegate {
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
    private var detailTextLabel: NSTextField?
    private var detailImageView: NSImageView?
    private var detailPlaceholderLabel: NSTextField?

    init(
        history: ManagerHistoryProviding,
        writer: ClipboardItemWriting,
        attachments: SynchronousAttachmentStoring,
        logger: Logging,
        events: EventSubscribing? = nil,
        now: @escaping () -> Date = Date.init,
        loadQueue: DispatchQueue = DispatchQueue(label: "org.openclipy.manager.load", qos: .userInitiated)
    ) {
        self.history = history
        self.writer = writer
        self.logger = logger
        self.events = events
        self.now = now
        self.loadQueue = loadQueue
        self.thumbnailCache = ManagerThumbnailCache(attachments: attachments)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1_000, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "OpenClipy"
        window.minSize = NSSize(width: 860, height: 480)
        window.setFrameAutosaveName("OpenClipyManagerWindow")
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)

        window.delegate = self
        window.contentView = makeContentView()
    }

    required init?(coder: NSCoder) {
        fatalError("ManagerWindowController does not support NSCoder")
    }

    deinit {
        eventSubscription?.cancel()
    }

    override func showWindow(_ sender: Any?) {
        subscribeToHistoryChanges()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        reload()
    }

    func windowWillClose(_ notification: Notification) {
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
        applyFilterPreservingSelection()
        updateSidebarCounts()
        updateState()
    }

    private func applyFilterPreservingSelection() {
        let previous = Set(selectedIDs)
        let base = ManagerFilter.items(allItems, in: category)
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
        guard self.category != category else {
            return
        }
        self.category = category
        selectedIDs = []
        sidebarTable?.selectRowIndexes(
            IndexSet(integer: ManagerCategory.allCases.firstIndex(of: category) ?? 0),
            byExtendingSelection: false
        )
        applyFilterPreservingSelection()
        updateState()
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
        updateDetail(for: selection)
        updateCountLabel()
    }

    private func updateDetail(for selection: ManagerSelection) {
        guard let item = selection.singleItem else {
            detailTextLabel?.stringValue = ""
            detailTextLabel?.isHidden = true
            detailImageView?.isHidden = true
            detailImageView?.image = nil
            detailMetaLabel?.stringValue = ""
            detailPlaceholderLabel?.stringValue = selection.isEmpty
                ? "Select an item to preview."
                : "\(selection.count) items selected."
            detailPlaceholderLabel?.isHidden = false
            return
        }

        detailPlaceholderLabel?.isHidden = true
        detailTextLabel?.isHidden = false
        detailTextLabel?.stringValue = item.previewText
            ?? PopupFormatting.placeholderTitle(for: item.primaryType)
        detailMetaLabel?.stringValue = PopupFormatting.subtitle(for: item, now: now())

        thumbnailCache.image(for: item) { [weak self] id, image in
            guard let self = self, self.selectedIDs == [id] else {
                return
            }
            self.detailImageView?.image = image
            self.detailImageView?.isHidden = image == nil
        }
    }

    private func updateCountLabel() {
        let count = filteredItems.count
        countLabel?.stringValue = count == 1 ? "1 item" : "\(count) items"
    }

    private func updateSidebarCounts() {
        sidebarTable?.reloadData()
        let selectedIndex = ManagerCategory.allCases.firstIndex(of: category) ?? 0
        sidebarTable?.selectRowIndexes(IndexSet(integer: selectedIndex), byExtendingSelection: false)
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

    private func subscribeToHistoryChanges() {
        guard eventSubscription == nil, let events = events else {
            return
        }

        eventSubscription = events.subscribe { [weak self] event in
            guard event == .historyChanged, let self = self, self.window?.isVisible == true else {
                return
            }
            DispatchQueue.main.async {
                self.reload()
            }
        }
    }

    // MARK: - Table data source

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === sidebarTable ? ManagerCategory.allCases.count : filteredItems.count
    }

    func tableView(
        _ tableView: NSTableView,
        viewFor tableColumn: NSTableColumn?,
        row: Int
    ) -> NSView? {
        if tableView === sidebarTable {
            let identifier = NSUserInterfaceItemIdentifier("SidebarCell")
            let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? ManagerSidebarCell
                ?? ManagerSidebarCell(identifier: identifier)
            let category = ManagerCategory.allCases[row]
            let count = ManagerFilter.counts(allItems)[category] ?? 0
            cell.configure(title: category.title, count: count)
            return cell
        }

        guard row < viewModels.count else {
            return nil
        }

        let identifier = NSUserInterfaceItemIdentifier("ManagerItemCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? ManagerItemCell
            ?? ManagerItemCell(identifier: identifier)
        cell.configure(with: viewModels[row])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = notification.object as? NSTableView else {
            return
        }

        if table === sidebarTable {
            let index = table.selectedRow
            guard index >= 0, index < ManagerCategory.allCases.count else {
                return
            }
            let newCategory = ManagerCategory.allCases[index]
            guard newCategory != category else {
                return
            }
            category = newCategory
            selectedIDs = []
            applyFilterPreservingSelection()
            updateState()
            return
        }

        guard table === itemTable else {
            return
        }

        selectedIDs = table.selectedRowIndexes.compactMap { index in
            index < filteredItems.count ? filteredItems[index].id : nil
        }
        updateSelectionUI()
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

    // MARK: - UI construction

    private func makeContentView() -> NSView {
        let root = NSView()

        let sidebar = makeSidebar()
        let center = makeCenter()
        let detail = makeDetail()

        let leftSeparator = makeSeparator()
        let rightSeparator = makeSeparator()

        for view in [sidebar, leftSeparator, center, rightSeparator, detail] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }

        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: 180),

            leftSeparator.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            leftSeparator.topAnchor.constraint(equalTo: root.topAnchor),
            leftSeparator.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            leftSeparator.widthAnchor.constraint(equalToConstant: 1),

            center.leadingAnchor.constraint(equalTo: leftSeparator.trailingAnchor),
            center.topAnchor.constraint(equalTo: root.topAnchor),
            center.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            rightSeparator.leadingAnchor.constraint(equalTo: center.trailingAnchor),
            rightSeparator.topAnchor.constraint(equalTo: root.topAnchor),
            rightSeparator.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            rightSeparator.widthAnchor.constraint(equalToConstant: 1),

            detail.leadingAnchor.constraint(equalTo: rightSeparator.trailingAnchor),
            detail.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            detail.topAnchor.constraint(equalTo: root.topAnchor),
            detail.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            detail.widthAnchor.constraint(equalToConstant: 300)
        ])

        return root
    }

    private func makeSeparator() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.gridColor.cgColor
        return view
    }

    private func makeSidebar() -> NSView {
        let container = NSView()

        let title = NSTextField(labelWithString: "Library")
        title.font = NSFont.boldSystemFont(ofSize: 12)
        title.textColor = .secondaryLabelColor
        title.translatesAutoresizingMaskIntoConstraints = false

        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = 28
        table.backgroundColor = .clear
        table.focusRingType = .none
        table.allowsEmptySelection = false
        table.delegate = self
        table.dataSource = self
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("sidebar")))
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(title)
        container.addSubview(scrollView)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            title.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            title.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),

            scrollView.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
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
        segmented.segmentStyle = .texturedRounded

        let countLabel = NSTextField(labelWithString: "0 items")
        countLabel.font = NSFont.systemFont(ofSize: 11)
        countLabel.textColor = .secondaryLabelColor

        let searchField = NSSearchField()
        searchField.placeholderString = "Search history"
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
        self.datePopUp = datePopUp

        let applicationPopUp = NSPopUpButton()
        applicationPopUp.addItem(withTitle: "All Apps")
        applicationPopUp.controlSize = .small
        applicationPopUp.bezelStyle = .rounded
        applicationPopUp.target = self
        applicationPopUp.action = #selector(applicationFilterChanged)
        self.applicationPopUp = applicationPopUp

        let copyButton = makeActionButton(title: "Copy", action: #selector(copyTapped))
        let pinButton = makeActionButton(title: "Pin", action: #selector(pinTapped))
        let deleteButton = makeActionButton(title: "Delete", action: #selector(deleteTapped))
        let clearButton = makeActionButton(title: "Clear…", action: #selector(clearTapped))

        let header = NSView()
        for view in [segmented, countLabel, copyButton, pinButton, deleteButton, clearButton, searchField, datePopUp, applicationPopUp] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
        }

        NSLayoutConstraint.activate([
            segmented.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 14),
            segmented.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 20),

            countLabel.leadingAnchor.constraint(equalTo: segmented.trailingAnchor, constant: 10),
            countLabel.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 20),

            clearButton.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -14),
            clearButton.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 20),
            deleteButton.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -8),
            deleteButton.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 20),
            pinButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -8),
            pinButton.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 20),
            copyButton.trailingAnchor.constraint(equalTo: pinButton.leadingAnchor, constant: -8),
            copyButton.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 20),
            copyButton.leadingAnchor.constraint(greaterThanOrEqualTo: countLabel.trailingAnchor, constant: 12),

            searchField.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 14),
            searchField.centerYAnchor.constraint(equalTo: header.topAnchor, constant: 58),
            searchField.widthAnchor.constraint(equalToConstant: 190),

            datePopUp.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 8),
            datePopUp.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            datePopUp.widthAnchor.constraint(equalToConstant: 120),

            applicationPopUp.leadingAnchor.constraint(equalTo: datePopUp.trailingAnchor, constant: 8),
            applicationPopUp.trailingAnchor.constraint(lessThanOrEqualTo: header.trailingAnchor, constant: -14),
            applicationPopUp.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            applicationPopUp.widthAnchor.constraint(equalToConstant: 160)
        ])

        let contextMenu = NSMenu()
        contextMenu.delegate = self

        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = 46
        table.menu = contextMenu
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.allowsMultipleSelection = true
        table.allowsEmptySelection = true
        table.focusRingType = .none
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(copyTapped)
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
        layout.itemSize = NSSize(width: 170, height: 100)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        layout.sectionInset = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)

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

        let gridScroll = NSScrollView()
        gridScroll.documentView = collection
        gridScroll.hasVerticalScroller = true
        gridScroll.drawsBackground = false
        gridScroll.borderType = .noBorder
        gridScroll.isHidden = true

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.alignment = .center
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.maximumNumberOfLines = 2
        statusLabel.isHidden = true

        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isHidden = true

        for view in [header, listScroll, gridScroll, statusLabel, spinner] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: container.topAnchor),
            header.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 80),

            listScroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            listScroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            listScroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            listScroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            gridScroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            gridScroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            gridScroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            gridScroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),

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
        self.copyButton = copyButton
        self.pinButton = pinButton
        self.deleteButton = deleteButton
        self.clearButton = clearButton
        segmentedControl = segmented

        return container
    }

    private func makeDetail() -> NSView {
        let container = NSView()

        let title = NSTextField(labelWithString: "Preview")
        title.font = NSFont.boldSystemFont(ofSize: 12)
        title.textColor = .secondaryLabelColor
        detailTitleLabel = title

        let meta = NSTextField(labelWithString: "")
        meta.font = NSFont.systemFont(ofSize: 10)
        meta.textColor = .secondaryLabelColor
        meta.lineBreakMode = .byTruncatingTail
        detailMetaLabel = meta

        let text = NSTextField(wrappingLabelWithString: "")
        text.font = NSFont.systemFont(ofSize: 12)
        text.maximumNumberOfLines = 14
        text.isHidden = true
        detailTextLabel = text

        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyDown
        imageView.isHidden = true
        detailImageView = imageView

        let placeholder = NSTextField(wrappingLabelWithString: "Select an item to preview.")
        placeholder.font = NSFont.systemFont(ofSize: 12)
        placeholder.textColor = .secondaryLabelColor
        placeholder.alignment = .center
        detailPlaceholderLabel = placeholder

        for view in [title, meta, text, imageView, placeholder] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            title.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            title.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),

            meta.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            meta.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            meta.trailingAnchor.constraint(equalTo: title.trailingAnchor),

            imageView.topAnchor.constraint(equalTo: meta.bottomAnchor, constant: 10),
            imageView.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            imageView.heightAnchor.constraint(equalToConstant: 160),

            text.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 10),
            text.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            text.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            text.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -14),

            placeholder.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            placeholder.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 20),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -20)
        ])

        return container
    }

    private func makeActionButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = NSFont.systemFont(ofSize: 11)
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

    func menuNeedsUpdate(_ menu: NSMenu) {
        selectItemUnderPointer()
        menu.removeAllItems()

        let selection = makeSelection()

        let copyItem = NSMenuItem(title: "Copy", action: #selector(copyTapped), keyEquivalent: "")
        copyItem.target = self
        copyItem.isEnabled = selection.canCopy
        menu.addItem(copyItem)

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

private final class ManagerSidebarCell: NSTableCellView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        titleLabel.font = NSFont.systemFont(ofSize: 12)
        titleLabel.lineBreakMode = .byTruncatingTail
        countLabel.font = NSFont.systemFont(ofSize: 10)
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right

        for view in [titleLabel, countLabel] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ManagerSidebarCell does not support NSCoder")
    }

    func configure(title: String, count: Int) {
        titleLabel.stringValue = title
        countLabel.stringValue = "\(count)"
    }
}

private final class ManagerItemCell: NSTableCellView {
    private let badgeLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let pinLabel = NSTextField(labelWithString: "●")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        badgeLabel.font = NSFont.userFixedPitchFont(ofSize: 10)
        badgeLabel.textColor = .secondaryLabelColor
        titleLabel.font = NSFont.systemFont(ofSize: 13)
        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.font = NSFont.systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        pinLabel.font = NSFont.systemFont(ofSize: 9)
        pinLabel.textColor = .systemBlue
        pinLabel.alignment = .right

        for view in [badgeLabel, titleLabel, subtitleLabel, pinLabel] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            badgeLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.widthAnchor.constraint(equalToConstant: 32),

            titleLabel.leadingAnchor.constraint(equalTo: badgeLabel.trailingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            titleLabel.trailingAnchor.constraint(equalTo: pinLabel.leadingAnchor, constant: -8),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),

            pinLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            pinLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinLabel.widthAnchor.constraint(equalToConstant: 10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ManagerItemCell does not support NSCoder")
    }

    func configure(with viewModel: PopupItemViewModel) {
        badgeLabel.stringValue = viewModel.typeBadge
        titleLabel.stringValue = viewModel.title
        subtitleLabel.stringValue = viewModel.subtitle
        pinLabel.isHidden = !viewModel.isPinned
    }
}
