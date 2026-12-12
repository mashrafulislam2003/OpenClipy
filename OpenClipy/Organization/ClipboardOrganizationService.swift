import Foundation

final class ClipboardOrganizationService {
    private let store: OrganizationStoring
    private let events: EventPublishing?
    private let now: () -> Date

    private let maximumNameLength = 60

    init(
        store: OrganizationStoring,
        events: EventPublishing? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.events = events
        self.now = now
    }

    func collections() throws -> [ClipboardCollection] {
        try store.fetchCollections()
    }

    func createCollection(named name: String) throws -> ClipboardCollection {
        let trimmed = try validatedName(name)

        let existing = try store.fetchCollections()
        guard !existing.contains(where: {
            $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) else {
            throw AppError.storageFailure(operation: "duplicate_collection")
        }

        let collection = try store.insertCollection(name: trimmed, createdAt: now())
        events?.publish(.historyChanged)
        return collection
    }

    func renameCollection(_ id: UUID, to name: String) throws {
        let trimmed = try validatedName(name)

        let existing = try store.fetchCollections()
        guard !existing.contains(where: {
            $0.id != id
                && $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) else {
            throw AppError.storageFailure(operation: "duplicate_collection")
        }

        try store.renameCollection(id: id, name: trimmed)
        events?.publish(.historyChanged)
    }

    func deleteCollection(_ id: UUID) throws {
        try store.deleteCollection(id: id)
        events?.publish(.historyChanged)
    }

    func addItems(_ itemIDs: [UUID], toCollection collectionID: UUID) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        try store.addItems(itemIDs, toCollection: collectionID)
        events?.publish(.historyChanged)
    }

    func removeItems(_ itemIDs: [UUID], fromCollection collectionID: UUID) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        try store.removeItems(itemIDs, fromCollection: collectionID)
        events?.publish(.historyChanged)
    }

    func tags() throws -> [ClipboardTag] {
        try store.fetchTags()
    }

    func createTag(named name: String) throws -> ClipboardTag {
        let trimmed = try validatedName(name)
        let normalized = SearchNormalization.tagKey(trimmed)

        let existing = try store.fetchTags()
        guard !existing.contains(where: { $0.normalizedName == normalized }) else {
            throw AppError.storageFailure(operation: "duplicate_tag")
        }

        let tag = try store.insertTag(name: trimmed, normalizedName: normalized, colorToken: nil)
        events?.publish(.historyChanged)
        return tag
    }

    func renameTag(_ id: UUID, to name: String) throws {
        let trimmed = try validatedName(name)
        let normalized = SearchNormalization.tagKey(trimmed)

        let existing = try store.fetchTags()
        guard !existing.contains(where: { $0.id != id && $0.normalizedName == normalized }) else {
            throw AppError.storageFailure(operation: "duplicate_tag")
        }

        try store.renameTag(id: id, name: trimmed, normalizedName: normalized)
        events?.publish(.historyChanged)
    }

    func deleteTag(_ id: UUID) throws {
        try store.deleteTag(id: id)
        events?.publish(.historyChanged)
    }

    func assignTag(_ tagID: UUID, toItems itemIDs: [UUID]) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        try store.assignTag(tagID, itemIDs: itemIDs)
        events?.publish(.historyChanged)
    }

    func unassignTag(_ tagID: UUID, fromItems itemIDs: [UUID]) throws {
        guard !itemIDs.isEmpty else {
            return
        }
        try store.unassignTag(tagID, itemIDs: itemIDs)
        events?.publish(.historyChanged)
    }

    private func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximumNameLength else {
            throw AppError.storageFailure(operation: "invalid_name")
        }
        return trimmed
    }
}
