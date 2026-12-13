import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class CapturePairWriteReportTests: XCTestCase {
    func testSeparatingAndRegroupingDoesNotTouchTheFiles() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let before = try host.library.snapshot()
        host.model.selectedPhotoID = try host.id("IMG_1001.jpg")
        host.model.showSeparately()
        host.model.regroup()
        XCTAssertEqual(try host.library.snapshot(), before)
        XCTAssertNil(host.model.memberWriteReport)
    }

    func testWithoutAGrantNeitherFileIsCalledWritten() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let dngURL = host.library.url("IMG_1001.dng")
        let before = try Data(contentsOf: dngURL)
        host.model.selectedPhotoID = try host.id("IMG_1001.jpg")
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.memberWriteReport != nil }
        try await Task.sleep(nanoseconds: 300_000_000)
        let report = try XCTUnwrap(host.model.memberWriteReport)
        XCTAssertFalse(report.contains("JPEG écrit"))
        XCTAssertTrue(report.contains(CoreModelL10n.coupleWriteReport(.dngLocalOnly)))
        XCTAssertEqual(try Data(contentsOf: dngURL), before)
        XCTAssertTrue(try xmpNames(in: host.library.root).isEmpty)
    }

    func testAVerifiedJPEGNamesTheDNGAsLocalOnly() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let dngURL = host.library.url("IMG_1001.dng")
        let before = try Data(contentsOf: dngURL)
        host.grantWrite = true
        host.model.selectedPhotoID = try host.id("IMG_1001.jpg")
        host.model.rate(PhotoRating(4))
        await host.waitUntil {
            host.model.memberWriteReport == CoreModelL10n.coupleWriteReport(.jpegWrittenDNGLocal)
        }
        XCTAssertEqual(try Data(contentsOf: dngURL), before)
        XCTAssertTrue(try xmpNames(in: host.library.root).isEmpty)
    }

    private func xmpNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.lowercased().hasSuffix(".xmp") }
    }
}
