import Foundation

protocol PopupHistoryProviding: AnyObject {
    func recentItems(limit: Int) throws -> [ClipboardItem]
    func clearAll() throws
}

protocol PopupItemActioning: AnyObject {
    func setPinned(_ isPinned: Bool, for itemID: UUID) throws
    func remove(itemID: UUID) throws
}

protocol PopupTagProviding: AnyObject {
    func tags() throws -> [ClipboardTag]
}

protocol PopupItemImporting: AnyObject {
    @discardableResult
    func record(snapshot: ClipboardSnapshotItem) throws -> ClipboardItem
}

extension ClipboardHistoryService: PopupHistoryProviding {}
extension ClipboardOrganizationService: PopupTagProviding {}
extension ClipboardHistoryService: PopupItemImporting {}

extension ClipboardHistoryService: PopupItemActioning {
    func remove(itemID: UUID) throws {
        try remove(id: itemID)
    }
}
