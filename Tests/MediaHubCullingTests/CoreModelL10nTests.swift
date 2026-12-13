import CullingCore
import CullingMedia
import XCTest

@testable import MediaHubCulling

final class CoreModelL10nTests: XCTestCase {
    func testFilterCriteriaSummaryMatchesPriorCoreText() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()

        XCTAssertEqual(CoreModelL10n.filterCriteriaSummary(FilterCriteria()), "")
        let all = FilterCriteria(
            decisions: [.maybe, .keep], stars: .atLeast(4), keyword: ["Lieux", "Architecture"], name: "tour", formats: [.heic, .jpeg]
        )
        XCTAssertEqual(
            CoreModelL10n.filterCriteriaSummary(all),
            "Décisions : Conserver, À revoir · Étoiles : Au moins 4 étoiles · Mot-clé : Lieux › Architecture · Nom : « tour » · Format : JPEG, HEIC"
        )
        XCTAssertEqual(
            CoreModelL10n.filterCriteriaSummary(FilterCriteria(stars: .atLeast(1))),
            "Étoiles : Au moins 1 étoile"
        )
    }

    func testRatingConflictSentenceMatchesPriorCoreText() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        let facts = RatingSyncRules.conflictFacts(localStars: 4, file: .stars(5))
        let sentence = CoreModelL10n.ratingConflictSentence(facts)
        XCTAssertTrue(sentence.contains("4 étoiles"))
        XCTAssertTrue(sentence.contains("5 étoiles"))
        XCTAssertTrue(sentence.contains("n'a été écrasée"))
    }

    func testCoupleWriteReportMatchesPriorFrenchText() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        XCTAssertEqual(
            CoreModelL10n.coupleWriteReport(.jpegWrittenDNGLocal),
            "JPEG écrit · DNG : dans Culling uniquement"
        )
    }

    func testKeywordHierarchyFailureMessageMatchesPriorFrenchText() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        XCTAssertEqual(
            KeywordWriteL10n.failureMessage(.hierarchyNotWritten),
            "la hiérarchie n'est pas écrite"
        )
    }

    func testCollectionRuleDisplayTextMatchesPriorCoreText() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        let rule = CollectionRule.keyword(components: ["Lieux", "Architecture"])
        XCTAssertEqual(
            CoreModelL10n.collectionRuleDisplayText(rule),
            "Mot-clé : Lieux › Architecture"
        )
    }

    func testTechnicalChipFrenchMatchesPriorMediaTests() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        XCTAssertEqual(TechnicalL10n.sharpnessChip(.unavailable), "Indisponible")
        XCTAssertEqual(TechnicalL10n.luminanceChip(.middle), "Intermédiaire")
        XCTAssertEqual(TechnicalL10n.luminanceChip(.bright), "Plutôt claire")
    }
}