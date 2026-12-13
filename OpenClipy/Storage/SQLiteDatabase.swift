import Foundation
import SQLite3

let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum SQLiteValue {
    case null
    case integer(Int64)
    case double(Double)
    case text(String)
    case blob(Data)

    static func optionalText(_ value: String?) -> SQLiteValue {
        value.map(SQLiteValue.text) ?? .null
    }

    static func optionalDouble(_ value: Double?) -> SQLiteValue {
        value.map(SQLiteValue.double) ?? .null
    }

    static func optionalInteger(_ value: Int64?) -> SQLiteValue {
        value.map(SQLiteValue.integer) ?? .null
    }
}

final class SQLiteStatement {
    private var handle: OpaquePointer?
    private var columnIndexes: [String: Int32] = [:]

    init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit {
        close()
    }

    func close() {
        if let handle = handle {
            sqlite3_finalize(handle)
            self.handle = nil
        }
    }

    func bind(_ values: [SQLiteValue]) throws {
        guard let handle = handle else {
            throw AppError.storageFailure(operation: "statement_closed")
        }

        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let result: Int32

            switch value {
            case .null:
                result = sqlite3_bind_null(handle, index)
            case .integer(let number):
                result = sqlite3_bind_int64(handle, index, number)
            case .double(let number):
                result = sqlite3_bind_double(handle, index, number)
            case .text(let text):
                result = text.withCString { pointer in
                    sqlite3_bind_text(handle, index, pointer, -1, sqliteTransient)
                }
            case .blob(let data):
                result = data.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(handle, index, buffer.baseAddress, Int32(data.count), sqliteTransient)
                }
            }

            guard result == SQLITE_OK else {
                throw AppError.storageFailure(operation: "sqlite_bind")
            }
        }
    }

    func step() throws -> Bool {
        guard let handle = handle else {
            throw AppError.storageFailure(operation: "statement_closed")
        }

        switch sqlite3_step(handle) {
        case SQLITE_ROW:
            return true
        case SQLITE_DONE:
            return false
        default:
            throw AppError.storageFailure(operation: "sqlite_step")
        }
    }

    func isNull(_ column: String) -> Bool {
        guard let handle = handle, let index = columnIndex(column) else {
            return true
        }
        return sqlite3_column_type(handle, index) == SQLITE_NULL
    }

    func int(_ column: String) -> Int {
        Int(int64(column))
    }

    func int64(_ column: String) -> Int64 {
        guard let handle = handle, let index = columnIndex(column) else {
            return 0
        }
        return sqlite3_column_int64(handle, index)
    }

    func double(_ column: String) -> Double? {
        guard !isNull(column), let handle = handle, let index = columnIndex(column) else {
            return nil
        }
        return sqlite3_column_double(handle, index)
    }

    func string(_ column: String) -> String? {
        guard let handle = handle, let index = columnIndex(column) else {
            return nil
        }
        guard let pointer = sqlite3_column_text(handle, index) else {
            return nil
        }
        return String(cString: pointer)
    }

    func data(_ column: String) -> Data? {
        guard let handle = handle, let index = columnIndex(column) else {
            return nil
        }
        let count = Int(sqlite3_column_bytes(handle, index))
        guard count > 0, let pointer = sqlite3_column_blob(handle, index) else {
            return nil
        }
        return Data(bytes: pointer, count: count)
    }

    private func columnIndex(_ column: String) -> Int32? {
        if let cached = columnIndexes[column] {
            return cached
        }

        guard let handle = handle else {
            return nil
        }

        let count = sqlite3_column_count(handle)
        for index in 0..<count {
            guard let name = sqlite3_column_name(handle, index) else {
                continue
            }
            let identifier = String(cString: name)
            columnIndexes[identifier] = index
            if identifier == column {
                return index
            }
        }

        return nil
    }
}

final class SQLiteDatabase {
    private let queue: DispatchQueue
    private let queueKey = DispatchSpecificKey<Void>()
    private var handle: OpaquePointer?

    init(path: String) throws {
        queue = DispatchQueue(label: "org.openclipy.storage.sqlite.\(UUID().uuidString)")
        queue.setSpecific(key: queueKey, value: ())

        var opened: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(path, &opened, flags, nil)

        guard result == SQLITE_OK, let database = opened else {
            if let opened = opened {
                sqlite3_close(opened)
            }
            throw AppError.storageFailure(operation: "open_database")
        }

        handle = database
        sqlite3_busy_timeout(database, 2000)

        try execute("PRAGMA foreign_keys = ON")
        try execute("PRAGMA journal_mode = WAL")
        try execute("PRAGMA synchronous = NORMAL")

        SQLiteDatabase.restrictPermissions(ofDatabaseAt: path)
    }

    static func restrictPermissions(ofDatabaseAt path: String) {
        let fileManager = FileManager.default
        for suffix in ["", "-wal", "-shm"] {
            let file = path + suffix
            guard fileManager.fileExists(atPath: file) else {
                continue
            }
            try? fileManager.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: file
            )
        }
    }

    deinit {
        if let handle = handle {
            sqlite3_close(handle)
            self.handle = nil
        }
    }

    func close() {
        sync {
            if let handle = handle {
                sqlite3_close(handle)
                self.handle = nil
            }
        }
    }

    func execute(_ sql: String) throws {
        try sync {
            try executeUnsafe(sql)
        }
    }

    func execute(_ sql: String, _ values: [SQLiteValue]) throws {
        try sync {
            let statement = try prepareUnsafe(sql)
            defer { statement.close() }
            try statement.bind(values)
            while try statement.step() {}
        }
    }

    func query<T>(
        _ sql: String,
        _ values: [SQLiteValue] = [],
        map: (SQLiteStatement) throws -> T
    ) throws -> [T] {
        try sync {
            let statement = try prepareUnsafe(sql)
            defer { statement.close() }
            try statement.bind(values)

            var rows: [T] = []
            while try statement.step() {
                rows.append(try map(statement))
            }
            return rows
        }
    }

    func userVersion() throws -> Int32 {
        try sync {
            let statement = try prepareUnsafe("PRAGMA user_version")
            defer { statement.close() }
            guard try statement.step() else {
                return 0
            }
            return Int32(statement.int64("user_version"))
        }
    }

    func setUserVersion(_ version: Int32) throws {
        try execute("PRAGMA user_version = \(version)")
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try sync {
            if sqlite3_get_autocommit(handle) == 0 {
                return try body()
            }

            try executeUnsafe("BEGIN IMMEDIATE")
            do {
                let value = try body()
                try executeUnsafe("COMMIT")
                return value
            } catch {
                try? executeUnsafe("ROLLBACK")
                throw error
            }
        }
    }

    private func sync<T>(_ body: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return try body()
        }
        return try queue.sync(execute: body)
    }

    private func executeUnsafe(_ sql: String) throws {
        guard let handle = handle else {
            throw AppError.storageFailure(operation: "database_closed")
        }

        var errorMessage: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(handle, sql, nil, nil, &errorMessage)
        if result != SQLITE_OK {
            sqlite3_free(errorMessage)
            throw AppError.storageFailure(operation: "sqlite_exec")
        }
    }

    private func prepareUnsafe(_ sql: String) throws -> SQLiteStatement {
        guard let handle = handle else {
            throw AppError.storageFailure(operation: "database_closed")
        }

        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let prepared = statement else {
            throw AppError.storageFailure(operation: "sqlite_prepare")
        }

        return SQLiteStatement(handle: prepared)
    }
}
