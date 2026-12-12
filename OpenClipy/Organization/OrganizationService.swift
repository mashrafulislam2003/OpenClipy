import Foundation

protocol Classifying {
    func category(for item: ClipboardItem) -> ClipboardCategory?
}
