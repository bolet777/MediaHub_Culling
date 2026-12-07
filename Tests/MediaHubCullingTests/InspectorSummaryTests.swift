import CoreGraphics
@testable import MediaHubCulling
import XCTest

/// Règles pures du résumé. `specs/035-inspecteur-lateral-compact/data-model.md` :
/// `ResumeMotsCles.visibleCount`, `ResumeMotsCles.hiddenCount`.
final class InspectorSummaryTests: XCTestCase {
    func testSixWidthsKeepTwoPillsAndTheOverflow() {
        let widths = [CGFloat](repeating: 40, count: 6)
        let fit = ResumeMotsCles.fit(widths: widths, slot: 40 + 6 + 40 + 6 + 28, spacing: 6, overflowWidth: { _ in 28 })
        XCTAssertEqual(fit.visibleCount, 2)
        XCTAssertEqual(fit.hiddenCount, 4)
    }

    func testEveryPillFitsWithoutOverflow() {
        let fit = ResumeMotsCles.fit(widths: [30, 30, 30], slot: 200, spacing: 6, overflowWidth: { _ in 28 })
        XCTAssertEqual(fit.visibleCount, 3)
        XCTAssertEqual(fit.hiddenCount, 0)
    }

    func testASingleLabelWiderThanTheSlotStaysVisible() {
        let fit = ResumeMotsCles.fit(widths: [400], slot: 80, spacing: 6, overflowWidth: { _ in 28 })
        XCTAssertEqual(fit.visibleCount, 1)
        XCTAssertEqual(fit.hiddenCount, 0)
    }

    func testTheInputOrderIsKeptAndAtLeastOnePillRemains() {
        let fit = ResumeMotsCles.fit(widths: [90, 10, 10], slot: 50, spacing: 6, overflowWidth: { _ in 28 })
        XCTAssertEqual(fit.visibleCount, 1, "le premier, le plus large, reste : l'ordre n'est pas réarrangé")
        XCTAssertEqual(fit.hiddenCount, 2)
        XCTAssertEqual(ResumeMotsCles.fit(widths: [], slot: 100, spacing: 6, overflowWidth: { _ in 28 }).visibleCount, 0)
    }
}
