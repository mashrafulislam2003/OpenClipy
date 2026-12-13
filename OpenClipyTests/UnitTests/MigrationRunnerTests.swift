import XCTest
@testable import OpenClipy

final class MigrationRunnerTests: XCTestCase {
    private var directory: URL!
    private var database: SQLiteDatabase!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyMigrations-\(UUID().uuidString)", isDirectory: true)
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

    func testInitialMigrationCreatesSchema() throws {
        let applied = try MigrationRunner().migrate(database)

        XCTAssertEqual(applied, Int(StorageMigrations.latestVersion))
        XCTAssertEqual(try database.userVersion(), StorageMigrations.latestVersion)

        let tables = try database.query(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"
        ) { $0.string("name") ?? "" }

        for expected in ["entries", "representations", "collections", "tags", "entry_tags", "entry_collections", "categories"] {
            XCTAssertTrue(tables.contains(expected), "Missing table \(expected)")
        }
    }

    func testMigrationIsIdempotent() throws {
        XCTAssertEqual(
            try MigrationRunner().migrate(database),
            Int(StorageMigrations.latestVersion)
        )
        XCTAssertEqual(try MigrationRunner().migrate(database), 0)
        XCTAssertEqual(try database.userVersion(), StorageMigrations.latestVersion)
    }

    func testNewerDatabaseIsRejected() throws {
        try database.setUserVersion(99)

        XCTAssertThrowsError(try MigrationRunner().migrate(database)) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "database_newer_than_app")
        }
    }

    func testFailedMigrationRollsBackAndKeepsPreviousVersion() throws {
        let migrations = [
            StorageMigration(version: 1, name: "first", apply: { database in
                try database.execute("CREATE TABLE demo (id INTEGER PRIMARY KEY)")
            }),
            StorageMigration(version: 2, name: "broken", apply: { _ in
                throw AppError.storageFailure(operation: "simulated")
            })
        ]

        XCTAssertThrowsError(try MigrationRunner(migrations: migrations).migrate(database))
        XCTAssertEqual(try database.userVersion(), 1)

        let tables = try database.query(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'demo'"
        ) { $0.string("name") ?? "" }
        XCTAssertEqual(tables, ["demo"])
    }

    func testDuplicateVersionsAreRejected() {
        let migrations = [
            StorageMigration(version: 1, name: "a", apply: { _ in }),
            StorageMigration(version: 1, name: "b", apply: { _ in })
        ]

        XCTAssertThrowsError(try MigrationRunner(migrations: migrations).migrate(database)) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "duplicate_migration_version")
        }
    }
}
