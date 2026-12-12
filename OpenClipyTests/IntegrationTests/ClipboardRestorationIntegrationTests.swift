import AppKit
import XCTest
@testable import OpenClipy

final class ClipboardRestorationIntegrationTests: XCTestCase {
    private var directory: URL!
    private var location: ApplicationStorageLocation!
    private var attachments: FileSystemAttachmentStore!
    private var pasteboard: NSPasteboard!
    private var writer: GeneralPasteboardWriter!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyRestoration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        location = ApplicationStorageLocation(baseDirectory: directory)
        attachments = FileSystemAttachmentStore(location: location)
        pasteboard = NSPasteboard(name: NSPasteboard.Name("org.openclipy.restore.\(UUID().uuidString)"))
        writer = GeneralPasteboardWriter(pasteboard: pasteboard, attachments: attachments)
    }

    override func tearDownWithError() throws {
        pasteboard.releaseGlobally()
        pasteboard = nil
        writer = nil
        attachments = nil
        location = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func item(
        representations: [ClipboardRepresentation],
        type: ClipboardContentType = .text
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: type,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: representations
        )
    }

    private func attachment(_ data: Data, type: String, ext: String) throws -> ClipboardRepresentation {
        let path = try attachments.store(data: data, fileExtension: ext)
        return ClipboardRepresentation(
            pasteboardType: type,
            storageKind: .attachment,
            attachmentRelativePath: path,
            byteCount: data.count
        )
    }

    func testRestoresTextAndAttachmentFormats() throws {
        let pngData = try XCTUnwrap(TestImageFactory.png(width: 16, height: 16))
        let rtfData = try NSAttributedString(string: "Rich").data(
            from: NSRange(location: 0, length: 4),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
        let htmlData = Data("<b>HTML</b>".utf8)
        let color = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let colorPropertyList = try XCTUnwrap(color.pasteboardPropertyList(forType: .color))
        let colorData: Data
        if let data = colorPropertyList as? Data {
            colorData = data
        } else {
            colorData = try PropertyListSerialization.data(
                fromPropertyList: colorPropertyList,
                format: .binary,
                options: 0
            )
        }
        let url = try XCTUnwrap(URL(string: "https://example.com/page"))
        let fileURL = directory.appendingPathComponent("reference.txt")

        let representations = [
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                storageKind: .inline,
                textValue: "plain text",
                byteCount: 10
            ),
            try attachment(rtfData, type: ClipboardTypeDetector.rtfType, ext: "rtf"),
            try attachment(htmlData, type: ClipboardTypeDetector.htmlType, ext: "html"),
            try attachment(pngData, type: ClipboardTypeDetector.pngType, ext: "png"),
            try attachment(colorData, type: ClipboardTypeDetector.colorType, ext: "color"),
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.urlType,
                storageKind: .inline,
                textValue: url.absoluteString,
                byteCount: url.absoluteString.utf8.count
            ),
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.fileType,
                storageKind: .inline,
                textValue: fileURL.absoluteString,
                byteCount: fileURL.absoluteString.utf8.count
            )
        ]

        try writer.write(item(representations: representations, type: .text))

        XCTAssertEqual(pasteboard.string(forType: .string), "plain text")
        XCTAssertEqual(pasteboard.data(forType: .rtf), rtfData)
        XCTAssertEqual(pasteboard.data(forType: .html), htmlData)
        XCTAssertEqual(pasteboard.data(forType: .png), pngData)
        XCTAssertEqual(pasteboard.data(forType: .color), colorData)
        XCTAssertEqual(pasteboard.data(forType: .URL), Data(url.absoluteString.utf8))
        XCTAssertEqual(pasteboard.data(forType: .fileURL), Data(fileURL.absoluteString.utf8))
    }

    func testRestoreReportsWrittenChangeCount() throws {
        var observed: Int?
        writer.didWriteChangeCount = { observed = $0 }

        try writer.write(item(representations: [
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                storageKind: .inline,
                textValue: "hello",
                byteCount: 5
            )
        ]))

        XCTAssertEqual(observed, pasteboard.changeCount)
    }

    func testSnapshotRepresentationWritePath() throws {
        try writer.write(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data("snapshot".utf8)
            ),
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.htmlType,
                data: Data("<i>snapshot</i>".utf8)
            )
        ])

        XCTAssertEqual(pasteboard.string(forType: .string), "snapshot")
        XCTAssertEqual(pasteboard.data(forType: .html), Data("<i>snapshot</i>".utf8))
    }

    func testMissingAttachmentMakesItemUnrestorableWithoutPartialWrite() {
        let restoreItem = item(representations: [
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.pngType,
                storageKind: .attachment,
                attachmentRelativePath: "Attachments/missing.png",
                byteCount: 4
            )
        ], type: .image)

        XCTAssertThrowsError(try writer.write(restoreItem))
        XCTAssertNil(pasteboard.data(forType: .png))
    }

    func testMonitorIgnoresOwnWriteChangeCount() {
        let reader = SuppressionReader()
        let monitor = PasteboardMonitor(reader: reader, logger: RecordingLogger())
        monitor.start(interval: 3_600)

        reader.changeCount = 12
        monitor.ignoreChange(changeCount: 12)

        XCTAssertFalse(monitor.poll())
        XCTAssertEqual(reader.readCount, 0)
        monitor.stop()
    }
}

private final class SuppressionReader: ClipboardReading {
    var changeCount = 0
    private(set) var readCount = 0

    func currentChangeCount() -> Int {
        changeCount
    }

    func readItem() throws -> ClipboardSnapshotItem? {
        readCount += 1
        return nil
    }
}
