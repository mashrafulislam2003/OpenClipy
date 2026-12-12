import Foundation

protocol PopupPresenting: AnyObject {
    var isVisible: Bool { get }

    func show()
    func hide()
}
