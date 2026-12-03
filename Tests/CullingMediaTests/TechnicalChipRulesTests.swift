import XCTest
@testable import CullingMedia

/// Frontières de `chips-v1`. Des nombres synthétiques appliquent la règle.
/// Ils ne prouvent pas qu'un mot est juste en photographie.
final class TechnicalChipRulesTests: XCTestCase {
    func testTheWordsAndCutsAreTheDescriptiveConvention() {
        XCTAssertEqual(TechnicalChipRules.version, "chips-v1")
        XCTAssertEqual(TechnicalChipRules.versionLine, "Affichage chips-v1.")
        XCTAssertEqual(TechnicalChipRules.luminanceLowerCut, 0.40)
        XCTAssertEqual(TechnicalChipRules.luminanceUpperCut, 0.60)
        XCTAssertEqual(TechnicalChipRules.toneFewCut, 0.05)
        XCTAssertEqual(TechnicalChipRules.toneLargeCut, 0.20)
        XCTAssertEqual(TechnicalChipRules.sharpnessUnevaluated, "Non évaluée")
        XCTAssertEqual(TechnicalChipRules.sharpnessUnavailable, "Indisponible")
        XCTAssertEqual(
            TechnicalChipRules.sharpnessAvailableLimit,
            "Indice technique disponible ; qualification de netteté non disponible dans cette version"
        )
        XCTAssertEqual(TechnicalChipRules.luminanceChipLabel, "Luminosité")
        XCTAssertEqual(TechnicalChipRules.toneNone, "Aucun")
        XCTAssertEqual(TechnicalChipRules.toneFew, "Peu")
        XCTAssertEqual(TechnicalChipRules.toneSome, "Modérés")
        XCTAssertEqual(TechnicalChipRules.toneLarge, "Nombreux")
        XCTAssertEqual(TechnicalChipRules.disclaimer, "Description des mesures, pas un verdict.")
    }

    func testSharpnessIsUnevaluatedOnlyWhenTheIndexIsUsable() {
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(nil), "Indisponible")
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(-0.01), "Indisponible")
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(.nan), "Indisponible")
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(.infinity), "Indisponible")
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(0), "Non évaluée")
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(12.5), "Non évaluée")
        XCTAssertFalse(TechnicalChipRules.varianceIsUsable(nil))
        XCTAssertFalse(TechnicalChipRules.varianceIsUsable(-1))
        XCTAssertTrue(TechnicalChipRules.varianceIsUsable(0))
        XCTAssertEqual(TechnicalChipRules.varianceDetail(nil), "Variance : indisponible")
        XCTAssertEqual(TechnicalChipRules.varianceDetail(-1), "Variance : indisponible")
        XCTAssertEqual(TechnicalChipRules.varianceDetail(0), "Variance : \(TechnicalCopy.compact(0))")
    }

    func testLuminanceBoundaries() {
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0), "Plutôt sombre")
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.39), "Plutôt sombre")
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.40), "Intermédiaire")
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.50), "Intermédiaire")
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.60), "Intermédiaire")
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.61), "Plutôt claire")
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(1), "Plutôt claire")
        XCTAssertNil(TechnicalChipRules.luminanceBadge(-0.01))
        XCTAssertNil(TechnicalChipRules.luminanceBadge(1.01))
        XCTAssertNil(TechnicalChipRules.luminanceBadge(.nan))
        XCTAssertNil(TechnicalChipRules.luminanceBadge(.infinity))
    }

    func testToneBoundariesApplyToBothEnds() {
        for proportion in [0.0, 0.04, 0.05, 0.20, 0.21, 1.0] {
            XCTAssertEqual(
                TechnicalChipRules.toneBadge(proportion),
                expectedTone(proportion),
                "\(proportion)"
            )
        }
        for invalid in [-0.01, 1.01, Double.nan, Double.infinity] {
            XCTAssertNil(TechnicalChipRules.toneBadge(invalid))
        }
    }

    private func expectedTone(_ proportion: Double) -> String {
        if proportion == 0 { return "Aucun" }
        if proportion < 0.05 { return "Peu" }
        if proportion > 0.20 { return "Nombreux" }
        return "Modérés"
    }
}
