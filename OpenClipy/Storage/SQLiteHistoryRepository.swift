import Foundation

final class SQLiteHistoryRepository: HistoryRepository, HistoryStore, SearchCandidatesProviding {
    private let database: SQLiteDatabase
    private let workQueue: DispatchQueue
    private let callbackQueue: DispatchQueue

    init(
        database: SQLiteDatabase,
        callbackQueue: DispatchQueue = .main
    ) {
        self.database = database
        self.workQueue = DispatchQueue(label: "org.openclipy.storage.repository")
        self.callbackQueue = callbackQueue
    }

    func insert(_ item: ClipboardItem) throws {
        try database.transaction {
            try database.execute(
                """
                INSERT INTO entries (
                    id, primary_type, preview_text, source_bundle_id, source_name,
                    captured_at, last_used_at, content_fingerprint, is_pinned, category_key
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(item.id.uuidString),
                    .optionalText(item.primaryType?.rawValue),
                    .optionalText(item.previewText),
                    .optionalText(item.source.bundleIdentifier),
                    .optionalText(item.source.applicationName),
                    .double(item.capturedAt.timeIntervalSince1970),
                    .optionalDouble(item.lastUsedAt?.timeIntervalSince1970),
                    .text(item.contentFingerprint),
                    .integer(item.isPinned ? 1 : 0),
                    .optionalText(item.categoryKey)
                ]
            )

            try insertRepresentations(item)
        }
    }

    func update(_ item: ClipboardItem) throws {
        try database.transaction {
            try ensureExists(item.id)

            try database.execute(
                """
                UPDATE entries SET
                    primary_type = ?, preview_text = ?, source_bundle_id = ?, source_name = ?,
                    captured_at = ?, last_used_at = ?, content_fingerprint = ?, is_pinned = ?,
                    category_key = ?
                WHERE id = ?
                """,
                [
                    .optionalText(item.primaryType?.rawValue),
                    .optionalText(item.previewText),
                    .optionalText(item.source.bundleIdentifier),
                    .optionalText(item.source.applicationName),
                    .double(item.capturedAt.timeIntervalSince1970),
                    .optionalDouble(item.lastUsedAt?.timeIntervalSince1970),
                    .text(item.contentFingerprint),
                    .integer(item.isPinned ? 1 : 0),
                    .optionalText(item.categoryKey),
                    .text(item.id.uuidString)
                ]
            )

            try database.execute(
                "DELETE FROM representations WHERE entry_id = ?",
                [.text(item.id.uuidString)]
            )
            try insertRepresentations(item)
        }
    }

    func fetch(id: UUID) throws -> ClipboardItem? {
        let entries = try database.query(
            "SELECT * FROM entries WHERE id = ?",
            [.text(id.uuidString)]
        ) { statement in
            try self.mapEntry(statement)
        }

        guard let entry = entries.first else {
            return nil
        }

        let representations = try fetchRepresentations(for: [id])[id] ?? []
        return entry.withRepresentations(representations)
    }

    func fetchByFingerprint(_ fingerprint: String) throws -> ClipboardItem? {
        let entries = try database.query(
            """
            SELECT * FROM entries
            WHERE content_fingerprint = ?
            ORDER BY captured_at DESC
            LIMIT 1
            """,
            [.text(fingerprint)]
        ) { statement in
            try self.mapEntry(statement)
        }

        guard let entry = entries.first else {
            return nil
        }

        let representations = try fetchRepresentations(for: [entry.id])[entry.id] ?? []
        return entry.withRepresentations(representations)
    }

    func fetchCandidates(filters: SearchFilters) throws -> [ClipboardItem] {
        var conditions: [String] = []
        var bindings: [SQLiteValue] = []

        if !filters.tagNames.isEmpty {
            let placeholders = Array(repeating: "?", count: filters.tagNames.count).joined(separator: ", ")
            conditions.append(
                """
                EXISTS (
                    SELECT 1 FROM entry_tags et
                    JOIN tags t ON t.id = et.tag_id
                    WHERE et.entry_id = e.id AND t.normalized_name IN (\(placeholders))
                )
                """
            )
            bindings.append(contentsOf: filters.tagNames.map {
                SQLiteValue.text(SearchNormalization.tagKey($0))
            })
        }

        if !filters.categoryKeys.isEmpty {
            let placeholders = Array(repeating: "?", count: filters.categoryKeys.count).joined(separator: ", ")
            conditions.append("e.category_key IN (\(placeholders))")
            bindings.append(contentsOf: filters.categoryKeys.sorted().map {
                SQLiteValue.text($0)
            })
        }

        if !filters.collectionIDs.isEmpty {
            let placeholders = Array(repeating: "?", count: filters.collectionIDs.count).joined(separator: ", ")
            conditions.append(
                """
                EXISTS (
                    SELECT 1 FROM entry_collections ec
                    WHERE ec.entry_id = e.id AND ec.collection_id IN (\(placeholders))
                )
                """
            )
            bindings.append(contentsOf: filters.collectionIDs.map {
                SQLiteValue.text($0.uuidString)
            })
        }

        let whereClause = conditions.isEmpty ? "" : " WHERE " + conditions.joined(separator: " AND ")
        let entries = try database.query(
            "SELECT e.* FROM entries e\(whereClause) ORDER BY e.captured_at DESC, e.id DESC",
            bindings
        ) { statement in
            try self.mapEntry(statement)
        }

        let representations = try fetchRepresentations(for: entries.map { $0.id })
        return entries.map { entry in
            entry.withRepresentations(representations[entry.id] ?? [])
        }
    }

    func fetchAll() throws -> [ClipboardItem] {
        let entries = try database.query(
            "SELECT * FROM entries ORDER BY captured_at DESC, id DESC"
        ) { statement in
            try self.mapEntry(statement)
        }

        let representations = try fetchRepresentations(for: entries.map { $0.id })
        return entries.map { entry in
            entry.withRepresentations(representations[entry.id] ?? [])
        }
    }

    func fetchRecent(limit: Int) throws -> [ClipboardItem] {
        guard limit > 0 else {
            return []
        }

        let entries = try database.query(
            "SELECT * FROM entries ORDER BY captured_at DESC, id DESC LIMIT ?",
            [.integer(Int64(limit))]
        ) { statement in
            try self.mapEntry(statement)
        }

        let representations = try fetchRepresentations(for: entries.map { $0.id })
        return entries.map { entry in
            entry.withRepresentations(representations[entry.id] ?? [])
        }
    }

    func delete(id: UUID) throws {
        try database.execute(
            "DELETE FROM entries WHERE id = ?",
            [.text(id.uuidString)]
        )
    }

    func delete(ids: [UUID]) throws {
        guard !ids.isEmpty else {
            return
        }

        try database.transaction {
            let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
            try database.execute(
                "DELETE FROM entries WHERE id IN (\(placeholders))",
                ids.map { SQLiteValue.text($0.uuidString) }
            )
        }
    }

    func deleteAll() throws {
        try database.execute("DELETE FROM entries")
    }

    func updateCategory(_ categoryKey: String?, for ids: [UUID]) throws {
        guard !ids.isEmpty else {
            return
        }

        try database.transaction {
            let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
            var bindings: [SQLiteValue] = [.optionalText(categoryKey)]
            bindings.append(contentsOf: ids.map { SQLiteValue.text($0.uuidString) })
            try database.execute(
                "UPDATE entries SET category_key = ? WHERE id IN (\(placeholders))",
                bindings
            )
        }
    }

    func count() throws -> Int {
        try database.query("SELECT COUNT(*) AS count FROM entries") { statement in
            statement.int("count")
        }.first ?? 0
    }

    func insert(_ item: ClipboardItem, completion: @escaping (Result<Void, AppError>) -> Void) {
        complete({ try self.insert(item) }, completion: completion)
    }

    func fetch(id: UUID, completion: @escaping (Result<ClipboardItem?, AppError>) -> Void) {
        complete({ try self.fetch(id: id) }, completion: completion)
    }

    func fetchRecent(limit: Int, completion: @escaping (Result<[ClipboardItem], AppError>) -> Void) {
        complete({ try self.fetchRecent(limit: limit) }, completion: completion)
    }

    func update(_ item: ClipboardItem, completion: @escaping (Result<Void, AppError>) -> Void) {
        complete({ try self.update(item) }, completion: completion)
    }

    func delete(id: UUID, completion: @escaping (Result<Void, AppError>) -> Void) {
        complete({ try self.delete(id: id) }, completion: completion)
    }

    func deleteAll(completion: @escaping (Result<Void, AppError>) -> Void) {
        complete({ try self.deleteAll() }, completion: completion)
    }

    func count(completion: @escaping (Result<Int, AppError>) -> Void) {
        complete({ try self.count() }, completion: completion)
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

    private func insertRepresentations(_ item: ClipboardItem) throws {
        for (index, representation) in item.representations.enumerated() {
            try database.execute(
                """
                INSERT INTO representations (
                    id, entry_id, pasteboard_type, storage_kind, text_value,
                    attachment_path, byte_count, sort_order
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(representation.id.uuidString),
                    .text(item.id.uuidString),
                    .text(representation.pasteboardType),
                    .text(representation.storageKind.rawValue),
                    .optionalText(representation.textValue),
                    .optionalText(representation.attachmentRelativePath),
                    .integer(Int64(representation.byteCount)),
                    .integer(Int64(index))
                ]
            )
        }
    }

    private func fetchRepresentations(for ids: [UUID]) throws -> [UUID: [ClipboardRepresentation]] {
        guard !ids.isEmpty else {
            return [:]
        }

        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let bindings = ids.map { SQLiteValue.text($0.uuidString) }

        let rows = try database.query(
            """
            SELECT * FROM representations
            WHERE entry_id IN (\(placeholders))
            ORDER BY sort_order ASC
            """,
            bindings
        ) { statement in
            try self.mapRepresentation(statement)
        }

        var grouped: [UUID: [ClipboardRepresentation]] = [:]
        for (entryID, representation) in rows {
            grouped[entryID, default: []].append(representation)
        }
        return grouped
    }

    private func ensureExists(_ id: UUID) throws {
        let existing = try database.query(
            "SELECT COUNT(*) AS count FROM entries WHERE id = ?",
            [.text(id.uuidString)]
        ) { statement in
            statement.int("count")
        }.first ?? 0

        guard existing > 0 else {
            throw AppError.storageFailure(operation: "entry_not_found")
        }
    }

    private func mapEntry(_ statement: SQLiteStatement) throws -> ClipboardItem {
        guard let identifier = statement.string("id"),
              let id = UUID(uuidString: identifier),
              let capturedAt = statement.double("captured_at"),
              let fingerprint = statement.string("content_fingerprint") else {
            throw AppError.storageFailure(operation: "decode_entry")
        }

        let primaryType = statement.string("primary_type").flatMap(ClipboardContentType.init(rawValue:))
        let lastUsedAt = statement.double("last_used_at").map { Date(timeIntervalSince1970: $0) }

        return ClipboardItem(
            id: id,
            primaryType: primaryType,
            previewText: statement.string("preview_text"),
            source: ClipboardSource(
                bundleIdentifier: statement.string("source_bundle_id"),
                applicationName: statement.string("source_name")
            ),
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: fingerprint,
            representations: [],
            isPinned: statement.int("is_pinned") != 0,
            categoryKey: statement.string("category_key"),
            lastUsedAt: lastUsedAt
        )
    }

    private func mapRepresentation(
        _ statement: SQLiteStatement
    ) throws -> (UUID, ClipboardRepresentation) {
        guard let identifier = statement.string("id"),
              let representationID = UUID(uuidString: identifier),
              let entryIdentifier = statement.string("entry_id"),
              let entryID = UUID(uuidString: entryIdentifier),
              let pasteboardType = statement.string("pasteboard_type"),
              let storageKindValue = statement.string("storage_kind"),
              let storageKind = ClipboardRepresentation.StorageKind(rawValue: storageKindValue) else {
            throw AppError.storageFailure(operation: "decode_representation")
        }

        let representation = ClipboardRepresentation(
            id: representationID,
            pasteboardType: pasteboardType,
            storageKind: storageKind,
            textValue: statement.string("text_value"),
            attachmentRelativePath: statement.string("attachment_path"),
            byteCount: statement.int("byte_count")
        )

        return (entryID, representation)
    }
}

private extension ClipboardItem {
    func withRepresentations(_ representations: [ClipboardRepresentation]) -> ClipboardItem {
        ClipboardItem(
            id: id,
            primaryType: primaryType,
            previewText: previewText,
            source: source,
            capturedAt: capturedAt,
            contentFingerprint: contentFingerprint,
            representations: representations,
            isPinned: isPinned,
            categoryKey: categoryKey,
            lastUsedAt: lastUsedAt
        )
    }
}
