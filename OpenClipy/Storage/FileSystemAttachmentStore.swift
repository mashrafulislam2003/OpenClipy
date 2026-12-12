import Foundation

final class FileSystemAttachmentStore: AttachmentStoring, SynchronousAttachmentStoring {
    private let location: ApplicationStorageLocation
    private let fileManager: FileManager
    private let workQueue: DispatchQueue
    private let callbackQueue: DispatchQueue

    init(
        location: ApplicationStorageLocation,
        fileManager: FileManager = .default,
        callbackQueue: DispatchQueue = .main
    ) {
        self.location = location
        self.fileManager = fileManager
        self.workQueue = DispatchQueue(label: "org.openclipy.storage.attachments")
        self.callbackQueue = callbackQueue
    }

    func store(data: Data, fileExtension: String?) throws -> String {
        do {
            try fileManager.createDirectory(
                at: location.attachmentsDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw AppError.storageFailure(operation: "create_attachment_directory")
        }

        let fileName = ContentHasher.sha256Hex(data) + "." + sanitizedExtension(fileExtension)
        let fileURL = location.attachmentsDirectory.appendingPathComponent(fileName)

        if !fileManager.fileExists(atPath: fileURL.path) {
            do {
                try data.write(to: fileURL, options: .atomic)
                try? fileManager.setAttributes(
                    [.posixPermissions: 0o600],
                    ofItemAtPath: fileURL.path
                )
            } catch {
                throw AppError.storageFailure(operation: "write_attachment")
            }
        }

        return "Attachments/\(fileName)"
    }

    func load(relativePath: String) throws -> Data {
        let fileURL = try resolve(relativePath)

        guard fileManager.fileExists(atPath: fileURL.path) else {
            throw AppError.storageFailure(operation: "attachment_missing")
        }

        do {
            return try Data(contentsOf: fileURL)
        } catch {
            throw AppError.storageFailure(operation: "read_attachment")
        }
    }

    func remove(relativePath: String) throws {
        let fileURL = try resolve(relativePath)

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return
        }

        do {
            try fileManager.removeItem(at: fileURL)
        } catch {
            throw AppError.storageFailure(operation: "remove_attachment")
        }
    }

    func store(
        data: Data,
        fileExtension: String?,
        completion: @escaping (Result<String, AppError>) -> Void
    ) {
        complete({ try self.store(data: data, fileExtension: fileExtension) }, completion: completion)
    }

    func load(relativePath: String, completion: @escaping (Result<Data, AppError>) -> Void) {
        complete({ try self.load(relativePath: relativePath) }, completion: completion)
    }

    func remove(relativePath: String, completion: @escaping (Result<Void, AppError>) -> Void) {
        complete({ try self.remove(relativePath: relativePath) }, completion: completion)
    }

    private func complete<T>(
        _ work: @escaping () throws -> T,
        completion: @escaping (Result<T, AppError>) -> Void
    ) {
        workQueue.async {
            let result: Result<T, AppError>
            do {
                result = .success(try work())
            } catch let error as AppError {
                result = .failure(error)
            } catch {
                result = .failure(.storageFailure(operation: "unexpected"))
            }

            self.callbackQueue.async {
                completion(result)
            }
        }
    }

    private func resolve(_ relativePath: String) throws -> URL {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/") else {
            throw AppError.storageFailure(operation: "invalid_attachment_path")
        }

        let base = location.baseDirectory.standardizedFileURL
        let fileURL = base.appendingPathComponent(relativePath).standardizedFileURL

        guard fileURL.path.hasPrefix(base.path + "/") else {
            throw AppError.storageFailure(operation: "attachment_path_outside_store")
        }

        return fileURL
    }

    private func sanitizedExtension(_ fileExtension: String?) -> String {
        guard let fileExtension = fileExtension else {
            return "bin"
        }

        let allowed = fileExtension
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }

        guard !allowed.isEmpty else {
            return "bin"
        }

        return String(allowed.prefix(8))
    }
}
