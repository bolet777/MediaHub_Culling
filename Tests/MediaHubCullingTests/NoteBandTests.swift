import XCTest
@testable import MediaHubCulling

final class NoteBandTests: XCTestCase {
    func testTheKeyPaintsStarsOrReviewAndZeroIsNotReview() {
        XCTAssertEqual(NoteBand(key: 0), .stars(0))
        XCTAssertEqual(NoteBand(key: 0).kind, .stars)
        XCTAssertEqual(NoteBand(key: 0).filledCount, 0)
        XCTAssertEqual(NoteBand(key: 0).accessibilityLabel, "Sans note")

        XCTAssertEqual(NoteBand(key: 1).accessibilityLabel, "1 étoile")
        XCTAssertEqual(NoteBand(key: 4).filledCount, 4)
        XCTAssertEqual(NoteBand(key: 4).accessibilityLabel, "4 étoiles")
        XCTAssertEqual(NoteBand(key: 5).filledCount, 5)

        let review = NoteBand(key: -1)
        XCTAssertEqual(review, .review)
        XCTAssertEqual(review.kind, .review)
        XCTAssertNil(review.filledCount)
        XCTAssertEqual(review.accessibilityLabel, "À vérifier")
        XCTAssertNotEqual(review.accessibilityLabel, NoteBand(key: 0).accessibilityLabel)
    }

    func testTheMenuUsesTheSevenExistingChoicesAndTheSameCounts() {
        XCTAssertEqual(StarFilterMenu.choices.count, 7)
        XCTAssertEqual(StarFilterMenu.buttonTitle(nil), "Étoiles")
        XCTAssertEqual(StarFilterMenu.buttonTitle(.atLeast(3)), "Au moins 3 étoiles")
        XCTAssertEqual(StarFilterMenu.buttonTitle(.review), "À vérifier")
        let counts = (unrated: 2, atLeast: [1: 4, 3: 1], review: 1)
        XCTAssertEqual(StarFilterMenu.count(.unrated, in: counts), 2)
        XCTAssertEqual(StarFilterMenu.count(.atLeast(3), in: counts), 1)
        XCTAssertEqual(StarFilterMenu.count(.atLeast(2), in: counts), 0)
        XCTAssertEqual(StarFilterMenu.count(.review, in: counts), 1)
        XCTAssertEqual(
            NoteFilterText.rowLabel(.atLeast(3), count: StarFilterMenu.count(.atLeast(3), in: counts)),
            "Au moins 3 étoiles, 1 photo"
        )
    }
}
