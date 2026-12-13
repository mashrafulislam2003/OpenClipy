import Foundation

final class SQLiteHistoryRepository: HistoryRepository, HistoryStore, SearchCandidatesProviding, OrganizationStoring {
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
                    captured_at, last_used_at, content_fingerprint, is_pinned, category_key,
                    notes, image_width, image_height, file_is_directory, file_extension,
                    file_size, is_screenshot, shortcut_key_code, shortcut_modifiers
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
                    .optionalText(item.categoryKey),
                    .optionalText(item.notes),
                    .optionalInteger(item.imageWidth.map(Int64.init)),
                    .optionalInteger(item.imageHeight.map(Int64.init)),
                    .optionalInteger(item.fileMetadata.map { $0.isDirectory ? 1 : 0 }),
                    .optionalText(item.fileMetadata?.fileExtension),
                    .optionalInteger(item.fileMetadata?.byteCount),
                    .integer(item.isScreenshot ? 1 : 0),
                    .optionalInteger(item.shortcut.map { Int64($0.keyCode) }),
                    .optionalInteger(item.shortcut.map { Int64($0.modifiers) })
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
                    category_key = ?, notes = ?, image_width = ?, image_height = ?,
                    file_is_directory = ?, file_extension = ?, file_size = ?,
                    is_screenshot = ?, shortcut_key_code = ?, shortcut_modifiers = ?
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
                    .optionalText(item.notes),
                    .optionalInteger(item.imageWidth.map(Int64.init)),
                    .optionalInteger(item.imageHeight.map(Int64.init)),
                    .optionalInteger(item.fileMetadata.map { $0.isDirectory ? 1 : 0 }),
                    .optionalText(item.fileMetadata?.fileExtension),
                    .optionalInteger(item.fileMetadata?.byteCount),
                    .integer(item.isScreenshot ? 1 : 0),
                    .optionalInteger(item.shortcut.map { Int64($0.keyCode) }),
                    .optionalInteger(item.shortcut.map { Int64($0.modifiers) }),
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
        return try attachOrganization(to: [entry.withRepresentations(representations)]).first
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
        return try attachOrganization(to: [entry.withRepresentations(representations)]).first
    }

    func fetchRetentionCandidates() throws -> [ClipboardItem] {
        try database.query("SELECT * FROM entries") { statement in
            try self.mapEntry(statement)
        }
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
        return try attachOrganization(to: entries)
    }

    func fetchItems(ids: [UUID]) throws -> [ClipboardItem] {
        guard !ids.isEmpty else {
            return []
        }

        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let entries = try database.query(
            "SELECT * FROM entries WHERE id IN (\(placeholders))",
            ids.map { SQLiteValue.text($0.uuidString) }
        ) { statement in
            try self.mapEntry(statement)
        }

        let representations = try fetchRepresentations(for: entries.map { $0.id })
        let hydrated = try attachOrganization(to: entries.map { entry in
            entry.withRepresentations(representations[entry.id] ?? [])
        })

        let map = Dictionary(uniqueKeysWithValues: hydrated.map { ($0.id, $0) })
        return ids.compactMap { map[$0] }
    }

    func fetchAll() throws -> [ClipboardItem] {
        let entries = try database.query(
            "SELECT * FROM entries ORDER BY captured_at DESC, id DESC"
        ) { statement in
            try self.mapEntry(statement)
        }

        let representations = try fetchRepresentations(for: entries.map { $0.id })
        let items = entries.map { entry in
            entry.withRepresentations(representations[entry.id] ?? [])
        }
        return try attachOrganization(to: items)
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
        let items = entries.map { entry in
            entry.withRepresentations(representations[entry.id] ?? [])
        }
        return try attachOrganization(to: items)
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

    func updateNotes(_ notes: String?, for id: UUID) throws {
        try ensureExists(id)
        try database.execute(
            "UPDATE entries SET notes = ? WHERE id = ?",
            [.optionalText(notes), .text(id.uuidString)]
        )
    }

    func updateShortcut(_ shortcut: HotKey?, for id: UUID) throws {
        try ensureExists(id)
        try database.execute(
            "UPDATE entries SET shortcut_key_code = ?, shortcut_modifiers = ? WHERE id = ?",
            [
                .optionalInteger(shortcut.map { Int64($0.keyCode) }),
                .optionalInteger(shortcut.map { Int64($0.modifiers) }),
                .text(id.uuidString)
            ]
        )
    }

    func fetchCollections() throws -> [ClipboardCollection] {
        try database.query(
            "SELECT * FROM collections ORDER BY sort_order ASC, name COLLATE NOCASE ASC"
        ) { statement in
            guard let identifier = statement.string("id"),
                  let id = UUID(uuidString: identifier),
                  let name = statement.string("name"),
                  let createdAt = statement.double("created_at") else {
                throw AppError.storageFailure(operation: "decode_collection")
            }
            return ClipboardCollection(
                id: id,
                name: name,
                createdAt: Date(timeIntervalSince1970: createdAt),
                sortOrder: statement.int("sort_order")
            )
        }
    }

    func insertCollection(name: String, createdAt: Date) throws -> ClipboardCollection {
        let collection = ClipboardCollection(
            id: UUID(),
            name: name,
            createdAt: createdAt,
            sortOrder: 0
        )
        try database.execute(
            "INSERT INTO collections (id, name, created_at, sort_order) VALUES (?, ?, ?, ?)",
            [
                .text(collection.id.uuidString),
                .text(name),
                .double(createdAt.timeIntervalSince1970),
                .integer(0)
            ]
        )
        return collection
    }

    func renameCollection(id: UUID, name: String) throws {
        try database.execute(
            "UPDATE collections SET name = ? WHERE id = ?",
            [.text(name), .text(id.uuidString)]
        )
    }

    func deleteCollection(id: UUID) throws {
        try database.execute(
            "DELETE FROM collections WHERE id = ?",
            [.text(id.uuidString)]
        )
    }

    func addItems(_ itemIDs: [UUID], toCollection collectionID: UUID) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        try database.transaction {
            for itemID in itemIDs {
                try database.execute(
                    "INSERT OR IGNORE INTO entry_collections (entry_id, collection_id) VALUES (?, ?)",
                    [.text(itemID.uuidString), .text(collectionID.uuidString)]
                )
            }
        }
    }

    func removeItems(_ itemIDs: [UUID], fromCollection collectionID: UUID) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        let placeholders = Array(repeating: "?", count: itemIDs.count).joined(separator: ", ")
        var bindings: [SQLiteValue] = [.text(collectionID.uuidString)]
        bindings.append(contentsOf: itemIDs.map { SQLiteValue.text($0.uuidString) })
        try database.execute(
            "DELETE FROM entry_collections WHERE collection_id = ? AND entry_id IN (\(placeholders))",
            bindings
        )
    }

    func fetchTags() throws -> [ClipboardTag] {
        try database.query("SELECT * FROM tags ORDER BY name COLLATE NOCASE ASC") { statement in
            guard let identifier = statement.string("id"),
                  let id = UUID(uuidString: identifier),
                  let name = statement.string("name"),
                  let normalizedName = statement.string("normalized_name") else {
                throw AppError.storageFailure(operation: "decode_tag")
            }
            return ClipboardTag(
                id: id,
                name: name,
                normalizedName: normalizedName,
                colorToken: statement.string("color_token")
            )
        }
    }

    func insertTag(name: String, normalizedName: String, colorToken: String?) throws -> ClipboardTag {
        let tag = ClipboardTag(
            id: UUID(),
            name: name,
            normalizedName: normalizedName,
            colorToken: colorToken
        )
        try database.execute(
            "INSERT INTO tags (id, name, normalized_name, color_token) VALUES (?, ?, ?, ?)",
            [
                .text(tag.id.uuidString),
                .text(name),
                .text(normalizedName),
                .optionalText(colorToken)
            ]
        )
        return tag
    }

    func renameTag(id: UUID, name: String, normalizedName: String) throws {
        try database.execute(
            "UPDATE tags SET name = ?, normalized_name = ? WHERE id = ?",
            [.text(name), .text(normalizedName), .text(id.uuidString)]
        )
    }

    func deleteTag(id: UUID) throws {
        try database.execute(
            "DELETE FROM tags WHERE id = ?",
            [.text(id.uuidString)]
        )
    }

    func assignTag(_ tagID: UUID, itemIDs: [UUID]) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        try database.transaction {
            for itemID in itemIDs {
                try database.execute(
                    "INSERT OR IGNORE INTO entry_tags (entry_id, tag_id) VALUES (?, ?)",
                    [.text(itemID.uuidString), .text(tagID.uuidString)]
                )
            }
        }
    }

    func unassignTag(_ tagID: UUID, itemIDs: [UUID]) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        let placeholders = Array(repeating: "?", count: itemIDs.count).joined(separator: ", ")
        var bindings: [SQLiteValue] = [.text(tagID.uuidString)]
        bindings.append(contentsOf: itemIDs.map { SQLiteValue.text($0.uuidString) })
        try database.execute(
            "DELETE FROM entry_tags WHERE tag_id = ? AND entry_id IN (\(placeholders))",
            bindings
        )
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
        let fileIsDirectory = statement.isNull("file_is_directory")
            ? nil
            : statement.int("file_is_directory") != 0
        let fileExtension = statement.string("file_extension")
        let fileSize = statement.isNull("file_size") ? nil : statement.int64("file_size")
        let fileMetadata = (fileIsDirectory == nil && fileExtension == nil && fileSize == nil)
            ? nil
            : ClipboardFileMetadata(
                isDirectory: fileIsDirectory ?? false,
                fileExtension: fileExtension,
                byteCount: fileSize
            )
        let shortcut: HotKey? = statement.isNull("shortcut_key_code")
            || statement.isNull("shortcut_modifiers")
            ? nil
            : HotKey(
                keyCode: UInt32(statement.int64("shortcut_key_code")),
                modifiers: UInt32(statement.int64("shortcut_modifiers"))
            )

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
            lastUsedAt: lastUsedAt,
            notes: statement.string("notes"),
            imageWidth: statement.isNull("image_width") ? nil : statement.int("image_width"),
            imageHeight: statement.isNull("image_height") ? nil : statement.int("image_height"),
            fileMetadata: fileMetadata,
            isScreenshot: statement.int("is_screenshot") != 0,
            shortcut: shortcut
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

extension SQLiteHistoryRepository {
    private func attachOrganization(to items: [ClipboardItem]) throws -> [ClipboardItem] {
        guard !items.isEmpty else {
            return []
        }

        let ids = items.map { $0.id }
        let collections = try fetchCollectionIDs(for: ids)
        let tags = try fetchTagIDs(for: ids)

        return items.map { item in
            item.withOrganization(
                collections: collections[item.id] ?? [],
                tags: tags[item.id] ?? []
            )
        }
    }

    private func fetchCollectionIDs(for ids: [UUID]) throws -> [UUID: [UUID]] {
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let rows = try database.query(
            "SELECT entry_id, collection_id FROM entry_collections WHERE entry_id IN (\(placeholders))",
            ids.map { SQLiteValue.text($0.uuidString) }
        ) { statement in
            (statement.string("entry_id"), statement.string("collection_id"))
        }

        var grouped: [UUID: [UUID]] = [:]
        for (entry, collection) in rows {
            guard let entryString = entry,
                  let collectionString = collection,
                  let entryID = UUID(uuidString: entryString),
                  let collectionID = UUID(uuidString: collectionString) else {
                continue
            }
            grouped[entryID, default: []].append(collectionID)
        }

        for key in grouped.keys {
            grouped[key]?.sort { $0.uuidString < $1.uuidString }
        }
        return grouped
    }

    private func fetchTagIDs(for ids: [UUID]) throws -> [UUID: [UUID]] {
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let rows = try database.query(
            "SELECT entry_id, tag_id FROM entry_tags WHERE entry_id IN (\(placeholders))",
            ids.map { SQLiteValue.text($0.uuidString) }
        ) { statement in
            (statement.string("entry_id"), statement.string("tag_id"))
        }

        var grouped: [UUID: [UUID]] = [:]
        for (entry, tag) in rows {
            guard let entryString = entry,
                  let tagString = tag,
                  let entryID = UUID(uuidString: entryString),
                  let tagID = UUID(uuidString: tagString) else {
                continue
            }
            grouped[entryID, default: []].append(tagID)
        }

        for key in grouped.keys {
            grouped[key]?.sort { $0.uuidString < $1.uuidString }
        }
        return grouped
    }
}

private extension ClipboardItem {
    func withOrganization(collections: [UUID], tags: [UUID]) -> ClipboardItem {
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
            lastUsedAt: lastUsedAt,
            collectionIDs: collections,
            tagIDs: tags,
            notes: notes,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            fileMetadata: fileMetadata,
            isScreenshot: isScreenshot,
            shortcut: shortcut
        )
    }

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
            lastUsedAt: lastUsedAt,
            collectionIDs: collectionIDs,
            tagIDs: tagIDs,
            notes: notes,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            fileMetadata: fileMetadata,
            isScreenshot: isScreenshot,
            shortcut: shortcut
        )
    }
}
