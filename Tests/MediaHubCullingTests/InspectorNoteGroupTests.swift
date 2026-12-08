import CullingCore
@testable import MediaHubCulling
import XCTest

/// Étoiles de la note et note d'un groupe ou d'un couple : une seule phrase, jamais un statut de fichier
/// (C-31, C-35, C-38, C-39, C-42, FR-033). Événements synthétiques ; aucun essai réel.
@MainActor
final class InspectorNoteGroupTests: XCTestCase {
    func testStarClickRulesMatchTheGridThumbnails() {
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 3, current: nil), PhotoRating(3))
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: 3), PhotoRating(1))
        XCTAssertNil(ThumbnailStarClick.value(clicked: 1, current: 1), "reclic sur 1 étoile : sans note")
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 2, current: 2), PhotoRating(2))
    }

    func testClickingThreeThenOneThenOneAgainEndsWithoutANote() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.activationIsPointer = { true }
        try await host.select(["portrait.jpg"])
        let id = try host.bench.id("portrait.jpg")
        try await host.click("decision-rating-star-3")
        try await InspectorComparisonBench.wait("3 étoiles") { host.model.ratings[id]?.value == 3 }
        try await host.click("decision-rating-star-1")
        try await InspectorComparisonBench.wait("1 étoile") { host.model.ratings[id]?.value == 1 }
        try await host.click("decision-rating-star-1")
        try await InspectorComparisonBench.wait("sans note") { host.model.ratings[id] == nil }
        try await host.settle()
        for rank in 1...5 {
            XCTAssertNotEqual(host.value("decision-rating-star-\(rank)"), DecisionChoiceCopy.selected, "plus d'étoile pleine : \(rank)")
        }
    }

    func testMixedSelectionIsOnePhraseWithNoFilledStar() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        host.model.rate(PhotoRating(2))
        let id = try host.bench.id("portrait.jpg")
        try await InspectorComparisonBench.wait("note du portrait") { host.model.ratings[id]?.value == 2 }
        try await host.select(["portrait.jpg", "paysage.jpg"])
        XCTAssertEqual(host.label("note-compact-status"), "Notes variées : 2 étoiles : 1 · sans note : 1")
        // La phrase est écrite une fois : une seule ligne de statut (avant la slice, deux textes la répétaient).
        XCTAssertEqual(host.markers("note-compact-status").count, 1, "une seule ligne de statut")
        XCTAssertNil(host.marker("decision-rating-provenance"), "plus de légende de note en double")
        for rank in 1...5 {
            XCTAssertNotEqual(host.value("decision-rating-star-\(rank)"), DecisionChoiceCopy.selected, "aucune étoile pleine : \(rank)")
        }
    }

    func testCoupleReportStaysTiedToTheNoteAndToEachFile() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        XCTAssertNil(host.model.noteWriteReportForSelection)
        host.model.rate(PhotoRating(3))
        let targets = host.model.actionTargetPhotoIDs()
        try await InspectorComparisonBench.wait("notes du couple") { targets.allSatisfy { host.model.ratings[$0]?.value == 3 } }
        try await host.settle()
        let report = try XCTUnwrap(host.model.noteWriteReportForSelection, "bilan de la note, par fichier")
        XCTAssertEqual(host.label("couple-write-report"), report)
        XCTAssertFalse(report.contains("Couple écrit"), "jamais un succès global : \(report)")
        XCTAssertFalse(report.lowercased().contains("décision"), "ce n'est pas le bilan d'une décision : \(report)")

        host.model.decide(.keep)
        try await host.settle()
        XCTAssertNil(host.model.noteWriteReportForSelection, "une décision n'est pas un statut de note")
        XCTAssertNil(host.marker("couple-write-report"))

        try await host.select(["portrait.jpg"])
        XCTAssertNil(host.model.noteWriteReportForSelection, "le bilan ne suit pas une autre photo")
        XCTAssertNil(host.marker("couple-write-report"))
    }
}
