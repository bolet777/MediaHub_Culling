import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Zone « Décision » compacte (C-20 à C-29, SC-003, SC-008). Hors écran ; les clics sont des événements synthétiques
/// (`sendEvent`), pas un essai réel. Les raccourcis P, R, X, U, 1–5, 0 sont couverts par `DecisionShortcutTests` et
/// `GroupShortcutTests`, qui passent sans modification.
@MainActor
final class InspectorDecisionTests: XCTestCase {
    private func decisionID(_ host: InspectorTestHost, _ path: String) throws -> Int64 { try host.bench.id(path) }

    func testSinglePhotoShowsOneTitleAnEraserAndNoStateLine() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["portrait.jpg"])
        let id = try decisionID(host, "portrait.jpg")

        XCTAssertEqual(host.label("decision-group"), "Décision")
        XCTAssertEqual(host.value("decision-group"), "Sans décision")
        XCTAssertNil(host.marker("decision-state"), "aucune ligne d'état sous les boutons")
        XCTAssertNil(host.marker("group-state"))
        XCTAssertEqual(host.label("decision-choice-clear"), "Retirer la décision")
        XCTAssertEqual(host.isEnabled("decision-choice-clear"), false, "gomme inactive sans décision")
        for action in DecisionAction.primaryChoices {
            XCTAssertEqual(
                host.label("decision-choice-\(action == .keep ? "keep" : action == .maybe ? "maybe" : "reject")"),
                DecisionChoiceCopy.accessibilityLabel(for: action)
            )
        }
        XCTAssertEqual(host.label("decision-choice-keep"), "Conserver, raccourci P")
        XCTAssertEqual(host.label("decision-choice-maybe"), "À revoir, raccourci R")
        XCTAssertEqual(host.label("decision-choice-reject"), "Rejeter, raccourci X. Ne supprime pas la photo.")

        try await host.click("decision-choice-keep")
        try await InspectorComparisonBench.wait("décision écrite") { host.model.decisionState.decisions[id] == .keep }
        try await host.settle()
        XCTAssertEqual(host.value("decision-group"), "Conservée")
        XCTAssertEqual(host.value("decision-choice-keep"), DecisionChoiceCopy.selected)
        XCTAssertEqual(host.value("decision-choice-maybe"), DecisionChoiceCopy.notSelected)
        XCTAssertEqual(host.isEnabled("decision-choice-clear"), true)
        XCTAssertNil(host.marker("decision-state"), "la ligne « Conservée » n'existe pas")

        try await host.click("decision-choice-clear")
        try await InspectorComparisonBench.wait("décision retirée") { host.model.decisionState.decisions[id] == nil }
        try await host.settle()
        XCTAssertEqual(host.value("decision-group"), "Sans décision")
        XCTAssertEqual(host.isEnabled("decision-choice-clear"), false)
    }

    func testDifferingDecisionsSelectNothingAndUniformOnesSelectOne() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["portrait.jpg"])
        host.model.decide(.keep)
        let ids = try ["portrait.jpg", "paysage.jpg"].map { try decisionID(host, $0) }
        try await InspectorComparisonBench.wait("décision du portrait") { host.model.decisionState.decisions[ids[0]] == .keep }

        try await host.select(["portrait.jpg", "paysage.jpg"])
        XCTAssertEqual(host.label("group-state"), "Décisions variées : conservées 1 · sans décision 1")
        XCTAssertEqual(host.value("decision-group"), "Décisions variées")
        for name in ["keep", "maybe", "reject"] {
            XCTAssertEqual(host.value("decision-choice-\(name)"), DecisionChoiceCopy.notSelected, "aucun bouton actif : \(name)")
        }
        XCTAssertEqual(host.isEnabled("decision-choice-clear"), true, "une décision à retirer existe")

        try await host.click("decision-choice-keep")
        try await InspectorComparisonBench.wait("décision du groupe") { ids.allSatisfy { host.model.decisionState.decisions[$0] == .keep } }
        try await host.settle()
        XCTAssertEqual(host.value("decision-choice-keep"), DecisionChoiceCopy.selected)
        XCTAssertNil(host.marker("group-state"), "décisions identiques : aucune ligne")
        XCTAssertEqual(host.value("decision-group"), "Conservée")
    }

    /// Prise JPEG + DNG dont seul le JPEG a une décision (celle que montre la vignette) : le bouton correspondant
    /// reste actif et la ligne « Décisions variées » signale l'écart.
    func testCoupleWithOnlyTheJpegDecidedKeepsItsButtonActive() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["IMG_2001.jpg"])
        let targets = host.model.actionTargetPhotoIDs()
        XCTAssertEqual(targets.count, 2)
        let identity = try XCTUnwrap(host.model.selectedPhotoID)
        let jpeg = try decisionID(host, "IMG_2001.jpg")
        XCTAssertEqual(identity, jpeg, "l'identité de la prise est le JPEG")
        try host.model.catalog?.setDecision(.keep, forPhoto: jpeg)
        try await InspectorComparisonBench.wait("décision du JPEG seul") {
            host.model.decisionState.decisions[jpeg] == .keep && targets.filter { $0 != jpeg }.allSatisfy { host.model.decisionState.decisions[$0] == nil }
        }
        try await host.settle()
        XCTAssertEqual(host.value("decision-choice-keep"), DecisionChoiceCopy.selected, "le bouton de la prise est actif")
        XCTAssertEqual(host.value("decision-choice-maybe"), DecisionChoiceCopy.notSelected)
        XCTAssertEqual(host.value("decision-choice-reject"), DecisionChoiceCopy.notSelected)
        XCTAssertEqual(host.label("group-state"), "Décisions variées : conservées 1 · sans décision 1", "l'écart reste dit")
        XCTAssertNotNil(host.marker("decision-selected-segment"), "le segment actif est rempli")

        try await host.click("decision-choice-keep")
        try await InspectorComparisonBench.wait("les deux fichiers alignés") {
            targets.allSatisfy { host.model.decisionState.decisions[$0] == .keep }
        }
        try await host.settle()
        XCTAssertNil(host.marker("group-state"), "décisions identiques : plus de ligne")
        XCTAssertEqual(host.value("decision-choice-keep"), DecisionChoiceCopy.selected)
    }

    func testCoupleFollowsTheGroupRulesForBothFiles() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["IMG_2001.jpg"])
        let targets = host.model.actionTargetPhotoIDs()
        XCTAssertEqual(targets.count, 2, "un couple groupé a deux fichiers cibles")
        try await host.click("decision-choice-reject")
        try await InspectorComparisonBench.wait("décision du couple") { targets.allSatisfy { host.model.decisionState.decisions[$0] == .reject } }
        try await host.settle()
        XCTAssertEqual(host.value("decision-choice-reject"), DecisionChoiceCopy.selected)
        XCTAssertNil(host.marker("group-state"))
        XCTAssertNil(host.marker("couple-write-report"), "une décision ne produit pas de bilan de note (FR-033)")
    }

    // MARK: - Géométrie (SC-003, SC-008)

    func testChoicesShareOneRowAndOneGeometryInEveryState() async throws {
        for width in [InspectorComparisonBench.panelWidth, InspectorComparisonBench.narrowWidth] {
            let host = try await InspectorTestHost.make(width: width)
            defer { host.close() }
            host.model.inspectorFocus.activationIsPointer = { true }
            try await host.select(["portrait.jpg"])
            let id = try decisionID(host, "portrait.jpg")
            let names = ["decision-choice-keep", "decision-choice-maybe", "decision-choice-reject"]
            var reference: [CGRect]?
            for action in [nil, DecisionAction.keep, .maybe, .reject] {
                if let action {
                    host.model.decide(action)
                    try await InspectorComparisonBench.wait("décision") { host.model.decisionState.decisions[id] == action.decision }
                    try await host.settle()
                }
                let frames = try names.map { try XCTUnwrap(host.frame($0), $0) }
                XCTAssertEqual(frames[0].midY, frames[1].midY, accuracy: 0.5, "une ligne à \(width) pt")
                XCTAssertEqual(frames[1].midY, frames[2].midY, accuracy: 0.5)
                for frame in frames {
                    XCTAssertGreaterThanOrEqual(frame.height, 36, "hauteur ≥ 36 pt à \(width) pt")
                    XCTAssertEqual(frame.height, frames[0].height, accuracy: 0.5, "trois hauteurs égales")
                    XCTAssertEqual(frame.width, frames[0].width, accuracy: 1.5, "trois largeurs égales")
                }
                if width == InspectorComparisonBench.panelWidth {
                    XCTAssertGreaterThanOrEqual(frames[0].width, 88, "largeur ≥ 88 pt à 340 pt")
                }
                if let reference {
                    XCTAssertEqual(frames, reference, "l'état actif ne change aucune géométrie (\(String(describing: action)))")
                } else {
                    reference = frames
                }
                let column = try XCTUnwrap(host.frame("preview-effective-state"))
                XCTAssertLessThanOrEqual(frames[2].maxX, column.maxX + 0.5, "aucun débordement à \(width) pt")
            }
            let clear = try XCTUnwrap(host.frame("decision-choice-clear"))
            XCTAssertGreaterThanOrEqual(clear.width, 32)
            XCTAssertGreaterThanOrEqual(clear.height, 32)
        }
    }
}
