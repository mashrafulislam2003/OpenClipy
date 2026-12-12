import XCTest
@testable import OpenClipy

final class SQLiteDatabaseTests: XCTestCase {
    private var directory: URL!
    private var database: SQLiteDatabase!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipySQLite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        database = try SQLiteDatabase(path: directory.appendingPathComponent("test.sqlite").path)
    }

    override func tearDownWithError() throws {
        database.close()
        database = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    func testExecuteAndQueryWithBindings() throws {
        try database.execute("CREATE TABLE demo (id INTEGER PRIMARY KEY, name TEXT, score REAL, data BLOB, note TEXT)")
        try database.execute(
            "INSERT INTO demo (id, name, score, data, note) VALUES (?, ?, ?, ?, ?)",
            [.integer(1), .text("alpha"), .double(1.5), .blob(Data([0x01, 0x02])), .null]
        )

        let rows = try database.query("SELECT * FROM demo WHERE id = ?", [.integer(1)]) { statement in
            (
                statement.int("id"),
                statement.string("name"),
                statement.double("score"),
                statement.data("data"),
                statement.isNull("note")
            )
        }

        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].0, 1)
        XCTAssertEqual(rows[0].1, "alpha")
        XCTAssertEqual(rows[0].2, 1.5)
        XCTAssertEqual(rows[0].3, Data([0x01, 0x02]))
        XCTAssertTrue(rows[0].4)
    }

    func testTransactionRollsBackOnError() throws {
        try database.execute("CREATE TABLE demo (id INTEGER PRIMARY KEY, name TEXT)")

        XCTAssertThrowsError(
            try database.transaction {
                try database.execute("INSERT INTO demo (id, name) VALUES (1, 'first')")
                throw AppError.storageFailure(operation: "simulated")
            }
        )

        let count = try database.query("SELECT COUNT(*) AS count FROM demo") { $0.int("count") }.first
        XCTAssertEqual(count, 0)
    }

    func testNestedTransactionJoinsOuterTransaction() throws {
        try database.execute("CREATE TABLE demo (id INTEGER PRIMARY KEY)")

        try database.transaction {
            try database.transaction {
                try database.execute("INSERT INTO demo (id) VALUES (1)")
            }
        }

        let count = try database.query("SELECT COUNT(*) AS count FROM demo") { $0.int("count") }.first
        XCTAssertEqual(count, 1)
    }

    func testForeignKeysCascade() throws {
        try database.execute("CREATE TABLE parent (id TEXT PRIMARY KEY)")
        try database.execute(
            "CREATE TABLE child (id TEXT PRIMARY KEY, parent_id TEXT REFERENCES parent(id) ON DELETE CASCADE)"
        )

        try database.execute("INSERT INTO parent (id) VALUES ('p')")
        try database.execute("INSERT INTO child (id, parent_id) VALUES ('c', 'p')")
        try database.execute("DELETE FROM parent WHERE id = 'p'")

        let children = try database.query("SELECT COUNT(*) AS count FROM child") { $0.int("count") }.first
        XCTAssertEqual(children, 0)
    }

    func testUserVersionRoundTrip() throws {
        XCTAssertEqual(try database.userVersion(), 0)
        try database.setUserVersion(3)
        XCTAssertEqual(try database.userVersion(), 3)
    }

    func testDataPersistsAfterReopen() throws {
        let path = directory.appendingPathComponent("test.sqlite").path
        try database.execute("CREATE TABLE demo (id INTEGER PRIMARY KEY, name TEXT)")
        try database.execute("INSERT INTO demo (id, name) VALUES (1, 'kept')")
        database.close()

        database = try SQLiteDatabase(path: path)
        let name = try database.query("SELECT name FROM demo WHERE id = 1") { $0.string("name") }.first
        XCTAssertEqual(name, "kept")
    }

    func testInvalidSQLThrowsStorageError() {
        XCTAssertThrowsError(try database.execute("NOT VALID SQL")) { error in
            guard case .storageFailure = error as? AppError else {
                return XCTFail("Expected storage failure, got \(error)")
            }
        }
    }

    func testDatabaseFileIsPrivate() throws {
        let path = directory.appendingPathComponent("test.sqlite").path
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        let permissions = attributes[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
    }

    func testOperationsAfterCloseFail() {
        database.close()
        XCTAssertThrowsError(try database.execute("SELECT 1")) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure, got \(error)")
            }
            XCTAssertEqual(operation, "database_closed")
        }
    }
}
