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


enum HotKeyKeyNames {
    private static let names: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
        8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
        16: "Y", 17: "T", 32: "U", 34: "I", 31: "O", 35: "P", 37: "L",
        38: "J", 40: "K", 45: "N", 46: "M",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6",
        26: "7", 28: "8", 25: "9", 29: "0",
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc",
        115: "↖", 116: "⇞", 119: "↘", 121: "⇟",
        117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑"
    ]

    static func name(for keyCode: UInt32) -> String {
        names[keyCode] ?? "Key\(keyCode)"
    }
}

extension HotKey {
    var displayString: String {
        var result = ""

        if modifiers & HotKey.control != 0 {
            result += "⌃"
        }
        if modifiers & HotKey.option != 0 {
            result += "⌥"
        }
        if modifiers & HotKey.shift != 0 {
            result += "⇧"
        }
        if modifiers & HotKey.command != 0 {
            result += "⌘"
        }

        return result + HotKeyKeyNames.name(for: keyCode)
    }
}
