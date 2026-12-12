import Foundation

struct ManagerSelection: Equatable {
    let items: [ClipboardItem]

    init(items: [ClipboardItem]) {
        self.items = items
    }

    var count: Int {
        items.count
    }

    var isEmpty: Bool {
        items.isEmpty
    }

    var canCopy: Bool {
        items.count == 1
    }

    var canModify: Bool {
        !items.isEmpty
    }

    var allPinned: Bool {
        !items.isEmpty && items.allSatisfy { $0.isPinned }
    }

    var pinActionTitle: String {
        allPinned ? "Unpin" : "Pin"
    }

    var summary: String {
        guard !items.isEmpty else {
            return ""
        }
        return items.count == 1 ? "1 selected" : "\(items.count) selected"
    }

    var singleItem: ClipboardItem? {
        items.count == 1 ? items[0] : nil
    }
}
