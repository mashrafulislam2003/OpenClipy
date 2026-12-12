import XCTest
@testable import OpenClipy

final class EventBusTests: XCTestCase {
    func testSubscriberReceivesPublishedEvent() {
        let bus = EventBus()
        var received: [AppEvent] = []

        let subscription = bus.subscribe { received.append($0) }
        bus.publish(.historyChanged)

        XCTAssertEqual(received, [.historyChanged])
        subscription.cancel()
    }

    func testAllSubscribersReceiveEvent() {
        let bus = EventBus()
        var firstCount = 0
        var secondCount = 0

        let first = bus.subscribe { _ in firstCount += 1 }
        let second = bus.subscribe { _ in secondCount += 1 }

        bus.publish(.applicationLaunched)

        XCTAssertEqual(firstCount, 1)
        XCTAssertEqual(secondCount, 1)
        first.cancel()
        second.cancel()
    }

    func testCancelledSubscriptionStopsDelivery() {
        let bus = EventBus()
        var count = 0

        let subscription = bus.subscribe { _ in count += 1 }
        subscription.cancel()
        bus.publish(.configurationChanged)

        XCTAssertEqual(count, 0)
    }

    func testCancelIsIdempotent() {
        let bus = EventBus()
        var count = 0

        let subscription = bus.subscribe { _ in count += 1 }
        subscription.cancel()
        subscription.cancel()
        bus.publish(.historyChanged)

        XCTAssertEqual(count, 0)
    }
}
