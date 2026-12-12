import Foundation
import os.log

enum LogLevel: Int, Comparable, CaseIterable {
    case debug = 0
    case info = 1
    case warning = 2
    case error = 3

    static func < (lhs: LogLevel, rhs: LogLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

enum LogValue: Equatable {
    case count(Int)
    case identifier(String)
    case flag(Bool)
    case duration(TimeInterval)

    var stringValue: String {
        switch self {
        case .count(let value):
            return String(value)
        case .identifier(let value):
            return value
        case .flag(let value):
            return value ? "true" : "false"
        case .duration(let value):
            return String(format: "%.3fs", value)
        }
    }
}

struct LogEvent: Equatable {
    let category: String
    let name: String
    let level: LogLevel
    let values: [String: LogValue]

    init(
        category: String,
        name: String,
        level: LogLevel = .info,
        values: [String: LogValue] = [:]
    ) {
        self.category = category
        self.name = name
        self.level = level
        self.values = values
    }

    func formattedMessage() -> String {
        guard !values.isEmpty else {
            return name
        }

        let pairs = values.keys.sorted().map { key in
            "\(key)=\(values[key]?.stringValue ?? "")"
        }
        return name + " " + pairs.joined(separator: " ")
    }
}

protocol Logging: AnyObject {
    func log(_ event: LogEvent)
}

final class OSLogLogger: Logging {
    private let subsystem: String

    init(subsystem: String) {
        self.subsystem = subsystem
    }

    func log(_ event: LogEvent) {
        let log = OSLog(subsystem: subsystem, category: event.category)
        os_log("%{public}@", log: log, type: event.level.osLogType, event.formattedMessage())
    }
}

private extension LogLevel {
    var osLogType: OSLogType {
        switch self {
        case .debug:
            return .debug
        case .info:
            return .info
        case .warning:
            return .default
        case .error:
            return .error
        }
    }
}
