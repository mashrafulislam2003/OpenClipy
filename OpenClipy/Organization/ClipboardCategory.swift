import Foundation

struct ClipboardCategory: Equatable, Hashable {
    let key: String
    let displayName: String

    init(key: String, displayName: String) {
        self.key = key
        self.displayName = displayName
    }
}
