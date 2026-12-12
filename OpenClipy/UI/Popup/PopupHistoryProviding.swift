import Foundation

protocol PopupHistoryProviding: AnyObject {
    func recentItems(limit: Int) throws -> [ClipboardItem]
}

protocol PopupItemActioning: AnyObject {
    func setPinned(_ isPinned: Bool, for itemID: UUID) throws
    func remove(itemID: UUID) throws
}

extension ClipboardHistoryService: PopupHistoryProviding {}

extension ClipboardHistoryService: PopupItemActioning {
    func remove(itemID: UUID) throws {
        try remove(id: itemID)
    }
}
