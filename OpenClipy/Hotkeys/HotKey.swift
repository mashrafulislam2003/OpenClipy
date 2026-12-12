import Foundation

struct HotKey: Equatable, Hashable {
    static let command: UInt32 = 1 << 8
    static let shift: UInt32 = 1 << 9
    static let option: UInt32 = 1 << 11
    static let control: UInt32 = 1 << 12

    let keyCode: UInt32
    let modifiers: UInt32

    init(keyCode: UInt32, modifiers: UInt32 = 0) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

enum HotKeyError: Error, Equatable {
    case invalidCombination
    case registrationConflict
}

protocol GlobalHotKeyManaging: AnyObject {
    var isRegistered: Bool { get }

    func register(_ hotKey: HotKey) throws
    func unregister()
}
