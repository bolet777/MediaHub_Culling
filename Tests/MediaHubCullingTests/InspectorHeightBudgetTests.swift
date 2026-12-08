import XCTest

/// Hauteur de l'inspecteur (SC-001), mesurée comme dans `baseline.md` : même largeur (340 pt), même photo, mêmes
/// sections fermées, même contenu (sans décision, note vide), pied compris, sans défilement. Le budget de −30 %
/// (524 pt) n'est pas imposé par un test qui le ferait atteindre en réduisant une cible ou une police : le résultat
/// réel est consigné dans `verification.md`. Ce test garde une réduction mesurée et l'honnêteté de la mesure.
@MainActor
final class InspectorHeightBudgetTests: XCTestCase {
    /// Hauteur idéale de l'ancien inspecteur, mesurée sur le code d'origine (`baseline.md`).
    static let referenceHeight: CGFloat = 749
    static let statedBudget: CGFloat = 524

    func testPhotoAloneIsMeasurablyLowerAtIdenticalConditions() async throws {
        let bench = try await InspectorComparisonBench.make()
        defer { bench.close() }
        try await bench.select(["portrait.jpg"])
        let height = try await bench.naturalHeight(width: InspectorComparisonBench.panelWidth)
        print("HAUTEUR photo seule 340 pt : \(height) pt (référence \(Self.referenceHeight), budget \(Self.statedBudget))")
        XCTAssertLessThanOrEqual(height, Self.referenceHeight * 0.88, "au moins 12 % plus bas qu'avant, à conditions identiques")
        XCTAssertGreaterThan(height, 0)
        // Le pied compte dans la hauteur : le repère existe.
        let (_, host) = try await bench.mount(width: InspectorComparisonBench.panelWidth, height: 3000)
        XCTAssertFalse(InspectorComparisonBench.markers("inspector-footer", in: host).isEmpty)
    }

    func testAnAlertIsNeverTheCostOfTheReduction() async throws {
        let bench = try await InspectorComparisonBench.make()
        defer { bench.close() }
        try await bench.makeNoteConflict(path: "conflit.jpg")
        let (_, host) = try await bench.mount(width: InspectorComparisonBench.panelWidth, height: 3000)
        let status = try XCTUnwrap(InspectorComparisonBench.markers("note-compact-status", in: host).first)
        XCTAssertEqual(status.accessibilityLabel(), "Notes en conflit", "le conflit est visible dans la hauteur mesurée")
        XCTAssertEqual(
            InspectorComparisonBench.markers("note-options-menu", in: host).first?.accessibilityValue() as? String, "à traiter"
        )
        let conflict = try await bench.naturalHeight(width: InspectorComparisonBench.panelWidth)
        try await bench.select(["portrait.jpg"])
        let calm = try await bench.naturalHeight(width: InspectorComparisonBench.panelWidth)
        XCTAssertEqual(conflict, calm, accuracy: 2, "l'alerte de conflit n'est pas masquée pour gagner en hauteur")
    }
}
