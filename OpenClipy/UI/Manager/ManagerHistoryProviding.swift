import AppKit

protocol ClipboardDropping: AnyObject {
    @discardableResult
    func record(snapshot: ClipboardSnapshotItem) throws -> ClipboardItem
}

protocol ManagerHistoryProviding: AnyObject {
    func allItems() throws -> [ClipboardItem]
    func setPinned(_ isPinned: Bool, for id: UUID) throws
    func remove(id: UUID) throws
    func remove(ids: [UUID]) throws
    func clearAll() throws
    func setCategory(_ categoryKey: String?, for ids: [UUID]) throws
    func editText(_ text: String, for id: UUID) throws -> ClipboardItem
    func setNotes(_ notes: String?, for id: UUID) throws
    func setShortcut(_ shortcut: HotKey?, for id: UUID) throws
}

extension ClipboardHistoryService: ManagerHistoryProviding {}
extension ClipboardHistoryService: ClipboardDropping {}
