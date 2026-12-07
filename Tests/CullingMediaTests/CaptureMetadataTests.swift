import CullingCore
@testable import CullingMedia
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Lecture EXIF sur un JPEG fabriqué par ImageIO.
/// Ce n'est pas une preuve qu'un DNG d'appareil se décode.
final class CaptureMetadataTests: XCTestCase {
    func testASyntheticJPEGDateIsReadWithoutClaimingADNGDecode() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-meta-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let jpeg = folder.appendingPathComponent("IMG_1001.jpg")
        try writeJPEG(jpeg, exif: [
            kCGImagePropertyExifDateTimeOriginal: "2020:01:02 03:04:05",
            kCGImagePropertyExifBodySerialNumber: "ABC",
            kCGImagePropertyExifImageUniqueID: "0123456789ABCDEF0123456789ABCDEF",
        ])
        let facts = ImageCaptureFacts().facts(at: jpeg)
        XCTAssertEqual(facts.instant, CaptureInstantParser.parse("2020:01:02 03:04:05"))
        XCTAssertEqual(facts.serial, "ABC")
        XCTAssertEqual(facts.uniqueID, "0123456789ABCDEF0123456789ABCDEF")

        let namedDNG = folder.appendingPathComponent("IMG_1001.dng")
        try Data("pas un DNG d'appareil".utf8).write(to: namedDNG)
        XCTAssertEqual(ImageCaptureFacts().facts(at: namedDNG), .absent)
    }

    private func writeJPEG(_ url: URL, exif: [CFString: Any]) throws {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw NSError(domain: "CaptureMetadataTests", code: 1)
        }
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "CaptureMetadataTests", code: 2)
        }
    }
}
