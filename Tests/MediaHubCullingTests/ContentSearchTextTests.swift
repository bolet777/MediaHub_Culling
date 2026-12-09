import XCTest
@testable import MediaHubCulling

final class ContentSearchTextTests: XCTestCase {
    func testForbiddenWordsAbsent() {
        let lowered = ContentSearchText.allUserFacingStrings.map { $0.lowercased() }
        for word in ContentSearchText.forbiddenWords {
            XCTAssertFalse(
                lowered.contains { $0.contains(word.lowercased()) },
                "mot interdit « \(word) » trouvé"
            )
        }
    }

    func testNoDecimalProximityScoresInStrings() {
        let pattern = #"\d+[.,]\d+"#
        let regex = try! NSRegularExpression(pattern: pattern)
        for text in ContentSearchText.allUserFacingStrings {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            XCTAssertNil(regex.firstMatch(in: text, range: range), "nombre décimal dans « \(text) »")
        }
    }

    func testEachPanelStateHasDistinctCopy() {
        let titles = [
            ContentSearchText.Panel.noModelTitle,
            ContentSearchText.Panel.importingTitle,
            ContentSearchText.Panel.importFailedTitle,
            ContentSearchText.Panel.damagedTitle,
            ContentSearchText.Panel.analyzeTitle,
            ContentSearchText.Panel.nothingInViewTitle,
            ContentSearchText.Panel.tooLargeTitle,
            ContentSearchText.Panel.offlineTitle,
            ContentSearchText.preparingModel,
            ContentSearchText.searching,
        ]
        XCTAssertEqual(Set(titles).count, titles.count)
    }
}