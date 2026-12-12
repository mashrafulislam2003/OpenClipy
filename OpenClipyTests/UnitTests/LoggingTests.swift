import XCTest
@testable import OpenClipy

final class LoggingTests: XCTestCase {
    func testFormattingIsDeterministicAndSorted() {
        let event = LogEvent(
            category: "lifecycle",
            name: "application_launched",
            level: .info,
            values: [
                "ok": .flag(true),
                "count": .count(3),
                "id": .identifier("abc"),
                "elapsed": .duration(0.5)
            ]
        )

        XCTAssertEqual(
            event.formattedMessage(),
            "application_launched count=3 elapsed=0.500s id=abc ok=true"
        )
    }

    func testEventWithoutValuesFormatsAsName() {
        let event = LogEvent(category: "lifecycle", name: "application_launched")
        XCTAssertEqual(event.formattedMessage(), "application_launched")
        XCTAssertEqual(event.level, .info)
    }

    func testLevelsAreComparable() {
        XCTAssertTrue(LogLevel.debug < LogLevel.info)
        XCTAssertTrue(LogLevel.info < LogLevel.warning)
        XCTAssertTrue(LogLevel.warning < LogLevel.error)
    }

    func testRecordingLoggerReceivesEvents() {
        let logger = RecordingLogger()
        logger.log(LogEvent(category: "storage", name: "opened", level: .debug))

        XCTAssertEqual(logger.events.count, 1)
        XCTAssertEqual(logger.events.first?.name, "opened")
    }
}

final class RecordingLogger: Logging {
    private(set) var events: [LogEvent] = []

    func log(_ event: LogEvent) {
        events.append(event)
    }
}
