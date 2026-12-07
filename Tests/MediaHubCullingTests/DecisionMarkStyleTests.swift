import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

final class DecisionMarkStyleTests: XCTestCase {
    func testGlyphsAndDiscsDifferAndVeilIsEightyPercent() {
        let keep = parts(DecisionMarkStyle.nsGlyph(.keep))
        let maybe = parts(DecisionMarkStyle.nsGlyph(.maybe))
        let reject = parts(DecisionMarkStyle.nsGlyph(.reject))
        XCTAssertGreaterThan(keep.green, keep.red)
        XCTAssertGreaterThan(keep.green, keep.blue)
        XCTAssertGreaterThan(maybe.red, maybe.blue)
        XCTAssertGreaterThan(maybe.green, maybe.blue)
        XCTAssertGreaterThan(reject.red, reject.green)
        XCTAssertGreaterThan(reject.red, reject.blue)

        XCTAssertNotEqual(DecisionMarkStyle.nsDisc(.keep), DecisionMarkStyle.nsGlyph(.keep))
        XCTAssertNotEqual(DecisionMarkStyle.nsDisc(.maybe), DecisionMarkStyle.nsGlyph(.maybe))
        XCTAssertNotEqual(DecisionMarkStyle.nsDisc(.reject), DecisionMarkStyle.nsGlyph(.reject))

        XCTAssertEqual(DecisionMarkStyle.rejectVeilOpacity, 0.80, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(DecisionMarkStyle.rejectVeilOpacity, DecisionMarkStyle.rejectVeilOpacityMin)
        XCTAssertLessThanOrEqual(DecisionMarkStyle.rejectVeilOpacity, DecisionMarkStyle.rejectVeilOpacityMax)

        let copper = parts(DecisionMarkStyle.nsSelectionBorder)
        let keepGlyph = parts(DecisionMarkStyle.nsGlyph(.keep))
        let rejectGlyph = parts(DecisionMarkStyle.nsGlyph(.reject))
        XCTAssertEqual(copper.red, parts(Theme.nsCopper).red, accuracy: 0.01)
        XCTAssertEqual(DecisionMarkStyle.nsGlyph(.maybe), Theme.nsCopper)
        XCTAssertFalse(colorsEqual(copper, keepGlyph))
        XCTAssertFalse(colorsEqual(copper, rejectGlyph))
    }

    func testThemeDelegatesToTheSharedStyle() {
        for decision in [PhotoDecision.keep, .maybe, .reject] {
            XCTAssertEqual(Theme.nsDecisionDisc(decision), DecisionMarkStyle.nsDisc(decision))
            XCTAssertEqual(Theme.nsDecisionTint(decision), DecisionMarkStyle.nsGlyph(decision))
        }
    }

    func testNoneDecisionHasNoMarkAssets() {
        XCTAssertEqual(DecisionMarkStyle.decisionText(nil), "Décision : Sans décision")
    }

    private func parts(_ color: NSColor) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let converted = color.usingColorSpace(.sRGB) ?? color
        return (converted.redComponent, converted.greenComponent, converted.blueComponent)
    }

    private func colorsEqual(_ a: (CGFloat, CGFloat, CGFloat), _ b: (CGFloat, CGFloat, CGFloat)) -> Bool {
        abs(a.0 - b.0) < 0.02 && abs(a.1 - b.1) < 0.02 && abs(a.2 - b.2) < 0.02
    }
}