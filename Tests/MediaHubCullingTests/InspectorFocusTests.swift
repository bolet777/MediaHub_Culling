import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Focus de l'inspecteur (contracts/focus.md, F1 à F6, F10) : toutes les commandes sont atteignables et focalisables
/// dans l'ordre voulu ; un clic synthétique de souris rend le clavier à la grille, une activation « clavier » (le
/// test remplace `activationIsPointer`) laisse le focus en place ; les raccourcis de la grille ne changent pas
/// (`DecisionShortcutTests` et `GroupShortcutTests` passent sans modification).
///
/// Ce que ces tests ne prouvent pas : Tab réel entre la grille et l'inspecteur, Accès complet au clavier du système,
/// VoiceOver, Voice Control, Échap sur un menu ou une feuille (F7 à F9) : essais restés ouverts dans `verification.md`.
@MainActor
final class InspectorFocusTests: XCTestCase {
    func testEveryCommandOfAPhotoIsFocusableInTheContractOrder() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        let expected = [
            "preview-open-viewer", "decision-choice-clear", "decision-choice-keep", "decision-choice-maybe",
            "decision-choice-reject", "decision-rating-star-1", "decision-rating-star-2", "decision-rating-star-3",
            "decision-rating-star-4", "decision-rating-star-5", "inspector-advance", "inspector-settings",
        ]
        var found: [(String, CGRect)] = []
        for name in expected {
            let marker = try XCTUnwrap(host.frame("\(name)-focus"), "\(name) n'est pas focalisable")
            XCTAssertTrue((host.value("\(name)-focus") ?? "").isEmpty, "aucun focus tant que personne ne l'a pris : \(name)")
            found.append((name, marker))
        }
        // Ordre de lecture : de haut en bas, puis de gauche à droite (repère non retourné : plus haut = plus grand y).
        let reading = found.sorted {
            abs($0.1.midY - $1.1.midY) > 4 ? $0.1.midY > $1.1.midY : $0.1.midX < $1.1.midX
        }.map(\.0)
        XCTAssertEqual(reading, expected, "ordre de tabulation attendu (F2)")
        for star in 1...5 {
            let frame = try XCTUnwrap(host.frame("decision-rating-star-\(star)"))
            XCTAssertGreaterThanOrEqual(frame.width, 28, "un arrêt par étoile, 28 × 28 pt au moins")
            XCTAssertGreaterThanOrEqual(frame.height, 28)
        }
    }

    func testCoupleAddsItsHeaderCommandsToTheFocusOrder() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        for name in ["couple-files", "member-picker-jpeg", "member-picker-dng"] {
            XCTAssertNotNil(host.marker("\(name)-focus"), "\(name) est focalisable")
        }
        XCTAssertNotNil(host.marker("inspector-header-menu"), "le menu de l'en-tête est un contrôle natif atteignable")
    }

    // MARK: - Retour du clavier (F3, F4, F5, F10)

    func testPointerClickReturnsTheKeyboardToTheGridKeyboardActivationDoesNot() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        let id = try host.bench.id("portrait.jpg")

        host.model.inspectorFocus.activationIsPointer = { true }
        var token = host.model.gridFocusToken
        try await host.click("decision-choice-keep")
        try await InspectorComparisonBench.wait("décision") { host.model.decisionState.decisions[id] == .keep }
        XCTAssertGreaterThan(host.model.gridFocusToken, token, "F3 : après un clic, la grille reprend le clavier")

        token = host.model.gridFocusToken
        try await host.click("decision-rating-star-3")
        try await InspectorComparisonBench.wait("étoiles") { host.model.notes.ratings[id]?.value == 3 }
        XCTAssertGreaterThan(host.model.gridFocusToken, token, "F3 pour une étoile")

        host.model.inspectorFocus.activationIsPointer = { false }
        token = host.model.gridFocusToken
        try await host.click("decision-choice-maybe")
        try await InspectorComparisonBench.wait("décision au clavier") { host.model.decisionState.decisions[id] == .maybe }
        XCTAssertEqual(host.model.gridFocusToken, token, "F4 : le focus reste sur la commande")
        try await host.click("decision-rating-star-4")
        try await InspectorComparisonBench.wait("étoile au clavier") { host.model.notes.ratings[id]?.value == 4 }
        XCTAssertEqual(host.model.gridFocusToken, token, "F4 pour une étoile")
        try await host.click("decision-choice-clear")
        try await InspectorComparisonBench.wait("gomme au clavier") { host.model.decisionState.decisions[id] == nil }
        XCTAssertEqual(host.model.gridFocusToken, token, "F4 pour la gomme")
    }

    func testAutomaticAdvanceChangesThePhotoSoTheGridTakesTheKeyboardBack() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.setAdvanceAfterDecision(true)
        let single = try XCTUnwrap(host.model.browseEntries.dropLast().first { $0.kind == .single }, "une photo qui n'est pas la dernière")
        host.model.applySelection(SelectionState(order: [single.identity], anchor: single.identity))
        try await host.settle()
        host.model.inspectorFocus.activationIsPointer = { false }
        let token = host.model.gridFocusToken
        try await host.click("decision-choice-keep")
        try await InspectorComparisonBench.wait("avance") { host.model.selectedPhotoID != single.identity }
        XCTAssertGreaterThan(host.model.gridFocusToken, token, "F5 : la photo change, la grille reprend le clavier")
    }

    func testSettingsFollowTheSameRule() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        host.model.inspectorFocus.activationIsPointer = { true }
        var token = host.model.gridFocusToken
        host.model.inspectorFocus.performSetting { host.model.setAdvanceAfterDecision(true) }
        XCTAssertGreaterThan(host.model.gridFocusToken, token, "F10 : clic")
        host.model.inspectorFocus.activationIsPointer = { false }
        token = host.model.gridFocusToken
        host.model.inspectorFocus.performSetting { host.model.setAdvanceAfterDecision(false) }
        XCTAssertEqual(host.model.gridFocusToken, token, "F10 : clavier, le focus reste sur l'interrupteur")
        host.model.inspectorFocus.performSetting { host.model.setAutomaticTechnicalReading(false) }
        XCTAssertEqual(host.model.gridFocusToken, token, "F10 : réglage de lecture au clavier")
    }

    func testGridShortcutsStayGuardedByTheGridBeingFirstResponder() {
        // Les touches de la grille n'agissent que si la grille est le premier répondeur (inchangé par la slice).
        func environment(grid: Bool) -> DecisionShortcut.Environment {
            .init(
                gridIsFirstResponder: grid, windowIsMainAndActive: true, hasAttachedSheet: false,
                hasModalPanel: false, hasSelection: true
            )
        }
        // Décisions P, R, X, U ; les étoiles 1 à 5 et 0 ont leur garde dans `StarGridTests`, inchangé.
        for key in ["p", "r", "x", "u"] {
            XCTAssertNil(
                DecisionShortcut.action(characters: key, modifiers: [], isRepeat: false, environment: environment(grid: false)),
                "touche \(key) : sans effet quand le focus est dans l'inspecteur"
            )
            XCTAssertNotNil(
                DecisionShortcut.action(characters: key, modifiers: [], isRepeat: false, environment: environment(grid: true)),
                "touche \(key) : agit quand la grille a le clavier"
            )
        }
    }
}
