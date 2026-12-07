import CullingCore
@testable import MediaHubCulling
import XCTest

final class NoteCompactStarTests: XCTestCase {
  func testZeroOneClearSequence() {
    XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: nil), PhotoRating(1))
    XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: 1), nil)
  }

  func testThreeOneClearSequence() {
    XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: 3), PhotoRating(1))
    XCTAssertNil(ThumbnailStarClick.value(clicked: 1, current: 1))
  }

  func testOtherRanksSetValue() {
    XCTAssertEqual(ThumbnailStarClick.value(clicked: 4, current: 1), PhotoRating(4))
    XCTAssertEqual(ThumbnailStarClick.value(clicked: 5, current: nil), PhotoRating(5))
  }
}