import AppKit
import XCTest
@testable import OpenClipy

private final class FakeWorkspaceOpener: WorkspaceOpening {
    private(set) var opened: [URL] = []
    private(set) var revealed: [URL] = []

    func open(_ url: URL) {
        opened.append(url)
    }

    func reveal(_ url: URL) {
        revealed.append(url)
    }
}

final class QuickActionServiceTests: XCTestCase {
    private var directory: URL!
    private var attachments: FileSystemAttachmentStore!
    private var pasteboard: NSPasteboard!
    private var opener: FakeWorkspaceOpener!
    private var service: QuickActionService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyQuickActions-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        attachments = FileSystemAttachmentStore(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        pasteboard = NSPasteboard(name: NSPasteboard.Name("org.openclipy.quick.\(UUID().uuidString)"))
        opener = FakeWorkspaceOpener()
        service = QuickActionService(
            pasteboard: pasteboard,
            attachments: attachments,
            opener: opener
        )
    }

    override func tearDownWithError() throws {
        pasteboard.releaseGlobally()
        pasteboard = nil
        service = nil
        opener = nil
        attachments = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func imageItem(_ data: Data, type: String, ext: String) throws -> ClipboardItem {
        let path = try attachments.store(data: data, fileExtension: ext)
        return ClipboardItem(
            primaryType: .image,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: type,
                    storageKind: .attachment,
                    attachmentRelativePath: path,
                    byteCount: data.count
                )
            ]
        )
    }

    func testCopyPlainText() throws {
        try service.copyPlainText("hello")

        XCTAssertEqual(pasteboard.string(forType: .string), "hello")
    }

    func testCopyColorFormats() throws {
        let color = ColorInfo(red: 1, green: 0, blue: 0, alpha: 1)

        try service.copyColor(color, format: .hex)
        XCTAssertEqual(pasteboard.string(forType: .string), "#ff0000")

        try service.copyColor(color, format: .rgb)
        XCTAssertEqual(pasteboard.string(forType: .string), "rgb(255, 0, 0)")

        try service.copyColor(color, format: .hsl)
        XCTAssertEqual(pasteboard.string(forType: .string), "hsl(0, 100%, 50%)")
    }

    func testOpenAndReveal() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let fileURL = directory.appendingPathComponent("file.txt")

        service.openURL(url)
        service.revealFile(fileURL)

        XCTAssertEqual(opener.opened, [url])
        XCTAssertEqual(opener.revealed, [fileURL])
    }

    func testCopyPNGImage() throws {
        let png = try XCTUnwrap(TestImageFactory.png(width: 12, height: 12))
        try service.copyImageAsPNG(try imageItem(png, type: ClipboardTypeDetector.pngType, ext: "png"))

        XCTAssertEqual(pasteboard.data(forType: .png), png)
    }

    func testCopyTIFFImageConvertsToPNG() throws {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 8,
            pixelsHigh: 8,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        let tiff = try XCTUnwrap(bitmap?.tiffRepresentation)
        try service.copyImageAsPNG(try imageItem(tiff, type: ClipboardTypeDetector.tiffType, ext: "tiff"))

        let data = try XCTUnwrap(pasteboard.data(forType: .png))
        XCTAssertEqual(data.prefix(4), Data([0x89, 0x50, 0x4E, 0x47]))
    }

    func testMissingImageThrows() {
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

        XCTAssertThrowsError(try service.copyImageAsPNG(item))
    }
}
