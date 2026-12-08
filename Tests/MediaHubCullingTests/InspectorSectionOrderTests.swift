import AppKit
@testable import MediaHubCulling
import XCTest

/// Quatre sections dans l'ordre Mots-clés, Collections, Personnes, Détails techniques ; pliage conservé ; « + » ;
/// collections en sélection multiple (C-50 à C-59, FR-020). Hors écran, clics synthétiques.
@MainActor
final class InspectorSectionOrderTests: XCTestCase {
    private let order = ["keywords", "collections", "people", "technical"]

    func testSectionsAreInTheRequestedOrderTopToBottom() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        let rows = try order.map { try XCTUnwrap(host.frame("inspector-row-\($0)"), $0) }
        for index in 1..<rows.count {
            // Repère de fenêtre non retourné : plus haut = plus grand y.
            XCTAssertGreaterThan(rows[index - 1].midY, rows[index].midY, "\(order[index - 1]) au-dessus de \(order[index])")
        }
        XCTAssertEqual(host.markers("inspector-add").count, 1, "un seul « + » de collections")
        XCTAssertEqual(host.markers("inspector-keyword-add").count, 1, "un « + » de mots-clés")
        XCTAssertNil(host.marker("inspector-add-people"), "Personnes n'a pas de « + »")
        XCTAssertEqual(host.label("inspector-add"), "Ajouter à une collection")
        for row in order { XCTAssertEqual(host.value("inspector-row-\(row)"), "fermé", row) }
    }

    func testOpenSectionsSurviveThreePhotoChangesAndAnEmptySelection() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        try await host.click("inspector-toggle-keywords")
        try await host.click("inspector-toggle-technical")
        XCTAssertEqual(host.value("inspector-row-keywords"), "ouvert")
        XCTAssertEqual(host.value("inspector-row-technical"), "ouvert")
        for path in ["paysage.jpg", "IMG_2001.jpg", "conflit.jpg"] {
            try await host.select([path])
            XCTAssertEqual(host.value("inspector-row-keywords"), "ouvert", path)
            XCTAssertEqual(host.value("inspector-row-technical"), "ouvert", path)
            XCTAssertEqual(host.value("inspector-row-collections"), "fermé", path)
            XCTAssertEqual(host.value("inspector-row-people"), "fermé", path)
        }
        host.model.applySelection(.empty)
        try await host.settle()
        XCTAssertNil(host.marker("inspector-row-keywords"), "sans sélection, la colonne est absente")
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.value("inspector-row-keywords"), "ouvert", "le choix survit à une sélection vide")
        XCTAssertEqual(host.value("inspector-row-technical"), "ouvert")
    }
}

/// Collections en sélection multiple : le « + » existe, sans compteur ni retrait groupé (C-53).
@MainActor
final class InspectorGroupCollectionsTests: XCTestCase {
    func testGroupHasAnAddMenuNoCounterAndNoGroupRemoval() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg", "paysage.jpg"])
        XCTAssertNotNil(host.marker("inspector-row-collections"))
        XCTAssertEqual(host.label("inspector-add"), GroupActionText.addMenu)
        XCTAssertNil(host.marker("inspector-count-collections"), "pas de compteur pour un groupe")
        XCTAssertNil(host.marker("group-add-menu-standalone"))
        try await host.click("inspector-toggle-collections")
        XCTAssertEqual(host.value("inspector-row-collections"), "ouvert")
        XCTAssertEqual(
            host.label("inspector-open-collections"), GroupActionText.removeNeedsOnePhoto,
            "la phrase explique qu'aucun retrait groupé n'existe"
        )
        XCTAssertEqual(GroupActionText.removeNeedsOnePhoto, "Sélectionnez une seule photo pour la retirer d'une collection.")
    }
}
