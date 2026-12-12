import AppKit

protocol ManagerOrganizationProviding: AnyObject {
    func collections() throws -> [ClipboardCollection]
    func tags() throws -> [ClipboardTag]
    func createCollection(named name: String) throws -> ClipboardCollection
    func renameCollection(_ id: UUID, to name: String) throws
    func deleteCollection(_ id: UUID) throws
    func addItems(_ itemIDs: [UUID], toCollection collectionID: UUID) throws
    func removeItems(_ itemIDs: [UUID], fromCollection collectionID: UUID) throws
    func createTag(named name: String) throws -> ClipboardTag
    func renameTag(_ id: UUID, to name: String) throws
    func deleteTag(_ id: UUID) throws
    func assignTag(_ tagID: UUID, toItems itemIDs: [UUID]) throws
    func unassignTag(_ tagID: UUID, fromItems itemIDs: [UUID]) throws
}

extension ClipboardOrganizationService: ManagerOrganizationProviding {}
