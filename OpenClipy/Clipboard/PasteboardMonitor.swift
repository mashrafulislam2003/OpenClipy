import Foundation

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
