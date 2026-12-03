import CullingCore
import CullingMedia
import XCTest

final class RatingRulesTests: XCTestCase {
    func testAUniformGroupNamesTheSharedState() {
        let all = GroupRatingSummary.make(ids: [1, 2, 3], ratings: [1: PhotoRating(4)!, 2: PhotoRating(4)!, 3: PhotoRating(4)!])
        XCTAssertTrue(all.isUniform)
        XCTAssertEqual(all.uniformRating, PhotoRating(4))
        XCTAssertNil(all.mixedPhrase)
        XCTAssertEqual(GroupRatingSummary.stateName(all.uniformRating), "4 étoiles")

        let none = GroupRatingSummary.make(ids: [1, 2], ratings: [:])
        XCTAssertTrue(none.isUniform)
        XCTAssertNil(none.uniformRating)
        XCTAssertEqual(GroupRatingSummary.stateName(none.uniformRating), "Sans note")
        XCTAssertEqual(none.counts[0], 2)
    }

    func testAMixedPhraseOmitsEmptyCountsAndEndsWithSansNote() {
        let summary = GroupRatingSummary.make(
            ids: [1, 2, 3, 4, 5, 6, 7],
            ratings: [1: PhotoRating(5)!, 2: PhotoRating(5)!, 3: PhotoRating(1)!]
        )
        XCTAssertFalse(summary.isUniform)
        XCTAssertNil(summary.uniformRating)
        XCTAssertNil(summary.counts[2])
        XCTAssertNil(summary.counts[3])
        XCTAssertNil(summary.counts[4])
        XCTAssertEqual(
            summary.mixedPhrase,
            "Notes variées : 5 étoiles : 2 · 1 étoile : 1 · sans note : 4"
        )
    }

    func testADuplicateIdentifierIsCountedOnce() {
        let summary = GroupRatingSummary.make(ids: [1, 1, 2], ratings: [1: PhotoRating(2)!])
        XCTAssertEqual(summary.total, 2)
        XCTAssertEqual(summary.counts[2], 1)
        XCTAssertEqual(summary.counts[0], 1)
    }
}
