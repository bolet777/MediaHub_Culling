import CullingCore
import CullingMedia
import XCTest

final class ContentSearchWeakMatchPresentationTests: XCTestCase {
    func testWeakBannerUsesCatalogKeys() {
        let coverage = CoverageReport(entriesInView: 100, eligible: 80, shown: 80)
        let presentation = ContentSearchWeakMatchPresentation.make(
            matchStrength: .weak,
            coverage: coverage,
            showDespiteWeakMatch: false
        )
        XCTAssertEqual(presentation.bannerTitle, .bannerTitle)
        XCTAssertEqual(presentation.bannerSubtitle, .bannerSubtitle)
        XCTAssertTrue(presentation.showDespiteWeakMatchButton)
        XCTAssertTrue(presentation.gridDimmedForWeakMatch)
    }

    func testClearMatchHasNoBannerKeys() {
        let coverage = CoverageReport(entriesInView: 100, eligible: 80, shown: 80)
        let presentation = ContentSearchWeakMatchPresentation.make(
            matchStrength: .clear,
            coverage: coverage,
            showDespiteWeakMatch: false
        )
        XCTAssertNil(presentation.bannerTitle)
        XCTAssertNil(presentation.bannerSubtitle)
    }
}