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
        XCTAssertNil(host.model.coupleWriteReport.memberWriteReport)
    }

    /// Slice 071 : sans dossier accordé, la note reste dans Culling ; aucun bilan par fichier.
    func testWithoutAGrantThereIsNoPerFileReport() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let before = try host.library.snapshot()
        let jpegID = try host.id("IMG_1001.jpg")
        host.model.selectedPhotoID = jpegID
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.notes.ratings[jpegID]?.value == 4 }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(host.model.coupleWriteReport.memberWriteReport)
        XCTAssertEqual(try host.library.snapshot(), before)
        XCTAssertTrue(try xmpNames(in: host.library.root).isEmpty)
    }

    /// Slice 071 : un JPEG écrit ne produit aucun bilan.
    func testAVerifiedJPEGProducesNoReport() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let dngURL = host.library.url("IMG_1001.dng")
        let before = try Data(contentsOf: dngURL)
        host.grantWrite = true
        // Slice 091 : l'accord passe par le menu de la bibliothèque, plus par le premier clic.
        host.model.authorizeFromLibraryMenu(libraryID: try XCTUnwrap(host.model.selectedLibraryID))
        let jpegID = try host.id("IMG_1001.jpg")
        host.model.selectedPhotoID = jpegID
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.notes.fileWrites[jpegID]?.kind == .verified }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNil(host.model.coupleWriteReport.memberWriteReport)
        XCTAssertEqual(try Data(contentsOf: dngURL), before)
        XCTAssertTrue(try xmpNames(in: host.library.root).isEmpty)
    }

    /// Slice 071 : seul un échec d'écriture du JPEG produit le bilan par fichier.
    func testAFailedJPEGWriteProducesTheReport() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpegURL = host.library.url("IMG_1001.jpg")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: jpegURL.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: jpegURL.path) }
        host.grantWrite = true
        // Slice 091 : l'accord passe par le menu de la bibliothèque, plus par le premier clic.
        host.model.authorizeFromLibraryMenu(libraryID: try XCTUnwrap(host.model.selectedLibraryID))
        let jpegID = try host.id("IMG_1001.jpg")
        host.model.selectedPhotoID = jpegID
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.coupleWriteReport.memberWriteReport != nil }
        XCTAssertEqual(host.model.notes.fileWrites[jpegID]?.kind, .failed)
        XCTAssertNotNil(host.model.coupleWriteReport.memberWriteReport)
    }

    private func xmpNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.lowercased().hasSuffix(".xmp") }
    }
}
