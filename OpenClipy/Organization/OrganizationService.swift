import Foundation

protocol Classifying {
    func classification(for item: ClipboardItem) -> CategoryClassification
}
