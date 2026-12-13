import Foundation

struct StorageMigration {
    let version: Int32
    let name: String
    let apply: (SQLiteDatabase) throws -> Void
}

enum StorageMigrations {
    static let latestVersion: Int32 = 2

    static let all: [StorageMigration] = [
        StorageMigration(version: 1, name: "initial", apply: { database in
            try database.execute(
                """
                CREATE TABLE entries (
                    id TEXT PRIMARY KEY NOT NULL,
                    primary_type TEXT,
                    preview_text TEXT,
                    source_bundle_id TEXT,
                    source_name TEXT,
                    captured_at REAL NOT NULL,
                    last_used_at REAL,
                    content_fingerprint TEXT NOT NULL,
                    is_pinned INTEGER NOT NULL DEFAULT 0,
                    category_key TEXT
                );
                """
            )
            try database.execute(
                """
                CREATE INDEX idx_entries_captured_at ON entries(captured_at DESC);
                """
            )
            try database.execute(
                """
                CREATE INDEX idx_entries_fingerprint ON entries(content_fingerprint);
                """
            )
            try database.execute(
                """
                CREATE INDEX idx_entries_pinned ON entries(is_pinned);
                """
            )
            try database.execute(
                """
                CREATE TABLE representations (
                    id TEXT PRIMARY KEY NOT NULL,
                    entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                    pasteboard_type TEXT NOT NULL,
                    storage_kind TEXT NOT NULL,
                    text_value TEXT,
                    attachment_path TEXT,
                    byte_count INTEGER NOT NULL DEFAULT 0,
                    sort_order INTEGER NOT NULL DEFAULT 0,
                    UNIQUE(entry_id, pasteboard_type)
                );
                """
            )
            try database.execute(
                """
                CREATE INDEX idx_representations_entry ON representations(entry_id);
                """
            )
            try database.execute(
                """
                CREATE TABLE categories (
                    key TEXT PRIMARY KEY NOT NULL,
                    display_name TEXT NOT NULL
                );
                """
            )
            try database.execute(
                """
                CREATE TABLE collections (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    created_at REAL NOT NULL,
                    sort_order INTEGER NOT NULL DEFAULT 0
                );
                """
            )
            try database.execute(
                """
                CREATE TABLE entry_collections (
                    entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                    collection_id TEXT NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
                    PRIMARY KEY(entry_id, collection_id)
                );
                """
            )
            try database.execute(
                """
                CREATE TABLE tags (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    normalized_name TEXT NOT NULL UNIQUE,
                    color_token TEXT
                );
                """
            )
            try database.execute(
                """
                CREATE TABLE entry_tags (
                    entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                    tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
                    PRIMARY KEY(entry_id, tag_id)
                );
                """
            )
        }),
        StorageMigration(version: 2, name: "linkhiv_metadata", apply: { database in
            try database.execute("ALTER TABLE entries ADD COLUMN notes TEXT;")
            try database.execute("ALTER TABLE entries ADD COLUMN image_width INTEGER;")
            try database.execute("ALTER TABLE entries ADD COLUMN image_height INTEGER;")
            try database.execute("ALTER TABLE entries ADD COLUMN file_is_directory INTEGER;")
            try database.execute("ALTER TABLE entries ADD COLUMN file_extension TEXT;")
            try database.execute("ALTER TABLE entries ADD COLUMN file_size INTEGER;")
            try database.execute(
                "ALTER TABLE entries ADD COLUMN is_screenshot INTEGER NOT NULL DEFAULT 0;"
            )
            try database.execute("ALTER TABLE entries ADD COLUMN shortcut_key_code INTEGER;")
            try database.execute("ALTER TABLE entries ADD COLUMN shortcut_modifiers INTEGER;")
            try database.execute(
                "CREATE INDEX idx_entries_is_screenshot ON entries(is_screenshot);"
            )
        })
    ]
}

final class MigrationRunner {
    private let migrations: [StorageMigration]

    init(migrations: [StorageMigration] = StorageMigrations.all) {
        self.migrations = migrations.sorted { $0.version < $1.version }
    }

    var latestVersion: Int32 {
        migrations.last?.version ?? 0
    }

    @discardableResult
    func migrate(_ database: SQLiteDatabase) throws -> Int {
        let versions = migrations.map { $0.version }
        guard Set(versions).count == versions.count else {
            throw AppError.storageFailure(operation: "duplicate_migration_version")
        }

        let currentVersion = try database.userVersion()
        guard currentVersion <= latestVersion else {
            throw AppError.storageFailure(operation: "database_newer_than_app")
        }

        var applied = 0
        for migration in migrations where migration.version > currentVersion {
            try database.transaction {
                try migration.apply(database)
                try database.setUserVersion(migration.version)
            }
            applied += 1
        }

        return applied
    }
}
