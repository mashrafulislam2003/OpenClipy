import Foundation

protocol HistoryRepository: AnyObject {
    func fetchRecent(limit: Int, completion: @escaping (Result<[ClipboardItem], AppError>) -> Void)
    func fetch(id: UUID, completion: @escaping (Result<ClipboardItem?, AppError>) -> Void)
    func insert(_ item: ClipboardItem, completion: @escaping (Result<Void, AppError>) -> Void)
    func update(_ item: ClipboardItem, completion: @escaping (Result<Void, AppError>) -> Void)
    func delete(id: UUID, completion: @escaping (Result<Void, AppError>) -> Void)
    func deleteAll(completion: @escaping (Result<Void, AppError>) -> Void)
    func count(completion: @escaping (Result<Int, AppError>) -> Void)
}

protocol HistoryServicing: AnyObject {
    func record(
        snapshot: ClipboardSnapshotItem,
        completion: @escaping (Result<ClipboardItem, AppError>) -> Void
    )
    func recentItems(
        limit: Int,
        completion: @escaping (Result<[ClipboardItem], AppError>) -> Void
    )
    func setPinned(
        _ isPinned: Bool,
        for id: UUID,
        completion: @escaping (Result<Void, AppError>) -> Void
    )
    func remove(id: UUID, completion: @escaping (Result<Void, AppError>) -> Void)
}
