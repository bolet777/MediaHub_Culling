import XCTest
@testable import CullingCore

final class KeywordAssociationRulesTests: XCTestCase {
    func testNomSaisiCleanedAndComparisonKey() {
        XCTAssertEqual(NomSaisi("").cleaned, "")
        XCTAssertEqual(NomSaisi("   ").comparisonKey, "")
        XCTAssertEqual(NomSaisi("  Architecture  ").cleaned, "Architecture")
        XCTAssertEqual(NomSaisi("Architecture").comparisonKey, NomSaisi("architecture").comparisonKey)
        XCTAssertEqual(NomSaisi("  Architecture  ").comparisonKey, NomSaisi("Architecture").comparisonKey)
        XCTAssertNotEqual(NomSaisi("Architecture").comparisonKey, NomSaisi("Architécture").comparisonKey)
        XCTAssertEqual(NomSaisi("Lieux/Architecture").cleaned, "Lieux/Architecture")
        XCTAssertFalse(NomSaisi("Lieux/Architecture").comparisonKey.contains("\u{1F}"))
        XCTAssertEqual(NomSaisi("Lieux|Ville").cleaned, "Lieux|Ville")
        XCTAssertEqual(NomSaisi("Lieux › Architecture").cleaned, "Lieux › Architecture")
        XCTAssertEqual(NomSaisi("A\u{1F}B").cleaned, "AB")
    }

    func testPresenceAndLecture() {
        let common = PresenceMotCle(pathKey: "a", presentCount: 2, targetedCount: 2)
        XCTAssertEqual(common.coverage, .common)
        let partial = PresenceMotCle(pathKey: "b", presentCount: 1, targetedCount: 2)
        XCTAssertEqual(partial.coverage, .partial)
        XCTAssertEqual(LectureSelection.make(states: [.noKeyword], presenceCount: 0, incomplete: false).kind, .empty)
        XCTAssertEqual(LectureSelection.make(states: [.pending], presenceCount: 0, incomplete: false).kind, .waiting)
        XCTAssertEqual(LectureSelection.make(states: [.unread], presenceCount: 0, incomplete: false).kind, .failed)
        XCTAssertEqual(LectureSelection.make(states: [.pending, .withKeywords], presenceCount: 1, incomplete: false).kind, .mixed)
        XCTAssertEqual(LectureSelection.make(states: [.withKeywords], presenceCount: 1, incomplete: false).kind, .ready)
    }

    func testAbsorption() {
        XCTAssertTrue(KeywordAbsorption.flatWouldMerge(name: "Architecture", hierarchicalPaths: [["Lieux", "Architecture"]]))
        XCTAssertFalse(KeywordAbsorption.flatWouldMerge(
            name: "Architecture", hierarchicalPaths: [["Lieux", "Architecture"], ["Villes", "Architecture"]]
        ))
    }
}
