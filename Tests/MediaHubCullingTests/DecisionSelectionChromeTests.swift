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
        item.configure(photo: photo(), libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.applyThumbnailForTesting(image())
        item.isSelected = false
        item.setSelectionRole(.none, grouped: false)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 0, accuracy: 0.001)

        item.isSelected = true
        item.setSelectionRole(.primary, grouped: false)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 3, accuracy: 0.001)
        XCTAssertEqual(item.photoVeilOpacityForTesting, DecisionMarkStyle.rejectVeilOpacity, accuracy: 0.001)

        item.isSelected = true
        item.setSelectionRole(.selected, grouped: true)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 1, accuracy: 0.001)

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