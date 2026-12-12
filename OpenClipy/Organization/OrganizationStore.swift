import Foundation

protocol OrganizationStoring: AnyObject {
    func fetchCollections() throws -> [ClipboardCollection]
    func insertCollection(name: String, createdAt: Date) throws -> ClipboardCollection
    func renameCollection(id: UUID, name: String) throws
    func deleteCollection(id: UUID) throws
    func addItems(_ itemIDs: [UUID], toCollection collectionID: UUID) throws
    func removeItems(_ itemIDs: [UUID], fromCollection collectionID: UUID) throws

    func fetchTags() throws -> [ClipboardTag]
    func insertTag(name: String, normalizedName: String, colorToken: String?) throws -> ClipboardTag
    func renameTag(id: UUID, name: String, normalizedName: String) throws
    func deleteTag(id: UUID) throws
    func assignTag(_ tagID: UUID, itemIDs: [UUID]) throws
    func unassignTag(_ tagID: UUID, itemIDs: [UUID]) throws
}
