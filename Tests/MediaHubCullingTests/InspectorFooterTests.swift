import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Pied de l'inspecteur : « Avance automatique », « Réglages » (C-29, C-60 à C-63). Hors écran ; la feuille de
/// réglages s'ouvre dans une fenêtre à part (popover) dont le contenu ne se lit pas hors écran : le comportement du
/// réglage lui-même est couvert par `TechnicalAutomaticAppTests` (modèle), le rendu réel reste un essai à faire.
@MainActor
final class InspectorFooterTests: XCTestCase {
    func testFooterStaysVisibleWithThreeSectionsOpenInTheMinimumWindow() async throws {
        let host = try await InspectorTestHost.make(height: 1100)
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        for name in ["keywords", "collections", "technical"] { try await host.click("inspector-toggle-\(name)") }
        try await host.remount(width: 340, height: 640)
        try await host.settle()
        XCTAssertEqual(host.value("inspector-row-keywords"), "ouvert", "l'état de dépliage survit au nouveau montage")
        let footer = try XCTUnwrap(host.frame("inspector-footer"))
        XCTAssertGreaterThanOrEqual(footer.minY, -0.5, "le pied est dans la fenêtre, sans défilement")
        XCTAssertLessThanOrEqual(footer.maxY, 640.5)
        XCTAssertNotNil(host.marker("decision-advance"))
        XCTAssertNotNil(host.marker("inspector-settings"))
        XCTAssertEqual(host.label("inspector-settings"), "Réglages de l'inspecteur")
    }

    func testVeryLowWindowLetsTheFooterScrollWithTheContent() async throws {
        let host = try await InspectorTestHost.make(height: 1100)
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        let pinned = try XCTUnwrap(host.frame("inspector-footer"))
        XCTAssertGreaterThanOrEqual(pinned.minY, 0)
        try await host.remount(width: 340, height: 150)
        try await host.settle()
        let low = try XCTUnwrap(host.frame("inspector-footer"))
        XCTAssertLessThan(low.minY, 0, "sous 120 pt de contenu visible, le pied n'est plus fixé : il défile avec le contenu")
    }

    func testAdvanceSwitchReadsAndWritesTheExistingPreference() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["portrait.jpg"])
        let defaults = UserDefaults(suiteName: host.bench.preferencesName)!
        XCTAssertFalse(host.model.presentation.advanceAfterDecision)
        XCTAssertEqual(host.value("decision-advance"), "désactivée")
        XCTAssertEqual(host.label("decision-advance"), "Avance automatique")
        let before = try host.snapshotOfFolder()

        // Un vrai interrupteur système suit la souris dans une boucle de suivi qu'un événement synthétique ne
        // peut pas finir : on passe par l'enrobage que l'interrupteur appelle (même chemin que son `Binding`).
        let token = host.model.gridFocusToken
        host.model.inspectorFocus.performSetting { host.model.setAdvanceAfterDecision(true) }
        try await host.settle()
        XCTAssertTrue(host.model.presentation.advanceAfterDecision)
        XCTAssertGreaterThan(host.model.gridFocusToken, token, "un clic rend le clavier à la grille")
        XCTAssertTrue(defaults.bool(forKey: LibraryPresentationModel.advancePreferenceKey), "même clé de préférence qu'avant la slice")
        XCTAssertEqual(host.value("decision-advance"), "activée")
        XCTAssertEqual(try host.snapshotOfFolder(), before, "aucun fichier modifié")
    }

    func testAdvanceSwitchIsInactiveForASelectionOfSeveralPhotos() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.isEnabled("decision-advance"), true)
        try await host.select(["portrait.jpg", "paysage.jpg"])
        XCTAssertEqual(host.isEnabled("decision-advance"), false, "sans effet sur plusieurs photos")
        XCTAssertFalse(host.model.presentation.advanceAfterDecision, "la valeur mémorisée ne change pas")
    }

    func testOpeningSettingsWritesNothingAndChangesNoPreference() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["portrait.jpg"])
        let before = try host.snapshotOfFolder()
        let rows = try host.catalogRowCounts()
        let automatic = host.model.presentation.automaticTechnicalReading
        let advance = host.model.presentation.advanceAfterDecision
        try await host.click("inspector-settings")
        try await host.settle()
        XCTAssertEqual(host.model.presentation.automaticTechnicalReading, automatic)
        XCTAssertEqual(host.model.presentation.advanceAfterDecision, advance)
        XCTAssertEqual(try host.snapshotOfFolder(), before)
        XCTAssertEqual(try host.catalogRowCounts(), rows)
    }
}
