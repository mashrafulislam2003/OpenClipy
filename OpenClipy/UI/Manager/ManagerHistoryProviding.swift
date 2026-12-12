import AppKit

protocol ManagerHistoryProviding: AnyObject {
    func allItems() throws -> [ClipboardItem]
    func setPinned(_ isPinned: Bool, for id: UUID) throws
    func remove(id: UUID) throws
    func remove(ids: [UUID]) throws
    func clearAll() throws
}

extension ClipboardHistoryService: ManagerHistoryProviding {}
