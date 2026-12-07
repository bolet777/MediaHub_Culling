import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionVeilTests: XCTestCase {
    private func jpegImage() -> CGImage {
        let data = try! KeywordFixtures.jpeg(shade: 0.5)
        return NSImage(data: data)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    private func presentPhoto() -> Photo {
        Photo(
            id: 1, libraryId: 1, relativePath: "x.jpg", fileExtension: "jpg", byteSize: 20,
            modifiedAt: .distantPast, state: .present
        )
    }

    func testRejectVeilOnlyOnImageLayerAndTransitions() {
        let photo = presentPhoto()
        let item = PhotoItem()
        _ = item.view
        item.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.view.layoutSubtreeIfNeeded()
        let image = jpegImage()
        item.applyThumbnailForTesting(image)
        item.updateDecision(.reject)

        let cell = item.view as! NoteCellView
        XCTAssertTrue(cell.tile.imageContentsForTesting === image)
        XCTAssertEqual(item.photoVeilOpacityForTesting, DecisionMarkStyle.rejectVeilOpacity, accuracy: 0.001)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 0.50, accuracy: 0.001)
        XCTAssertEqual(item.view.alphaValue, 1)
        XCTAssertEqual(item.decisionIndicator?.symbol, "xmark")
        XCTAssertTrue(cell.tile.rejectCrossVisibleForTesting)
        assertChromeFullyOpaque(caption: cell.caption, band: cell.band, mark: cell.mark, tile: cell.tile)

        item.updateDecision(.keep)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertFalse(cell.tile.rejectCrossVisibleForTesting)
        XCTAssertTrue(cell.tile.imageContentsForTesting === image)
        XCTAssertEqual(item.decisionIndicator?.symbol, "checkmark")
        assertChromeFullyOpaque(caption: cell.caption, band: cell.band, mark: cell.mark, tile: cell.tile)

        item.updateDecision(.maybe)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertTrue(cell.tile.imageContentsForTesting === image)
        XCTAssertEqual(item.decisionIndicator?.symbol, "clock")

        item.updateDecision(nil)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertFalse(cell.tile.rejectCrossVisibleForTesting)
        XCTAssertNil(item.decisionIndicator)
        XCTAssertTrue(cell.tile.imageContentsForTesting === image)
    }

    func testUnavailableUnreadableAndMissingImageStayAtFullOpacity() {
        let item = PhotoItem()
        _ = item.view
        let states: [PhotoState] = [.unavailable, .unreadable]
        for state in states {
            let photo = Photo(
                id: 2, libraryId: 1, relativePath: "y.jpg", fileExtension: "jpg", byteSize: 20,
                modifiedAt: .distantPast, state: state
            )
            item.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
            XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
            XCTAssertTrue(item.view is NoteCellView)
            XCTAssertTrue((item.view as! NoteCellView).tile.rejectCrossVisibleForTesting)
        }
        item.configure(photo: presentPhoto(), libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001, "pas d'image : pas de voile")
        XCTAssertTrue((item.view as! NoteCellView).tile.rejectCrossVisibleForTesting)
    }

    func testReuseResetsVeilAndDecodedImageIsUnchanged() {
        let image = jpegImage()
        let item = PhotoItem()
        _ = item.view
        item.configure(photo: presentPhoto(), libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.applyThumbnailForTesting(image)
        item.updateDecision(.reject)
        let before = image.dataProvider?.data as Data?

        item.prepareForReuse()
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertFalse((item.view as! NoteCellView).tile.rejectCrossVisibleForTesting)
        XCTAssertNil(item.decisionIndicator)
        XCTAssertEqual(item.selectionBorderWidthForTesting, 0, accuracy: 0.001)
        XCTAssertNil((item.view as! NoteCellView).tile.imageContentsForTesting)

        var kept = presentPhoto()
        kept.relativePath = "z.jpg"
        item.configure(photo: kept, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .keep)
        item.applyThumbnailForTesting(image)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertTrue((item.view as! NoteCellView).tile.imageContentsForTesting === image)
        let after = image.dataProvider?.data as Data?
        XCTAssertEqual(before, after)

        item.prepareForReuse()
        var again = presentPhoto()
        again.id = 9
        again.relativePath = "again.jpg"
        item.configure(photo: again, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.applyThumbnailForTesting(image)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 0.50, accuracy: 0.001)
        XCTAssertTrue((item.view as! NoteCellView).tile.rejectCrossVisibleForTesting)
        XCTAssertEqual(item.decisionIndicator?.symbol, "xmark")
        XCTAssertEqual(before, image.dataProvider?.data as Data?)
    }

    func testListModeVeilAndModeSwitchReuse() {
        let photo = presentPhoto()
        let list = PhotoListItem()
        _ = list.view
        let image = jpegImage()
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject, noteKey: 0)
        list.applyThumbnailForTesting(image)
        list.updateDecision(.reject)
        let row = list.view as! ListRowView
        XCTAssertEqual(list.photoVeilOpacityForTesting, 0.50, accuracy: 0.001)
        XCTAssertEqual(list.view.alphaValue, 1)
        XCTAssertTrue(row.tile.imageContentsForTesting === image)
        XCTAssertEqual(list.decisionIndicator?.symbol, "xmark")
        XCTAssertTrue(row.tile.rejectCrossVisibleForTesting)
        assertChromeFullyOpaque(caption: row.caption, band: row.band, mark: row.mark, tile: row.tile)

        list.prepareForReuse()
        XCTAssertFalse((list.view as! ListRowView).tile.rejectCrossVisibleForTesting)
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: nil, noteKey: 0)
        XCTAssertEqual(list.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertFalse((list.view as! ListRowView).tile.rejectCrossVisibleForTesting)
        XCTAssertNil(list.decisionIndicator)
        XCTAssertEqual(list.selectionBorderWidthForTesting, 0, accuracy: 0.001)

        list.prepareForReuse()
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .keep, noteKey: 0)
        list.applyThumbnailForTesting(image)
        XCTAssertEqual(list.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertEqual(list.decisionIndicator?.symbol, "checkmark")
        XCTAssertTrue((list.view as! ListRowView).tile.imageContentsForTesting === image)
    }

    func testViewerAndComparisonDoNotApplyPhotoVeil() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sources = [
            root.appendingPathComponent("Sources/MediaHubCulling/PhotoViewer.swift"),
            root.appendingPathComponent("Sources/MediaHubCulling/PhotoComparison.swift"),
            root.appendingPathComponent("Sources/MediaHubCulling/PhotoPreview.swift"),
        ]
        for path in sources {
            let text = try String(contentsOf: path, encoding: .utf8)
            XCTAssertFalse(text.contains("DecisionMarkStyle.photoVeilOpacity"))
            XCTAssertFalse(text.contains("setPhotoVeil"))
            XCTAssertFalse(text.contains("setRejectCross"))
        }
    }

    private func assertChromeFullyOpaque(caption: NSView, band: NSView, mark: NSView, tile: NSView) {
        XCTAssertEqual(caption.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(band.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(mark.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(tile.alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(tile.layer?.opacity ?? 0, 1, accuracy: 0.001)
        for subview in band.subviews {
            XCTAssertEqual(subview.alphaValue, 1, accuracy: 0.001)
        }
    }
}