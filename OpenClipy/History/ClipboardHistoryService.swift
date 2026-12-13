import Foundation

final class ClipboardHistoryService: HistoryServicing, RetentionPolicyUpdating {
    private let store: HistoryStore
    private let processor: ClipboardProcessing
    private let classifier: Categorizing
    private let attachments: SynchronousAttachmentStoring
    private let maintenance: StorageMaintenanceService
    private var retention: RetentionManager
    private let events: EventPublishing?
    private let logger: Logging?
    private let now: () -> Date
    private let workQueue: DispatchQueue
    private let callbackQueue: DispatchQueue

    private let inlineTypes: Set<String> = [
        ClipboardTypeDetector.textType,
        ClipboardTypeDetector.legacyStringType,
        ClipboardTypeDetector.urlType,
        ClipboardTypeDetector.fileType
    ]

    init(
        store: HistoryStore,
        attachments: SynchronousAttachmentStoring,
        maintenance: StorageMaintenanceService,
        processor: ClipboardProcessing = ClipboardContentProcessor(),
        classifier: Categorizing = CategoryClassifier(),
        retention: RetentionManager = RetentionManager(),
        events: EventPublishing? = nil,
        logger: Logging? = nil,
        now: @escaping () -> Date = Date.init,
        callbackQueue: DispatchQueue = .main
    ) {
        self.store = store
        self.processor = processor
        self.classifier = classifier
        self.attachments = attachments
        self.maintenance = maintenance
        self.retention = retention
        self.events = events
        self.logger = logger
        self.now = now
        self.workQueue = DispatchQueue(label: "org.openclipy.history.service")
        self.callbackQueue = callbackQueue
    }

    @discardableResult
    func record(snapshot: ClipboardSnapshotItem) throws -> ClipboardItem {
        guard !snapshot.isEmpty else {
            throw AppError.clipboardFailure(operation: "empty_snapshot")
        }

        let fingerprint = ClipboardFingerprint.make(from: snapshot)
        let capturedAt = now()
        let entry: ClipboardItem

        if let existing = try store.fetchByFingerprint(fingerprint) {
            entry = ClipboardItem(
                id: existing.id,
                primaryType: existing.primaryType,
                previewText: existing.previewText,
                source: snapshot.source,
                capturedAt: capturedAt,
                contentFingerprint: fingerprint,
                representations: existing.representations,
                isPinned: existing.isPinned,
                categoryKey: existing.categoryKey,
                lastUsedAt: existing.lastUsedAt,
                collectionIDs: existing.collectionIDs,
                tagIDs: existing.tagIDs,
                notes: existing.notes,
                imageWidth: existing.imageWidth,
                imageHeight: existing.imageHeight,
                fileMetadata: existing.fileMetadata,
                isScreenshot: existing.isScreenshot,
                shortcut: existing.shortcut
            )
            try store.update(entry)
        } else {
            let content = processor.process(snapshot)
            let representations = try makeRepresentations(from: content.representations)
            let classification = classifier.classify(
                contentType: content.primaryType,
                previewText: content.previewText
            )
            let firstFile = content.metadata.fileReferences.first
            let fileMetadata = firstFile.map { reference in
                ClipboardFileMetadata(
                    isDirectory: reference.isDirectory,
                    fileExtension: reference.url.pathExtension.isEmpty
                        ? nil
                        : reference.url.pathExtension.lowercased(),
                    byteCount: reference.byteCount
                )
            }
            entry = ClipboardItem(
                primaryType: content.primaryType,
                previewText: content.previewText,
                source: snapshot.source,
                capturedAt: capturedAt,
                contentFingerprint: fingerprint,
                representations: representations,
                categoryKey: classification.primaryKey,
                imageWidth: content.metadata.imagePixelWidth,
                imageHeight: content.metadata.imagePixelHeight,
                fileMetadata: fileMetadata,
                isScreenshot: CategoryClassifier.isScreenshot(
                    snapshot: snapshot,
                    fileReferences: content.metadata.fileReferences
                )
            )
            try store.insert(entry)
        }

        try enforceRetention(now: capturedAt)
        events?.publish(.historyChanged)
        logger?.log(
            LogEvent(
                category: "history",
                name: "entry_recorded",
                values: ["representations": .count(entry.representations.count)]
            )
        )

        return entry
    }

    func recentItems(limit: Int) throws -> [ClipboardItem] {
        try store.fetchRecent(limit: limit)
    }

    func allItems() throws -> [ClipboardItem] {
        try store.fetchAll()
    }

    func item(id: UUID) throws -> ClipboardItem? {
        try store.fetch(id: id)
    }

    func setPinned(_ isPinned: Bool, for id: UUID) throws {
        guard let existing = try store.fetch(id: id) else {
            throw AppError.storageFailure(operation: "entry_not_found")
        }

        let updated = ClipboardItem(
            id: existing.id,
            primaryType: existing.primaryType,
            previewText: existing.previewText,
            source: existing.source,
            capturedAt: existing.capturedAt,
            contentFingerprint: existing.contentFingerprint,
            representations: existing.representations,
            isPinned: isPinned,
            categoryKey: existing.categoryKey,
            lastUsedAt: existing.lastUsedAt,
            collectionIDs: existing.collectionIDs,
            tagIDs: existing.tagIDs,
            notes: existing.notes,
            imageWidth: existing.imageWidth,
            imageHeight: existing.imageHeight,
            fileMetadata: existing.fileMetadata,
            isScreenshot: existing.isScreenshot,
            shortcut: existing.shortcut
        )

        try store.update(updated)
        events?.publish(.historyChanged)
    }

    func setNotes(_ notes: String?, for id: UUID) throws {
        let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        try store.updateNotes(trimmed?.isEmpty == true ? nil : trimmed, for: id)
        events?.publish(.historyChanged)
        logger?.log(LogEvent(category: "history", name: "entry_note_updated"))
    }

    func setShortcut(_ shortcut: HotKey?, for id: UUID) throws {
        try store.updateShortcut(shortcut, for: id)
        events?.publish(.historyChanged)
        logger?.log(LogEvent(category: "history", name: "entry_shortcut_updated"))
    }

    func setCategory(_ categoryKey: String?, for ids: [UUID]) throws {
        guard !ids.isEmpty else {
            return
        }

        if let categoryKey = categoryKey, SystemCategory(rawValue: categoryKey) == nil {
            throw AppError.storageFailure(operation: "invalid_category")
        }

        try store.updateCategory(categoryKey, for: ids)
        events?.publish(.historyChanged)
        logger?.log(
            LogEvent(
                category: "history",
                name: "category_updated",
                values: ["entries": .count(ids.count)]
            )
        )
    }

    func remove(id: UUID) throws {
        try store.delete(id: id)
        try removeOrphanedAttachments()
        events?.publish(.historyChanged)
    }

    func applyRetentionPolicy(_ policy: RetentionPolicy) throws {
        retention = RetentionManager(policy: policy)
        _ = try cleanup()
        logger?.log(
            LogEvent(
                category: "history",
                name: "retention_policy_updated",
                values: ["maximum": .count(policy.maximumItemCount)]
            )
        )
    }

    @discardableResult
    func editText(_ text: String, for id: UUID) throws -> ClipboardItem {
        guard let existing = try store.fetch(id: id) else {
            throw AppError.storageFailure(operation: "entry_not_found")
        }

        guard existing.primaryType == .text,
              let index = existing.representations.firstIndex(where: {
                  $0.pasteboardType == ClipboardTypeDetector.textType && $0.storageKind == .inline
              }) else {
            throw AppError.featureUnavailable(feature: "text_editing")
        }

        var representations = existing.representations
        let original = representations[index]
        representations[index] = ClipboardRepresentation(
            id: original.id,
            pasteboardType: original.pasteboardType,
            storageKind: .inline,
            textValue: text,
            byteCount: text.utf8.count
        )

        let snapshot = ClipboardSnapshotItem(
            representations: try representations.map { representation in
                ClipboardSnapshotRepresentation(
                    pasteboardType: representation.pasteboardType,
                    data: try data(for: representation)
                )
            }
        )
        let previewLimit = 200
        let preview = text.count <= previewLimit ? text : String(text.prefix(previewLimit))

        let updated = ClipboardItem(
            id: existing.id,
            primaryType: .text,
            previewText: preview,
            source: existing.source,
            capturedAt: existing.capturedAt,
            contentFingerprint: ClipboardFingerprint.make(from: snapshot),
            representations: representations,
            isPinned: existing.isPinned,
            categoryKey: existing.categoryKey,
            lastUsedAt: existing.lastUsedAt,
            collectionIDs: existing.collectionIDs,
            tagIDs: existing.tagIDs,
            notes: existing.notes,
            imageWidth: existing.imageWidth,
            imageHeight: existing.imageHeight,
            fileMetadata: existing.fileMetadata,
            isScreenshot: existing.isScreenshot,
            shortcut: existing.shortcut
        )

        try store.update(updated)
        events?.publish(.historyChanged)
        logger?.log(LogEvent(category: "history", name: "entry_edited"))
        return updated
    }

    private func data(for representation: ClipboardRepresentation) throws -> Data {
        switch representation.storageKind {
        case .inline:
            guard let text = representation.textValue, let data = text.data(using: .utf8) else {
                throw AppError.clipboardFailure(operation: "edit_text")
            }
            return data
        case .attachment:
            guard let path = representation.attachmentRelativePath else {
                throw AppError.clipboardFailure(operation: "edit_text")
            }
            return try attachments.load(relativePath: path)
        case .reference:
            guard let text = representation.textValue, let data = text.data(using: .utf8) else {
                throw AppError.clipboardFailure(operation: "edit_text")
            }
            return data
        }
    }

    func remove(ids: [UUID]) throws {
        guard !ids.isEmpty else {
            return
        }

        try store.delete(ids: ids)
        try removeOrphanedAttachments()
        events?.publish(.historyChanged)
    }

    func clearAll() throws {
        try store.deleteAll()
        _ = try maintenance.removeOrphanedAttachments(referencedRelativePaths: [])
        events?.publish(.historyChanged)
        logger?.log(LogEvent(category: "history", name: "history_cleared"))
    }

    func count() throws -> Int {
        try store.count()
    }

    @discardableResult
    func cleanup(now: Date? = nil) throws -> [UUID] {
        let entries = try store.fetchRetentionCandidates()
        let removals = retention.entriesToRemove(from: entries, now: now ?? self.now())

        guard !removals.isEmpty else {
            return []
        }

        try store.delete(ids: removals.map { $0.id })
        try removeOrphanedAttachments()
        logger?.log(
            LogEvent(
                category: "history",
                name: "retention_cleanup",
                values: ["removed": .count(removals.count)]
            )
        )

        return removals.map { $0.id }
    }

    func record(
        snapshot: ClipboardSnapshotItem,
        completion: @escaping (Result<ClipboardItem, AppError>) -> Void
    ) {
        complete({ try self.record(snapshot: snapshot) }, completion: completion)
    }

    func recentItems(
        limit: Int,
        completion: @escaping (Result<[ClipboardItem], AppError>) -> Void
    ) {
        complete({ try self.recentItems(limit: limit) }, completion: completion)
    }

    func setPinned(
        _ isPinned: Bool,
        for id: UUID,
        completion: @escaping (Result<Void, AppError>) -> Void
    ) {
        complete({ try self.setPinned(isPinned, for: id) }, completion: completion)
    }

    func remove(id: UUID, completion: @escaping (Result<Void, AppError>) -> Void) {
        complete({ try self.remove(id: id) }, completion: completion)
    }

    private func complete<T>(
        _ work: @escaping () throws -> T,
        completion: @escaping (Result<T, AppError>) -> Void
    ) {
        workQueue.async {
            let result: Result<T, AppError>
            do {
                result = .success(try work())
            } catch let error as AppError {
                result = .failure(error)
            } catch {
                result = .failure(.storageFailure(operation: "unexpected"))
            }

            self.callbackQueue.async {
                completion(result)
            }
        }
    }

    private func enforceRetention(now: Date) throws {
        _ = try cleanup(now: now)
    }

    private func removeOrphanedAttachments() throws {
        let remaining = try store.fetchAll()
        let referenced = Set(
            remaining.flatMap { entry in
                entry.representations.compactMap { $0.attachmentRelativePath }
            }
        )
        _ = try maintenance.removeOrphanedAttachments(referencedRelativePaths: referenced)
    }

    private func makeRepresentations(
        from processed: [ProcessedRepresentation]
    ) throws -> [ClipboardRepresentation] {
        try processed.map { representation in
            if let text = inlineText(for: representation.pasteboardType, data: representation.content) {
                return ClipboardRepresentation(
                    pasteboardType: representation.pasteboardType,
                    storageKind: .inline,
                    textValue: text,
                    byteCount: representation.byteCount
                )
            }

            let attachmentPath = try attachments.store(
                data: representation.content,
                fileExtension: fileExtension(for: representation.pasteboardType)
            )

            return ClipboardRepresentation(
                pasteboardType: representation.pasteboardType,
                storageKind: .attachment,
                attachmentRelativePath: attachmentPath,
                byteCount: representation.byteCount
            )
        }
    }

    private func inlineText(for pasteboardType: String, data: Data) -> String? {
        guard inlineTypes.contains(pasteboardType) else {
            return nil
        }
        return TextDecoder.decode(data)
    }

    private func fileExtension(for pasteboardType: String) -> String {
        switch pasteboardType {
        case ClipboardTypeDetector.pngType:
            return "png"
        case ClipboardTypeDetector.tiffType:
            return "tiff"
        case ClipboardTypeDetector.rtfType:
            return "rtf"
        case ClipboardTypeDetector.htmlType:
            return "html"
        case ClipboardTypeDetector.colorType:
            return "color"
        case ClipboardTypeDetector.urlType:
            return "url"
        case ClipboardTypeDetector.fileType:
            return "fileurl"
        default:
            return "bin"
        }
    }
}
