import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, D1 : bilan d'écriture d'un couple et clause des fichiers concernés, gardés pendant
/// l'extraction de leur type. Dossier et catalogue temporaires ; le JPEG est verrouillé pour faire échouer l'écriture.
@MainActor
final class CoupleWriteReportCharacterizationTests: XCTestCase {
    private func changes(_ model: AppModel, _ action: () -> Void) -> Int {
        var count = 0
        let sink = model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testTheReportFollowsTheSelectedCoupleAndADecisionGestureDropsIt() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seule.jpg")
        try host.library.addImage("IMG_1002.jpg")
        try host.library.addFile("IMG_1002.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 5, displayed: 3)
        let jpegURL = host.library.url("IMG_1001.jpg")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: jpegURL.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: jpegURL.path) }
        host.grantWrite = true
        let model = host.model!
        model.authorizeFromLibraryMenu(libraryID: try XCTUnwrap(model.selectedLibraryID))
        let jpeg = try host.id("IMG_1001.jpg")
        let lone = try host.id("seule.jpg")
        XCTAssertNil(model.noteWriteReportForSelection)

        model.selectedPhotoID = jpeg
        model.rate(PhotoRating(4))
        await host.waitUntil { model.coupleWriteReport.memberWriteReport != nil }
        let report = try XCTUnwrap(model.coupleWriteReport.memberWriteReport)
        XCTAssertEqual(model.noteWriteReportForSelection, report)
        model.selectedPhotoID = lone
        XCTAssertNil(model.noteWriteReportForSelection, "le bilan ne suit que son couple")
        XCTAssertEqual(model.coupleWriteReport.memberWriteReport, report)
        model.selectedPhotoID = try host.id("IMG_1002.jpg")
        XCTAssertNil(model.noteWriteReportForSelection, "un autre couple n'a pas ce bilan")
        model.selectedPhotoID = jpeg
        XCTAssertEqual(model.noteWriteReportForSelection, report)

        model.applySelection(SelectionState(order: [lone, jpeg], anchor: lone))
        model.decideGroup(.keep)
        XCTAssertNil(model.coupleWriteReport.memberWriteReport, "une décision ne produit aucun bilan de note")
        XCTAssertNil(model.noteWriteReportForSelection)
    }

    func testTheConcernedFilesClauseIsSetForAWithdrawalAndClearedOnCancel() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seule.jpg")
        await host.open(photos: 3, displayed: 2)
        let model = host.model!
        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        let lone = try host.id("seule.jpg")
        let expected = CoreModelL10n.capturePairFilesConcerned(["IMG_1001.jpg", "IMG_1001.dng"])

        let set = changes(model) { model.refreshConcernedFilesClause(photoIDs: [jpeg, dng, lone]) }
        XCTAssertEqual(model.coupleWriteReport.concernedFilesClause, expected)
        let same = changes(model) { model.refreshConcernedFilesClause(photoIDs: [jpeg, dng]) }
        let library = try XCTUnwrap(model.selectedLibraryID)
        model.requestLibraryWithdrawal(id: library)
        XCTAssertEqual(model.pendingLibraryWithdrawal?.id, library)
        XCTAssertEqual(model.coupleWriteReport.concernedFilesClause, expected, "le retrait vise les deux fichiers du couple")
        let cancelled = changes(model) { model.cancelLibraryWithdrawal() }
        XCTAssertEqual(model.coupleWriteReport.concernedFilesClause, "")
        XCTAssertNil(model.pendingLibraryWithdrawal)
        XCTAssertEqual([set, same, cancelled], [1, 1, 3])
    }
}
