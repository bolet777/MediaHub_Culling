import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C13 : comportements de la consultation et de la séparation des couples
/// gardés pendant l'extraction de leur type.
@MainActor
final class CapturePairBrowsingCharacterizationTests: XCTestCase {
    func testTheConsultedFileIsRememberedPerEntryAndDroppedWithTheLibrary() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("IMG_2002.jpg")
        try host.library.addFile("IMG_2002.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seule.jpg")
        try host.other.addImage("z.jpg")
        await host.open(photos: 5, displayed: 3)
        let first = try host.id("IMG_1001.jpg")
        let firstDNG = try host.id("IMG_1001.dng")
        let second = try host.id("IMG_2002.jpg")
        let lone = try host.id("seule.jpg")

        host.model.selectedPhotoID = first
        var changes = 0
        let sink = host.model.objectWillChange.sink { changes += 1 }
        host.model.consultDNG()
        sink.cancel()
        XCTAssertGreaterThan(changes, 0, "la consultation est publiée")
        XCTAssertEqual(host.model.consultedFile(forEntry: first)?.id, firstDNG)
        host.model.selectedPhotoID = second
        XCTAssertEqual(host.model.consultedFile(forEntry: second)?.id, second, "chaque entrée a son choix")
        host.model.selectedPhotoID = lone
        host.model.consultDNG()
        XCTAssertEqual(host.model.consultedFile(forEntry: lone)?.id, lone, "une photo seule n'a rien à consulter")
        host.model.selectedPhotoID = first
        XCTAssertEqual(host.model.consultedFile(forEntry: first)?.id, firstDNG, "le choix reste pendant la session")
        host.model.consultJPEG()
        XCTAssertEqual(host.model.consultedFile(forEntry: first)?.id, first)
        host.model.consultDNG()

        let library = try XCTUnwrap(host.model.selectedLibraryID)
        await host.model.add(folder: host.other.root)
        await host.waitUntil { host.model.selectedLibraryID != library && host.model.libraryRun.activeRun == nil }
        XCTAssertTrue(host.model.capturePairBrowsing.consultedByEntry.isEmpty)
        XCTAssertNil(host.model.pairContext(for: first), "les couples d'une autre bibliothèque ne valent plus")
        host.model.select(libraryID: library)
        await host.waitUntil { host.model.photos.count == 5 && host.model.libraryRun.activeRun == nil }
        XCTAssertEqual(host.model.consultedFile(forEntry: first)?.id, first, "le retour repart du JPEG")
    }

    func testThePairContextAndTheSeparationFollowTheStoredPair() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seule.jpg")
        await host.open(photos: 3, displayed: 2)
        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        let lone = try host.id("seule.jpg")

        let grouped = try XCTUnwrap(host.model.pairContext(for: jpeg))
        XCTAssertEqual(grouped.pair.jpegAssetID, jpeg)
        XCTAssertEqual(grouped.pair.dngAssetID, dng)
        XCTAssertEqual(grouped.entry?.memberIDs, [jpeg, dng])
        XCTAssertEqual(host.model.pairContext(for: dng)?.pair.jpegAssetID, jpeg, "le DNG retrouve son couple")
        XCTAssertNil(host.model.pairContext(for: lone))

        host.model.refreshConcernedFilesClause(photoIDs: [jpeg, dng, lone])
        XCTAssertEqual(host.model.coupleWriteReport.concernedFilesClause, CoreModelL10n.capturePairFilesConcerned(["IMG_1001.jpg", "IMG_1001.dng"]))
        host.model.refreshConcernedFilesClause(photoIDs: [jpeg, lone])
        XCTAssertEqual(host.model.coupleWriteReport.concernedFilesClause, "", "un seul membre : aucune clause")

        host.model.selectedPhotoID = lone
        host.model.showSeparately()
        XCTAssertEqual(host.model.displayedPhotos.count, 2, "une photo seule ne sépare rien")
        host.model.selectedPhotoID = jpeg
        host.model.showSeparately()
        XCTAssertEqual(host.model.displayedPhotos.count, 3)
        let separated = try XCTUnwrap(host.model.pairContext(for: dng))
        XCTAssertTrue(separated.pair.separated)
        XCTAssertNil(separated.entry?.memberIDs.first { $0 == jpeg }, "séparé : le DNG est sa propre entrée")
        host.model.selectedPhotoID = dng
        host.model.regroup()
        XCTAssertEqual(host.model.displayedPhotos.count, 2, "regrouper depuis le DNG")
        XCTAssertEqual(host.model.pairContext(for: jpeg)?.pair.separated, false)
    }
}
