import Foundation

protocol PopupHistoryProviding: AnyObject {
    func recentItems(limit: Int) throws -> [ClipboardItem]
}

extension ClipboardHistoryService: PopupHistoryProviding {}
