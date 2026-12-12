import Foundation

final class StorageMaintenanceService {
    private let location: ApplicationStorageLocation
    private let fileManager: FileManager

    init(location: ApplicationStorageLocation, fileManager: FileManager = .default) {
        self.location = location
        self.fileManager = fileManager
    }

    func attachmentRelativePaths() throws -> [String] {
        guard fileManager.fileExists(atPath: location.attachmentsDirectory.path) else {
            return []
        }

        do {
            let contents = try fileManager.contentsOfDirectory(
                at: location.attachmentsDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            return contents
                .map { "Attachments/\($0.lastPathComponent)" }
                .sorted()
        } catch {
            throw AppError.storageFailure(operation: "list_attachments")
        }
    }

    @discardableResult
    func removeOrphanedAttachments(referencedRelativePaths: Set<String>) throws -> [String] {
        var removed: [String] = []

        for relativePath in try attachmentRelativePaths() where !referencedRelativePaths.contains(relativePath) {
            let fileURL = location.attachmentsDirectory.appendingPathComponent(
                URL(fileURLWithPath: relativePath).lastPathComponent
            )

            guard fileManager.fileExists(atPath: fileURL.path) else {
                continue
            }

            do {
                try fileManager.removeItem(at: fileURL)
                removed.append(relativePath)
            } catch {
                throw AppError.storageFailure(operation: "remove_orphaned_attachment")
            }
        }

        return removed
    }

    func totalStorageSizeInBytes() throws -> Int {
        guard fileManager.fileExists(atPath: location.baseDirectory.path) else {
            return 0
        }

        guard let enumerator = fileManager.enumerator(
            at: location.baseDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw AppError.storageFailure(operation: "enumerate_storage")
        }

        var total = 0
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values?.isRegularFile == true else {
                continue
            }
            total += values?.fileSize ?? 0
        }

        return total
    }
}
