import Foundation

struct ApplicationStorageLocation: Equatable {
    let baseDirectory: URL

    init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory.standardizedFileURL
    }

    var databaseURL: URL {
        baseDirectory.appendingPathComponent("OpenClipy.sqlite")
    }

    var attachmentsDirectory: URL {
        baseDirectory.appendingPathComponent("Attachments", isDirectory: true)
    }

    var thumbnailsDirectory: URL {
        baseDirectory.appendingPathComponent("Thumbnails", isDirectory: true)
    }

    var exportsDirectory: URL {
        baseDirectory.appendingPathComponent("Exports", isDirectory: true)
    }

    static func applicationSupport(
        applicationIdentifier: String,
        fileManager: FileManager = .default
    ) throws -> ApplicationStorageLocation {
        guard let supportDirectory = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw AppError.storageFailure(operation: "resolve_application_support")
        }

        let base = supportDirectory.appendingPathComponent(applicationIdentifier, isDirectory: true)
        return ApplicationStorageLocation(baseDirectory: base)
    }

    func createDirectories(fileManager: FileManager = .default) throws {
        let directories = [baseDirectory, attachmentsDirectory, thumbnailsDirectory, exportsDirectory]
        for directory in directories {
            do {
                try fileManager.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                try? fileManager.setAttributes(
                    [.posixPermissions: 0o700],
                    ofItemAtPath: directory.path
                )
            } catch {
                throw AppError.storageFailure(operation: "create_directory")
            }
        }
    }
}
