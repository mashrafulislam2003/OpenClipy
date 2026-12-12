import Foundation

final class HistoryCapturePipeline: ClipboardMonitoringDelegate {
    private let monitor: ClipboardMonitoring
    private let history: ClipboardHistoryService
    private let logger: Logging
    private let exclusions: CaptureExclusionsProviding?
    private let privacy: PrivacyFilteringProviding?
    private let queue = DispatchQueue(label: "org.openclipy.history.capture", qos: .utility)

    private(set) var isRunning = false

    init(
        monitor: ClipboardMonitoring,
        history: ClipboardHistoryService,
        logger: Logging,
        exclusions: CaptureExclusionsProviding? = nil,
        privacy: PrivacyFilteringProviding? = nil
    ) {
        self.monitor = monitor
        self.history = history
        self.logger = logger
        self.exclusions = exclusions
        self.privacy = privacy
    }

    func start(interval: TimeInterval = 0.5) {
        guard !isRunning else {
            return
        }

        isRunning = true
        monitor.delegate = self
        monitor.start(interval: interval)
        logger.log(
            LogEvent(
                category: "history",
                name: "capture_started",
                values: ["interval": .duration(interval)]
            )
        )
    }

    func stop() {
        guard isRunning else {
            return
        }

        isRunning = false
        monitor.stop()
        monitor.delegate = nil
        logger.log(LogEvent(category: "history", name: "capture_stopped"))
    }

    func clipboardMonitor(
        _ monitor: ClipboardMonitoring,
        didCapture item: ClipboardSnapshotItem
    ) {
        if isPrivate(item) {
            logger.log(
                LogEvent(
                    category: "history",
                    name: "capture_skipped",
                    values: ["reason": .identifier("privacy")]
                )
            )
            return
        }

        if isExcluded(item) {
            logger.log(
                LogEvent(
                    category: "history",
                    name: "capture_excluded",
                    values: ["reason": .identifier("exclusion")]
                )
            )
            return
        }

        queue.async { [weak self] in
            guard let self = self else {
                return
            }

            do {
                _ = try self.history.record(snapshot: item)
            } catch {
                self.logger.log(
                    LogEvent(
                        category: "history",
                        name: "capture_failed",
                        level: .error,
                        values: ["operation": .identifier("record")]
                    )
                )
            }
        }
    }

    private func isPrivate(_ item: ClipboardSnapshotItem) -> Bool {
        guard let privacy = privacy else {
            return false
        }

        let types = Set(item.representations.map { $0.pasteboardType })
        if privacy.ignoresPasteboardTypes(types) {
            return true
        }

        if let text = plainText(in: item), privacy.shouldFilterText(text) {
            return true
        }

        return false
    }

    private func plainText(in item: ClipboardSnapshotItem) -> String? {
        guard let representation = item.representations.first(where: {
            $0.pasteboardType == ClipboardTypeDetector.textType
        }) else {
            return nil
        }
        return String(data: representation.data, encoding: .utf8)
    }

    private func isExcluded(_ item: ClipboardSnapshotItem) -> Bool {
        guard let exclusions = exclusions?.currentExclusions() else {
            return false
        }

        if let bundleIdentifier = item.source.bundleIdentifier,
           exclusions.bundleIdentifiers.contains(bundleIdentifier) {
            return true
        }

        if let type = ClipboardTypeDetector().type(for: item),
           exclusions.contentTypes.contains(type) {
            return true
        }

        return false
    }

    func clipboardMonitor(
        _ monitor: ClipboardMonitoring,
        didFailWith error: AppError
    ) {
        logger.log(
            LogEvent(
                category: "history",
                name: "monitor_failed",
                level: .error,
                values: ["operation": .identifier("clipboard_read")]
            )
        )
    }
}
