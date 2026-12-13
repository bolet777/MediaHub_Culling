import CullingCore
@testable import MediaHubCulling
import XCTest

/// Libellés et valeurs lus pour chaque commande sans texte (contracts/accessibilite.md). Ce sont les libellés que
/// les repères portent ; l'arbre d'accessibilité réel (VoiceOver) n'existe pas hors écran et reste un essai à faire.
@MainActor
final class InspectorAccessibilityTests: XCTestCase {
    func testIconOnlyCommandsOfAPhotoHaveLabelsAndValues() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.label("decision-choice-clear"), "Retirer la décision")
        XCTAssertEqual(host.value("decision-choice-clear"), DecisionChoiceCopy.notSelected)
        XCTAssertEqual(host.label("note-options-menu"), "Options de la note")
        XCTAssertEqual(host.label("inspector-settings"), "Réglages de l'inspecteur")
        XCTAssertEqual(host.label("preview-open-viewer"), "Agrandir")
        XCTAssertEqual(host.label("decision-advance"), "Avance automatique")
        XCTAssertEqual(host.value("decision-advance"), "désactivée")
        XCTAssertEqual(host.label("inspector-keyword-add"), "Ajouter un mot-clé")
        XCTAssertEqual(host.label("inspector-add"), "Ajouter à une collection")
        XCTAssertEqual(host.label("decision-group"), "Décision")
        XCTAssertEqual(host.value("decision-group"), "Sans décision")
        for rank in 1...5 {
            let label = try XCTUnwrap(host.label("decision-rating-star-\(rank)"), "étoile \(rank)")
            XCTAssertFalse(label.isEmpty)
            XCTAssertTrue(label.contains("étoile"), label)
        }
        XCTAssertEqual(host.value("decision-rating-star-2"), DecisionChoiceCopy.notSelected)
        for section in ["keywords", "collections", "people", "technical"] {
            XCTAssertEqual(host.value("inspector-row-\(section)"), "fermé", "valeur de pliage : \(section)")
        }
        XCTAssertEqual(host.label("inspector-toggle-technical"), "Détails techniques")
    }

    func testCoupleCommandsHaveLabelsAndValues() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        XCTAssertEqual(host.label("couple-files"), "2 fichiers")
        XCTAssertEqual(host.value("couple-files"), "replié")
        XCTAssertEqual(host.label("inspector-header-menu"), "Actions du couple")
        XCTAssertEqual(host.label("member-picker"), "Fichier consulté")
        XCTAssertEqual(host.value("member-picker"), "Consulté : JPEG")
        XCTAssertEqual(host.label("member-picker-jpeg"), CoreModelL10n.capturePair(.viewJPEG))
        XCTAssertEqual(host.label("member-picker-dng"), CoreModelL10n.capturePair(.viewDNG))
    }

    func testConflictIsSaidInWordsAndOnTheMenu() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.bench.makeNoteConflict(path: "conflit.jpg")
        try await host.settle()
        XCTAssertEqual(host.label("note-compact-status"), "Notes en conflit", "dit en mots, pas par la seule couleur")
        XCTAssertEqual(host.value("note-options-menu"), "à traiter")
    }
}
