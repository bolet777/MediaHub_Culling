import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 098 : menu d'ajout et croix des pastilles dans l'inspecteur réel, hors écran. Clics synthétiques ;
/// le rendu visuel reste un essai manuel. Aucun fichier de photo n'est modifié.
@MainActor
final class KeywordChipInteractionTests: XCTestCase {
    func testPickerAddsThenTheCrossRemovesWithoutClosingTheMenuOrLosingTheSearch() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        let folder = try host.snapshotOfFolder()
        try await host.click("inspector-toggle-keywords")
        try await host.click("inspector-keyword-add")
        try await host.settle()

        XCTAssertNotNil(host.marker("inspector-keyword-search"), "recherche en tête du menu")
        XCTAssertEqual(host.isEnabled("inspector-keyword-search"), true, "la recherche a le clavier à l'ouverture")
        XCTAssertFalse(host.texts().contains { $0.contains("enregistré dans Culling") }, "plus de paragraphe d'explication")

        host.model.keywordPicker.query = "Mer"
        try await host.settle()
        XCTAssertEqual(host.markers("inspector-keyword-choice").count, 1)
        XCTAssertEqual(host.label("inspector-keyword-choice"), "Créer « Mer »")
        try await host.click("inspector-keyword-choice")
        try await host.settle()

        XCTAssertEqual(host.label("inspector-keyword-chip"), "Mer")
        XCTAssertEqual(host.label("inspector-keyword-remove"), "Retirer « Mer » des photos sélectionnées")
        XCTAssertEqual(host.isEnabled("inspector-keyword-remove"), true)
        XCTAssertEqual(host.label("inspector-keyword-choice"), "Mer, déjà associé à toute la sélection",
                       "le résultat se met à jour : coche")
        XCTAssertTrue(host.model.keywordPicker.isOpen)

        try await host.click("inspector-keyword-remove")
        try await host.settle()

        XCTAssertTrue(host.markers("inspector-keyword-chip").isEmpty, "la pastille disparaît")
        XCTAssertEqual(host.label("inspector-keyword-choice"), "Mer", "le résultat revient à « + », toujours proposé")
        XCTAssertTrue(host.model.keywordPicker.isOpen, "le menu reste ouvert")
        XCTAssertEqual(host.model.keywordPicker.query, "Mer", "la recherche est gardée")
        XCTAssertEqual(try host.snapshotOfFolder(), folder, "aucun fichier modifié")

        XCTAssertTrue(host.model.undoKeywordEdit())
        try await host.settle()
        XCTAssertEqual(host.label("inspector-keyword-chip"), "Mer", "⌘Z remet la pastille")
    }
}
