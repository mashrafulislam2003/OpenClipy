import Foundation

protocol HistoryStore: AnyObject {
    func insert(_ item: ClipboardItem) throws
    func update(_ item: ClipboardItem) throws
    func fetch(id: UUID) throws -> ClipboardItem?
    func fetchByFingerprint(_ fingerprint: String) throws -> ClipboardItem?
    func fetchAll() throws -> [ClipboardItem]
    func fetchRetentionCandidates() throws -> [ClipboardItem]
    func fetchRecent(limit: Int) throws -> [ClipboardItem]
    func delete(id: UUID) throws
    func delete(ids: [UUID]) throws
    func deleteAll() throws
    func count() throws -> Int
    func updateCategory(_ categoryKey: String?, for ids: [UUID]) throws
    func updateNotes(_ notes: String?, for id: UUID) throws
    func updateShortcut(_ shortcut: HotKey?, for id: UUID) throws
}
