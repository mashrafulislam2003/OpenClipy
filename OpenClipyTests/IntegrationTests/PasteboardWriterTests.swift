import AppKit
import XCTest
@testable import OpenClipy

final class PasteboardWriterTests: XCTestCase {
    private var directory: URL!
    private var location: ApplicationStorageLocation!
    private var attachments: FileSystemAttachmentStore!
    private var pasteboard: NSPasteboard!
    private var writer: GeneralPasteboardWriter!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyWriter-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        location = ApplicationStorageLocation(baseDirectory: directory)
        attachments = FileSystemAttachmentStore(location: location)
        pasteboard = NSPasteboard(name: NSPasteboard.Name("org.openclipy.writer.\(UUID().uuidString)"))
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

    private func textItem(_ value: String = "hello") -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: value,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    storageKind: .inline,
                    textValue: value,
                    byteCount: value.utf8.count
                )
            ]
        )
    }

    func testDragPayloadCarriesRepresentationsAndMarker() {
        let item = textItem("drag me")
        let payload = ClipboardDragPayload.pasteboardItem(
            for: item,
            attachments: attachments
        )
        XCTAssertEqual(
            payload.string(forType: ClipboardDragPayload.historyItemType),
            item.id.uuidString
        )
        XCTAssertEqual(
            payload.string(forType: NSPasteboard.PasteboardType(ClipboardTypeDetector.textType)),
            "drag me"
        )
    }

    func testDropSnapshotsReadTextAndFileURLs() throws {
        let dropPasteboard = NSPasteboard(
            name: NSPasteboard.Name("org.openclipy.drop.\(UUID().uuidString)")
        )
        dropPasteboard.clearContents()
        let textItem = NSPasteboardItem()
        textItem.setString("dropped text", forType: .string)
        let fileItem = NSPasteboardItem()
        let fileURL = directory.appendingPathComponent("dropped.txt")
        fileItem.setString(fileURL.absoluteString, forType: .fileURL)
        dropPasteboard.writeObjects([textItem, fileItem])

        let snapshots = ClipboardDragPayload.snapshots(from: dropPasteboard)
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertEqual(snapshots[0].source.applicationName, "Drag & Drop")
        XCTAssertEqual(
            String(data: snapshots[0].representations[0].data, encoding: .utf8),
            "dropped text"
        )
        XCTAssertEqual(
            snapshots[1].representations[0].pasteboardType,
            ClipboardTypeDetector.fileType
        )
        dropPasteboard.releaseGlobally()
    }

    func testWritesInlineText() throws {
        try writer.write(textItem("restored"))

        XCTAssertEqual(pasteboard.string(forType: .string), "restored")
    }

    func testWritesAttachmentData() throws {
        let imageData = Data([0x89, 0x50, 0x4E, 0x47])
        let path = try attachments.store(data: imageData, fileExtension: "png")
        let item = ClipboardItem(
            primaryType: .image,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.pngType,
                    storageKind: .attachment,
                    attachmentRelativePath: path,
                    byteCount: imageData.count
                )
            ]
        )

        try writer.write(item)

        XCTAssertEqual(pasteboard.data(forType: .png), imageData)
    }

    func testEmptyItemIsRejected() {
        let item = ClipboardItem(
            primaryType: nil,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: []
        )

        XCTAssertThrowsError(try writer.write(item)) { error in
            guard case .clipboardFailure(let operation) = error as? AppError else {
                return XCTFail("Expected clipboard failure")
            }
            XCTAssertEqual(operation, "empty_item")
        }
    }

    func testMissingAttachmentIsUnrestorable() {
        let item = ClipboardItem(
            primaryType: .image,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.pngType,
                    storageKind: .attachment,
                    attachmentRelativePath: "Attachments/missing.png",
                    byteCount: 4
                )
            ]
        )

        XCTAssertThrowsError(try writer.write(item)) { error in
            guard case .clipboardFailure(let operation) = error as? AppError else {
                return XCTFail("Expected clipboard failure")
            }
            XCTAssertEqual(operation, "unrestorable_item")
        }
    }

    func testWritesSnapshotRepresentations() throws {
        try writer.write(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data("snapshot".utf8)
            )
        ])

        XCTAssertEqual(pasteboard.string(forType: .string), "snapshot")
    }
}
