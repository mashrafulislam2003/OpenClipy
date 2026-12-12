import Foundation

final class ClipboardSearchService: Searching, ClipboardSearching {
    private let store: SearchCandidatesProviding
    private let workQueue: DispatchQueue
    private let callbackQueue: DispatchQueue

    init(
        store: SearchCandidatesProviding,
        callbackQueue: DispatchQueue = .main
    ) {
        self.store = store
        self.workQueue = DispatchQueue(label: "org.openclipy.search.service")
        self.callbackQueue = callbackQueue
    }

    func search(_ query: SearchQuery, limit: Int) throws -> [ClipboardItem] {
        guard limit > 0 else {
            return []
        }

        let candidates = try store.fetchCandidates(filters: query.filters)
        let matched = SearchMatcher.search(candidates, query: query, limit: limit)
        let ids = matched.map { $0.id }

        guard !ids.isEmpty else {
            return []
        }

        return try store.fetchItems(ids: ids)
    }

    func search(
        _ query: SearchQuery,
        limit: Int,
        completion: @escaping (Result<[ClipboardItem], AppError>) -> Void
    ) {
        workQueue.async {
            let result: Result<[ClipboardItem], AppError>
            do {
                result = .success(try self.search(query, limit: limit))
            } catch let error as AppError {
                result = .failure(error)
            } catch {
                result = .failure(.storageFailure(operation: "search_history"))
            }

            self.callbackQueue.async {
                completion(result)
            }
        }
    }
}
