import Foundation
import ImageIO

final class ScreenshotFolderMonitor {
    private let history: ClipboardHistoryService
    private let logger: Logging
    private let fileManager: FileManager
    private let queue = DispatchQueue(label: "org.openclipy.screenshots")
    private let supportedExtensions: Set<String> = ["png", "jpg", "jpeg", "tiff", "heic"]

    private var source: DispatchSourceFileSystemObject?
    private var folder: URL?
    private var startedAt = Date()
    private var seenPaths: Set<String> = []
    private(set) var isRunning = false

    init(
        history: ClipboardHistoryService,
        logger: Logging,
        fileManager: FileManager = .default
    ) {
        self.history = history
        self.logger = logger
        self.fileManager = fileManager
    }

    deinit {
        source?.cancel()
    }

    func start() {
        guard !isRunning else {
            return
        }

        let folder = Self.configuredFolder(fileManager: fileManager)
        guard fileManager.fileExists(atPath: folder.path) else {
            log(name: "screenshot_folder_missing")
            return
        }

        self.folder = folder
        startedAt = Date()
        seenPaths = Set(existingFilePaths(in: folder))

        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else {
            log(name: "screenshot_folder_unavailable")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .rename, .delete],
            queue: queue
        )
        source.setEventHandler { [weak self] in
            self?.scan()
        }
        source.setCancelHandler {
            close(descriptor)
        }
        source.resume()
        self.source = source
        isRunning = true
        log(name: "screenshot_monitoring_started")
    }

    func stop() {
        guard isRunning else {
            return
        }

        source?.cancel()
        source = nil
        folder = nil
        isRunning = false
        log(name: "screenshot_monitoring_stopped")
    }

    static func configuredFolder(fileManager: FileManager = .default) -> URL {
        if let location = CFPreferencesCopyAppValue(
            "location" as CFString,
            "com.apple.screencapture" as CFString
        ) as? String {
            return URL(
                fileURLWithPath: (location as NSString).expandingTildeInPath,
                isDirectory: true
            )
        }
        return fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop", isDirectory: true)
    }

    /// Imports supported image files created after `modifiedAfter`. Kept internal
    /// for unit testing without installing a file-system watcher.
    @discardableResult
    func importNewFiles(in folder: URL, modifiedAfter: Date) -> [ClipboardSnapshotItem] {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var snapshots: [ClipboardSnapshotItem] = []
        for url in contents {
            let fileExtension = url.pathExtension.lowercased()
            guard supportedExtensions.contains(fileExtension) else {
                continue
            }
            let key = url.path
            guard !seenPaths.contains(key) else {
                continue
            }

            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
                  let modifiedAt = values.contentModificationDate,
                  modifiedAt >= modifiedAfter else {
                seenPaths.insert(key)
                continue
            }

            guard let data = try? Data(contentsOf: url),
                  let pngData = Self.pngData(from: data) else {
                continue
            }

            seenPaths.insert(key)
            snapshots.append(
                ClipboardSnapshotItem(
                    representations: [
                        ClipboardSnapshotRepresentation(
                            pasteboardType: ClipboardTypeDetector.pngType,
                            data: pngData
                        )
                    ],
                    source: ClipboardSource(
                        bundleIdentifier: "com.apple.screencapture",
                        applicationName: "Screenshot"
                    )
                )
            )
        }
        return snapshots
    }

    private func scan() {
        guard let folder = folder else {
            return
        }

        let snapshots = importNewFiles(in: folder, modifiedAfter: startedAt)
        guard !snapshots.isEmpty else {
            return
        }

        for snapshot in snapshots {
            do {
                _ = try history.record(snapshot: snapshot)
            } catch {
                log(name: "screenshot_import_failed", level: .error)
            }
        }
        log(name: "screenshot_imported", values: ["count": .count(snapshots.count)])
    }

    private func existingFilePaths(in folder: URL) -> [String] {
        let contents = (try? fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return contents
            .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
            .map { $0.path }
    }

    private static func pngData(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            "public.png" as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return output as Data
    }

    private func log(
        name: String,
        level: LogLevel = .debug,
        values: [String: LogValue] = [:]
    ) {
        logger.log(
            LogEvent(
                category: "screenshots",
                name: name,
                level: level,
                values: values
            )
        )
    }
}

final class PasteboardMonitor: ClipboardMonitoring {
    weak var delegate: ClipboardMonitoringDelegate?

    private(set) var state: ClipboardMonitoringState = .stopped

    private let reader: ClipboardReading
    private let logger: Logging
    private let duplicateDetector: ClipboardDuplicateDetecting
    private let captureQueue: DispatchQueue
    private let delegateQueue: DispatchQueue

    private var timer: Timer?
    private var configuredInterval: TimeInterval = 0.5
    private var lastChangeCount: Int?

    init(
        reader: ClipboardReading,
        logger: Logging,
        duplicateDetector: ClipboardDuplicateDetecting = RecentClipboardDuplicateDetector(),
        captureQueue: DispatchQueue = DispatchQueue(
            label: "org.openclipy.clipboard.capture",
            qos: .utility
        ),
        delegateQueue: DispatchQueue = .main
    ) {
        self.reader = reader
        self.logger = logger
        self.duplicateDetector = duplicateDetector
        self.captureQueue = captureQueue
        self.delegateQueue = delegateQueue
    }

    deinit {
        timer?.invalidate()
    }

    func start(interval: TimeInterval) {
        onMain { [weak self] in
            guard let self = self, self.state == .stopped else {
                return
            }

            let resolvedInterval = interval > 0 ? interval : 0.5
            self.configuredInterval = resolvedInterval
            self.lastChangeCount = self.reader.currentChangeCount()
            self.state = .running
            self.scheduleTimer()

            self.log(
                name: "monitoring_started",
                values: ["interval": .duration(resolvedInterval)]
            )
        }
    }

    func stop() {
        onMain { [weak self] in
            guard let self = self, self.state != .stopped else {
                return
            }

            self.invalidateTimer()
            self.state = .stopped
            self.lastChangeCount = nil
            self.log(name: "monitoring_stopped")
        }
    }

    func ignoreChange(changeCount: Int) {
        onMain { [weak self] in
            guard let self = self, self.state == .running else {
                return
            }
            self.lastChangeCount = changeCount
        }
    }

    func pause() {
        onMain { [weak self] in
            guard let self = self, self.state == .running else {
                return
            }

            self.invalidateTimer()
            self.state = .paused
            self.log(name: "monitoring_paused")
        }
    }

    func resume() {
        onMain { [weak self] in
            guard let self = self, self.state == .paused else {
                return
            }

            self.lastChangeCount = self.reader.currentChangeCount()
            self.state = .running
            self.scheduleTimer()
            self.log(name: "monitoring_resumed")
        }
    }

    @discardableResult
    func poll() -> Bool {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in
                self?.poll()
            }
            return false
        }

        guard state == .running else {
            return false
        }

        let changeCount = reader.currentChangeCount()
        guard changeCount != lastChangeCount else {
            return false
        }

        lastChangeCount = changeCount
        capture()
        return true
    }

    private func scheduleTimer() {
        invalidateTimer()

        let timer = Timer(timeInterval: configuredInterval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = configuredInterval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func invalidateTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func capture() {
        captureQueue.async { [weak self] in
            guard let self = self else {
                return
            }

            do {
                guard let snapshot = try self.reader.readItem(), !snapshot.isEmpty else {
                    return
                }

                let fingerprint = ClipboardFingerprint.make(from: snapshot)

                DispatchQueue.main.async { [weak self] in
                    guard let self = self, self.state == .running else {
                        return
                    }

                    guard !self.duplicateDetector.isDuplicate(fingerprint) else {
                        self.log(
                            name: "capture_skipped",
                            values: ["reason": .identifier("duplicate")]
                        )
                        return
                    }

                    self.duplicateDetector.record(fingerprint)
                    self.log(
                        name: "captured",
                        values: ["representations": .count(snapshot.representations.count)]
                    )

                    self.delegateQueue.async { [weak self] in
                        guard let self = self else {
                            return
                        }
                        self.delegate?.clipboardMonitor(self, didCapture: snapshot)
                    }
                }
            } catch {
                self.log(
                    name: "capture_failed",
                    level: .error,
                    values: ["operation": .identifier("read_snapshot")]
                )

                self.delegateQueue.async { [weak self] in
                    guard let self = self else {
                        return
                    }
                    self.delegate?.clipboardMonitor(
                        self,
                        didFailWith: .clipboardFailure(operation: "read_snapshot")
                    )
                }
            }
        }
    }

    private func log(
        name: String,
        level: LogLevel = .debug,
        values: [String: LogValue] = [:]
    ) {
        logger.log(LogEvent(category: "clipboard", name: name, level: level, values: values))
    }

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }
}
