import AppKit

protocol ManagerHistoryProviding: AnyObject {
    func allItems() throws -> [ClipboardItem]
    func setPinned(_ isPinned: Bool, for id: UUID) throws
    func remove(id: UUID) throws
    func remove(ids: [UUID]) throws
    func clearAll() throws
    func setCategory(_ categoryKey: String?, for ids: [UUID]) throws
}

extension ClipboardHistoryService: ManagerHistoryProviding {}
