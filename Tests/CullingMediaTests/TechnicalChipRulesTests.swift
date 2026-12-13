import CullingTestSupport
import XCTest
@testable import CullingMedia

/// Frontières de `chips-v1`. Des nombres synthétiques appliquent la règle.
final class TechnicalChipRulesTests: XCTestCase {
    func testTheWordsAndCutsAreTheDescriptiveConvention() {
        XCTAssertEqual(TechnicalChipRules.version, "chips-v1")
        XCTAssertEqual(TechnicalChipRules.luminanceLowerCut, 0.40)
        XCTAssertEqual(TechnicalChipRules.luminanceUpperCut, 0.60)
        XCTAssertEqual(TechnicalChipRules.toneFewCut, 0.05)
        XCTAssertEqual(TechnicalChipRules.toneLargeCut, 0.20)
        XCTAssertEqual(TechnicalFrenchChipRules.disclaimer, "Description des mesures, pas un verdict.")
        XCTAssertEqual(TechnicalFrenchChipRules.sharpnessUnevaluated, "Non évaluée")
    }

    func testSharpnessIsUnevaluatedOnlyWhenTheIndexIsUsable() {
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(nil), .unavailable)
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(-0.01), .unavailable)
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(.nan), .unavailable)
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(.infinity), .unavailable)
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(0), .unevaluated)
        XCTAssertEqual(TechnicalChipRules.sharpnessBadge(12.5), .unevaluated)
        XCTAssertFalse(TechnicalChipRules.varianceIsUsable(nil))
        XCTAssertTrue(TechnicalChipRules.varianceIsUsable(0))
        XCTAssertFalse(TechnicalChipRules.varianceFact(nil).usable)
        XCTAssertTrue(TechnicalChipRules.varianceFact(0).usable)
    }

    func testLuminanceBoundaries() {
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0), .dark)
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.39), .dark)
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.40), .middle)
        XCTAssertEqual(TechnicalChipRules.luminanceBadge(0.61), .bright)
        XCTAssertNil(TechnicalChipRules.luminanceBadge(-0.01))
    }

    func testToneBoundariesApplyToBothEnds() {
        XCTAssertEqual(TechnicalChipRules.toneBadge(0), TechnicalChipRules.ToneBadge.none)
        XCTAssertEqual(TechnicalChipRules.toneBadge(0.04), .few)
        XCTAssertEqual(TechnicalChipRules.toneBadge(0.05), .some)
        XCTAssertEqual(TechnicalChipRules.toneBadge(0.21), .large)
        XCTAssertNil(TechnicalChipRules.toneBadge(-0.01))
    }
}