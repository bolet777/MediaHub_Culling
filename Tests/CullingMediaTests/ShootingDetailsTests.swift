import CullingCore
@testable import CullingMedia
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Slice 102 : date, heure et réglages lus pour la liste. Lecture seule, en mémoire.
final class ShootingDetailsTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-details-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testASyntheticJPEGGivesItsDateTimeAndSettings() throws {
        let url = folder.appendingPathComponent("IMG.jpg")
        try writeJPEG(url, exif: [
            kCGImagePropertyExifDateTimeOriginal: "2024:06:12 14:32:10",
            kCGImagePropertyExifDateTimeDigitized: "2024:06:13 08:00:00",
            kCGImagePropertyExifFocalLength: 50.0,
            kCGImagePropertyExifFNumber: 1.8,
            kCGImagePropertyExifExposureTime: 0.004,
            kCGImagePropertyExifISOSpeedRatings: [400],
        ])
        let before = try Data(contentsOf: url)
        let details = ShootingDetails.read(at: url)
        XCTAssertEqual(details.captured, CaptureMoment(year: 2024, month: 6, day: 12, hour: 14, minute: 32))
        XCTAssertEqual(details.focalLength, 50)
        XCTAssertEqual(details.aperture ?? 0, 1.8, accuracy: 0.001)
        XCTAssertEqual(details.exposureTime ?? 0, 0.004, accuracy: 0.0001)
        XCTAssertEqual(details.iso, 400)
        XCTAssertEqual(try Data(contentsOf: url), before, "la lecture ne touche pas l'original")
    }

    func testDigitizedReplacesAnInvalidOriginalAndMissingValuesStayAbsent() {
        let details = ShootingDetails.parse(properties: [kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifDateTimeOriginal: "0000:00:00 00:00:00",
            kCGImagePropertyExifDateTimeDigitized: "2019:08:02 10:05:00",
            kCGImagePropertyExifFNumber: 0.0,
        ] as [CFString: Any]])
        XCTAssertEqual(details.captured, CaptureMoment(year: 2019, month: 8, day: 2, hour: 10, minute: 5))
        XCTAssertNil(details.aperture, "une ouverture nulle n'est pas plausible")
        XCTAssertNil(details.focalLength)
        XCTAssertNil(details.iso)
        XCTAssertEqual(ShootingDetails.parse(properties: [:]), .empty)
    }

    func testUnreadableFileGivesEmptyDetails() throws {
        let url = folder.appendingPathComponent("bad.jpg")
        try Data("pas une image".utf8).write(to: url)
        XCTAssertEqual(ShootingDetails.read(at: url), .empty)
    }

    func testTheLoaderReadsEachFileOnceAndAnsweredRowsAreCached() async {
        let loader = ShootingDetailsLoader(reader: { _ in ShootingDetails(iso: 200) })
        let request = request("a.jpg")
        XCTAssertNil(loader.cached(request))
        let first = await loader.load(request)
        let second = await loader.load(request)
        XCTAssertEqual(first?.iso, 200)
        XCTAssertEqual(second, first)
        XCTAssertEqual(loader.cached(request), first)
        XCTAssertEqual(loader.fileReads, 1)

        let modified = ThumbnailRequest(
            libraryId: 1, relativePath: "a.jpg", byteSize: 99, modifiedAt: Date(timeIntervalSince1970: 1),
            fileURL: folder.appendingPathComponent("a.jpg")
        )
        XCTAssertNil(loader.cached(modified), "un fichier modifié est relu")
    }

    func testACancelledLoadReadsNothingAndStillReturns() async {
        let gate = DispatchSemaphore(value: 0)
        let loader = ShootingDetailsLoader(concurrentReads: 1, reader: { _ in
            gate.wait()
            return .empty
        })
        let blocker = Task { await loader.load(request("blocker.jpg")) }
        try? await Task.sleep(nanoseconds: 50_000_000)
        let cancelled = Task { await loader.load(request("later.jpg")) }
        cancelled.cancel()
        gate.signal()
        _ = await blocker.value
        let result = await cancelled.value
        XCTAssertNil(result)
        XCTAssertEqual(loader.fileReads, 1, "la lecture annulée n'ouvre pas le fichier")
    }

    func testTheCacheIsBounded() async {
        let loader = ShootingDetailsLoader(capacity: 2, reader: { _ in .empty })
        for name in ["a", "b", "c"] { _ = await loader.load(request(name)) }
        XCTAssertNil(loader.cached(request("a")))
        XCTAssertNotNil(loader.cached(request("c")))
    }

    private func request(_ name: String) -> ThumbnailRequest {
        ThumbnailRequest(
            libraryId: 1, relativePath: name, byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1),
            fileURL: folder.appendingPathComponent(name)
        )
    }

    private func writeJPEG(_ url: URL, exif: [CFString: Any]) throws {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw NSError(domain: "ShootingDetailsTests", code: 1) }
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ShootingDetailsTests", code: 2) }
    }
}
