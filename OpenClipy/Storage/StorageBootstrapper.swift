import Foundation

struct StorageStack {
    let database: SQLiteDatabase
    let repository: SQLiteHistoryRepository
    let attachments: FileSystemAttachmentStore
    let maintenance: StorageMaintenanceService
}

enum StorageBootstrapper {
    static func open(
        location: ApplicationStorageLocation,
        fileManager: FileManager = .default
    ) throws -> StorageStack {
        try location.createDirectories(fileManager: fileManager)

        let database = try SQLiteDatabase(path: location.databaseURL.path)
        do {
            try MigrationRunner().migrate(database)
        } catch {
            database.close()
            throw error
        }

        SQLiteDatabase.restrictPermissions(ofDatabaseAt: location.databaseURL.path)

        return StorageStack(
            database: database,
            repository: SQLiteHistoryRepository(database: database),
            attachments: FileSystemAttachmentStore(location: location, fileManager: fileManager),
            maintenance: StorageMaintenanceService(location: location, fileManager: fileManager)
        )
    }
}
