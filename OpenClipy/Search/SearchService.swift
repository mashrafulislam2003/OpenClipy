import Foundation

struct SearchQuery: Equatable {
    let text: String
    var filters: SearchFilters

    init(text: String, filters: SearchFilters = SearchFilters()) {
        self.text = text
        self.filters = filters
    }

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isEmpty: Bool {
        trimmedText.isEmpty
    }
}

protocol Searching: AnyObject {
    func search(
        _ query: SearchQuery,
        limit: Int,
        completion: @escaping (Result<[ClipboardItem], AppError>) -> Void
    )
}

protocol ClipboardSearching: AnyObject {
    func search(_ query: SearchQuery, limit: Int) throws -> [ClipboardItem]
}
