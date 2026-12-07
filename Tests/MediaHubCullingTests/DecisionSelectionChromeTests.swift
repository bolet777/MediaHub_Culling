import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionSelectionChromeTests: XCTestCase {
    private func photo() -> Photo {
        Photo(
            id: 1, libraryId: 1, relativePath: "a.jpg", fileExtension: "jpg", byteSize: 12,
            modifiedAt: .distantPast, state: .present
        )
    }

    private func image() -> CGImage {
        let data = try! KeywordFixtures.jpeg(shade: 0.4)
        return NSImage(data: data)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    func testCopperBorderWidthsAndRejectVeilWithSelection() {
        let item = PhotoItem()
        _ = item.view
        let shown = image()
        item.configure(photo: photo(), libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.applyThumbnailForTesting(shown)
        item.isSelected = false
        item.setSelectionRole(.none, grouped: false)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 0, accuracy: 0.001)

        item.isSelected = true
        item.setSelectionRole(.primary, grouped: false)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 3, accuracy: 0.001)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 0.50, accuracy: 0.001)
        let cell = item.view as! NoteCellView
        XCTAssertEqual(cell.tile.layer?.opacity ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(cell.tile.layer?.borderColor?.alpha ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(cell.caption.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(cell.band.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(cell.mark.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(item.decisionIndicator?.symbol, "xmark")
        XCTAssertTrue(cell.tile.rejectCrossVisibleForTesting)

        item.updateDecision(.keep)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 3, accuracy: 0.001)
        XCTAssertEqual(cell.tile.layer?.borderColor?.alpha ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(item.decisionIndicator?.symbol, "checkmark")
        XCTAssertFalse(cell.tile.rejectCrossVisibleForTesting)
        XCTAssertTrue(cell.tile.imageContentsForTesting === shown)

        item.updateDecision(.reject)
        item.isSelected = true
        item.setSelectionRole(.selected, grouped: true)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 1, accuracy: 0.001)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 0.50, accuracy: 0.001)
        XCTAssertTrue(cell.tile.rejectCrossVisibleForTesting)
        XCTAssertEqual(cell.tile.layer?.opacity ?? 0, 1, accuracy: 0.001)

        let before = item.decisionIndicator
        item.isSelected = false
        item.setSelectionRole(.none, grouped: false)
        XCTAssertEqual(item.decisionIndicator, before)
    }

    func testBorderColorIsCopperNotDecisionGlyph() {
        let tile = TileView(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
        tile.applyChrome(selected: true, role: .primary, grouped: false, fileName: "a.jpg")
        let border = tile.layer?.borderColor.map { NSColor(cgColor: $0)!.usingColorSpace(.sRGB)! }
        let copper = DecisionMarkStyle.nsSelectionBorder.usingColorSpace(.sRGB)!
        XCTAssertEqual(border?.redComponent ?? 0, copper.redComponent, accuracy: 0.02)
        XCTAssertEqual(border?.greenComponent ?? 0, copper.greenComponent, accuracy: 0.02)
        XCTAssertEqual(border?.blueComponent ?? 0, copper.blueComponent, accuracy: 0.02)
        let keep = DecisionMarkStyle.nsGlyph(.keep).usingColorSpace(.sRGB)!
        XCTAssertFalse(
            abs((border?.redComponent ?? 0) - keep.redComponent) < 0.02
                && abs((border?.greenComponent ?? 0) - keep.greenComponent) < 0.02
                && abs((border?.blueComponent ?? 0) - keep.blueComponent) < 0.02
        )
    }
}