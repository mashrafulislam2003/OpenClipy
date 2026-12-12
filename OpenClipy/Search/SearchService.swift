import Foundation

struct SearchQuery: Equatable {
    let text: String

    init(text: String) {
        self.text = text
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
