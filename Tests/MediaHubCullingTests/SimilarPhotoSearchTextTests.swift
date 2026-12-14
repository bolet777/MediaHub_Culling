import XCTest
import CullingTestSupport
@testable import MediaHubCulling

final class SimilarPhotoSearchTextTests: XCTestCase {
    func testFrenchCopyAndFormattedCounts() {
        XCTAssertEqual(SimilarPhotoSearchText.contextMenuTitle, "Rechercher des photos semblables")
        XCTAssertEqual(
            SimilarPhotoSearchText.chipTitle(fileName: "IMG_1234.JPG"),
            "Semblables à : IMG_1234.JPG"
        )
        XCTAssertEqual(SimilarPhotoSearchText.resultCount(1), "1 photo comparée")
        XCTAssertEqual(SimilarPhotoSearchText.resultCount(1_234), "1 234 photos comparées")
        XCTAssertEqual(
            SimilarPhotoSearchText.partialCoverage,
            "Seules les photos déjà analysées sont comparées."
        )
        XCTAssertEqual(
            SimilarPhotoSearchText.referenceNeedsAnalysis,
            "Cette photo doit d’abord être analysée."
        )
    }

    func testEnglishCopyIsComplete() {
        L10n.resetForTests()
        L10n.locale = Locale(identifier: "en_US")
        defer { L10n.resetForTests() }

        XCTAssertEqual(SimilarPhotoSearchText.contextMenuTitle, "Find Similar Photos")
        XCTAssertEqual(
            SimilarPhotoSearchText.chipTitle(fileName: "IMG_1234.JPG"),
            "Similar to: IMG_1234.JPG"
        )
        XCTAssertEqual(SimilarPhotoSearchText.resultCount(2), "2 photos compared")
        XCTAssertEqual(
            SimilarPhotoSearchText.noComparableCandidate,
            "No other analyzed photo is available to compare."
        )
        XCTAssertEqual(SimilarPhotoSearchText.openAnalysis, "Open Analysis")
    }

    func testLongChipKeepsFullAccessibilityName() {
        let name = String(repeating: "A", count: 60) + ".JPG"
        XCTAssertTrue(SimilarPhotoSearchText.chipTitle(fileName: name).contains("…"))
        XCTAssertTrue(SimilarPhotoSearchText.chipAccessibilityLabel(fileName: name).contains(name))
    }

    func testCopyContainsNoScoreThresholdOrJudgementVocabulary() {
        for language in ForbiddenJudgementWords.declaredLanguages() {
            L10n.resetForTests()
            L10n.locale = Locale(identifier: language == "fr" ? "fr_FR" : "en_US")
            let texts = [
                SimilarPhotoSearchText.contextMenuTitle,
                SimilarPhotoSearchText.chipTitle(fileName: "IMG_1234.JPG"),
                SimilarPhotoSearchText.chipAccessibilityLabel(fileName: "IMG_1234.JPG"),
                SimilarPhotoSearchText.searching,
                SimilarPhotoSearchText.resultCount(12),
                SimilarPhotoSearchText.partialCoverage,
                SimilarPhotoSearchText.noComparableCandidate,
                SimilarPhotoSearchText.referenceNeedsAnalysis,
                SimilarPhotoSearchText.openAnalysis,
                SimilarPhotoSearchText.failed,
            ]
            for text in texts {
                XCTAssertNil(
                    ForbiddenJudgementScan.forbiddenWord(
                        in: text,
                        words: ForbiddenJudgementWords.words(
                            for: language,
                            domain: .similarPhotoSearch
                        )
                    ),
                    "[\(language)] vocabulaire interdit dans « \(text) »"
                )
            }
        }
        L10n.resetForTests()
    }
}
