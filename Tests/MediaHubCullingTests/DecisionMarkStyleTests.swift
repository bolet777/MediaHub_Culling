import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

final class DecisionMarkStyleTests: XCTestCase {
    func testGlyphsDiscsRejectVeilAndCrossContrast() {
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
        assertSameColor(DecisionMarkStyle.nsGlyph(.reject), NSColor(hex: 0xE09A88))
        assertSameColor(DecisionMarkStyle.nsDisc(.reject), NSColor(hex: 0x4A342F))

        XCTAssertEqual(DecisionMarkStyle.rejectVeilOpacity, 0.50, accuracy: 0.0001)
        XCTAssertEqual(
            DecisionMarkStyle.photoVeilOpacity(decision: .reject, state: .present, hasImage: true),
            0.50,
            accuracy: 0.0001
        )
        for decision in [PhotoDecision.keep, .maybe, nil] {
            XCTAssertEqual(
                DecisionMarkStyle.photoVeilOpacity(decision: decision, state: .present, hasImage: true),
                1,
                accuracy: 0.0001
            )
        }

        let rejectContrast = contrast(DecisionMarkStyle.nsGlyph(.reject), DecisionMarkStyle.nsDisc(.reject))
        let keepContrast = contrast(DecisionMarkStyle.nsGlyph(.keep), DecisionMarkStyle.nsDisc(.keep))
        let maybeContrast = contrast(DecisionMarkStyle.nsGlyph(.maybe), DecisionMarkStyle.nsDisc(.maybe))
        XCTAssertGreaterThan(rejectContrast, keepContrast)
        XCTAssertGreaterThan(rejectContrast, maybeContrast)
        XCTAssertGreaterThanOrEqual(rejectContrast, 4.5)
        XCTAssertFalse(colorsEqual(parts(DecisionMarkStyle.nsDisc(.reject)), parts(Theme.nsCard)))

        XCTAssertGreaterThan(RejectCrossInlay.bodyOpacity, 0.15, "0,13 disparaissait sur une photo claire voilée")
        XCTAssertLessThan(RejectCrossInlay.bodyOpacity, 0.65)
        XCTAssertGreaterThan(RejectCrossInlay.shadowMix, 0)
        XCTAssertLessThan(RejectCrossInlay.shadowMix, 1)
        XCTAssertGreaterThan(RejectCrossInlay.highlightMix, 0)
        XCTAssertLessThan(RejectCrossInlay.highlightMix, 1)
        let body = parts(NSColor(hex: RejectCrossInlay.bodyHex))
        let glyph = parts(NSColor(hex: 0xE09A88))
        XCTAssertLessThan(body.red - body.blue, glyph.red - glyph.blue, "le filigrane est moins saturé que la petite croix")
        let small = RejectCrossInlay.metrics(width: 32, height: 32)
        let large = RejectCrossInlay.metrics(width: 280, height: 210)
        let wide = RejectCrossInlay.metrics(width: 280, height: 140)
        let tall = RejectCrossInlay.metrics(width: 140, height: 280)
        XCTAssertGreaterThan(large.stroke, small.stroke * 4)
        XCTAssertEqual(wide.stroke, tall.stroke, accuracy: 0.01, "le trait suit le petit côté")
        XCTAssertGreaterThan(small.stroke, 32 * 0.2)
        XCTAssertGreaterThan(large.stroke, 210 * 0.2)
        XCTAssertFalse(DecisionMarkStyle.showsRejectCross(decision: .keep))
        XCTAssertFalse(DecisionMarkStyle.showsRejectCross(decision: .maybe))
        XCTAssertFalse(DecisionMarkStyle.showsRejectCross(decision: nil))
        XCTAssertTrue(DecisionMarkStyle.showsRejectCross(decision: .reject))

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

    private func assertSameColor(_ color: NSColor, _ expected: NSColor) {
        let left = parts(color)
        let right = parts(expected)
        XCTAssertEqual(left.red, right.red, accuracy: 0.01)
        XCTAssertEqual(left.green, right.green, accuracy: 0.01)
        XCTAssertEqual(left.blue, right.blue, accuracy: 0.01)
    }

    private func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let lighter = max(luminance(a), luminance(b))
        let darker = min(luminance(a), luminance(b))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func luminance(_ color: NSColor) -> CGFloat {
        let converted = color.usingColorSpace(.sRGB) ?? color
        func channel(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(converted.redComponent)
            + 0.7152 * channel(converted.greenComponent)
            + 0.0722 * channel(converted.blueComponent)
    }
}