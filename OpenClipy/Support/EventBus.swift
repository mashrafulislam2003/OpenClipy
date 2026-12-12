import Foundation

enum AppEvent: Equatable {
    case applicationLaunched
    case clipboardMonitoringChanged(isRunning: Bool)
    case historyChanged
    case configurationChanged
}

protocol EventPublishing: AnyObject {
    func publish(_ event: AppEvent)
}

protocol EventSubscribing: AnyObject {
    func subscribe(_ handler: @escaping (AppEvent) -> Void) -> EventSubscription
}

final class EventSubscription {
    private let cancellation: () -> Void
    private var isCancelled = false

    init(cancellation: @escaping () -> Void) {
        self.cancellation = cancellation
    }

    func cancel() {
        guard !isCancelled else {
            return
        }
        isCancelled = true
        cancellation()
    }

    deinit {
        cancel()
    }
}

final class EventBus: EventPublishing, EventSubscribing {
    private let lock = NSLock()
    private var handlers: [UUID: (AppEvent) -> Void] = [:]

    func subscribe(_ handler: @escaping (AppEvent) -> Void) -> EventSubscription {
        let identifier = UUID()

        lock.lock()
        handlers[identifier] = handler
        lock.unlock()

        return EventSubscription { [weak self] in
            self?.removeHandler(identifier)
        }
    }

    func publish(_ event: AppEvent) {
        lock.lock()
        let snapshot = Array(handlers.values)
        lock.unlock()

        for handler in snapshot {
            handler(event)
        }
    }

    private func removeHandler(_ identifier: UUID) {
        lock.lock()
        handlers[identifier] = nil
        lock.unlock()
    }
}
