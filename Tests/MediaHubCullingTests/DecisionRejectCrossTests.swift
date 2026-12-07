import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionRejectCrossTests: XCTestCase {
    func testCrossScalesFromListThumbToLargeGridAndStaysInsideTheFrame() {
        let list = laidOutTile(width: 32, height: 32)
        let grid = laidOutTile(width: 280, height: 210)
        list.setRejectCross(visible: true)
        grid.setRejectCross(visible: true)
        list.layoutSubtreeIfNeeded()
        grid.layoutSubtreeIfNeeded()

        let listMetrics = DecisionMarkStyle.rejectCrossMetrics(width: 32, height: 32)
        let gridMetrics = DecisionMarkStyle.rejectCrossMetrics(width: 280, height: 210)
        XCTAssertEqual(list.rejectCrossStrokeForTesting, listMetrics.stroke, accuracy: 0.01)
        XCTAssertEqual(grid.rejectCrossStrokeForTesting, gridMetrics.stroke, accuracy: 0.01)
        XCTAssertEqual(list.rejectCrossHaloStrokeForTesting, listMetrics.haloStroke, accuracy: 0.01)
        XCTAssertGreaterThan(grid.rejectCrossStrokeForTesting, list.rejectCrossStrokeForTesting * 4)
        XCTAssertEqual(list.rejectCrossOpacityForTesting, DecisionMarkStyle.rejectCrossOpacity, accuracy: 0.001)
        XCTAssertEqual(list.rejectCrossHaloOpacityForTesting, DecisionMarkStyle.rejectCrossHaloOpacity, accuracy: 0.001)
        XCTAssertLessThan(list.rejectCrossOpacityForTesting, 1)
        XCTAssertGreaterThan(gridMetrics.span, 0)
        XCTAssertLessThanOrEqual(
            gridMetrics.span + gridMetrics.haloStroke,
            210 - 2 * DecisionMarkStyle.rejectCrossBorderClearance + 0.01
        )
    }

    func testCrossReadsOnLightAndDarkPhotosWithoutReplacingTheImage() {
        let lightImage = solid(0.94)
        let darkImage = solid(0.06)
        let light = renderedReject(image: lightImage, side: 120)
        let dark = renderedReject(image: darkImage, side: 120)
        let plain = renderedKeep(image: lightImage, side: 120)

        let lightCenter = sample(light.bitmap, fx: 0.5, fy: 0.5)
        let darkCenter = sample(dark.bitmap, fx: 0.5, fy: 0.5)
        let plainCenter = sample(plain, fx: 0.5, fy: 0.5)
        XCTAssertGreaterThan(
            lightCenter.red - lightCenter.green,
            plainCenter.red - plainCenter.green + 0.08,
            "clair \(lightCenter) contre photo \(plainCenter)"
        )
        XCTAssertGreaterThan(
            darkCenter.red - darkCenter.green,
            0.12,
            "sombre \(darkCenter)"
        )
        XCTAssertGreaterThan(abs(lightCenter.red - darkCenter.red), 0.04, "la photo reste visible à travers le X")
        XCTAssertTrue(light.tile.imageContentsForTesting === lightImage)
        XCTAssertTrue(dark.tile.imageContentsForTesting === darkImage)
    }

    func testSelectedRejectKeepsACopperEdgeAboveTheCross() {
        let tile = laidOutTile(width: 160, height: 160)
        tile.setImage(solid(0.5))
        tile.setPhotoVeil(opacity: 0.5)
        tile.setRejectCross(visible: true)
        tile.applyChrome(selected: true, role: .primary, grouped: false, fileName: "a.jpg")
        tile.layoutSubtreeIfNeeded()
        XCTAssertEqual(tile.selectionBorderWidthForTesting, 3, accuracy: 0.001)
        XCTAssertEqual(tile.layer?.opacity ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(tile.layer?.borderColor?.alpha ?? 0, 1, accuracy: 0.001)

        let bitmap = render(tile)
        let edge = sample(bitmap, fx: 0.5, fy: 0.01)
        let copper = parts(DecisionMarkStyle.nsSelectionBorder)
        XCTAssertEqual(edge.red, copper.red, accuracy: 0.12, "bord \(edge)")
        XCTAssertEqual(edge.green, copper.green, accuracy: 0.12, "bord \(edge)")
        XCTAssertGreaterThan(edge.red, edge.blue)
    }

    func testCrossDoesNotInterceptClicksOrAddAView() {
        let item = PhotoItem()
        let cell = item.view
        cell.frame = NSRect(x: 8, y: 8, width: 180, height: 220)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 260))
        host.addSubview(cell)
        let photo = Photo(
            id: 1, libraryId: 1, relativePath: "a.jpg", fileExtension: "jpg", byteSize: 12,
            modifiedAt: .distantPast, state: .present
        )
        item.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.applyThumbnailForTesting(solid(0.4))
        cell.layoutSubtreeIfNeeded()

        let note = cell as! NoteCellView
        XCTAssertEqual(cell.subviews.count, 4)
        XCTAssertEqual(note.tile.subviews.count, 3)
        XCTAssertTrue(note.tile.rejectCrossVisibleForTesting)

        let center = host.convert(NSPoint(x: note.tile.bounds.midX, y: note.tile.bounds.midY), from: note.tile)
        let hit = host.hitTest(center)
        XCTAssertTrue(hit === note.tile)

        item.updateDecision(.keep)
        cell.layoutSubtreeIfNeeded()
        XCTAssertFalse(note.tile.rejectCrossVisibleForTesting)
        XCTAssertTrue(host.hitTest(center) === note.tile)

        let star = host.convert(NSPoint(x: 4, y: note.band.bounds.midY), from: note.band)
        XCTAssertTrue(host.hitTest(star) === note.band)
    }

    func testListThumbShowsTheSameCrossAndDropsItOnReuse() {
        let list = PhotoListItem()
        let row = list.view
        row.frame = NSRect(x: 0, y: 0, width: 420, height: PhotoListItem.rowHeight)
        let photo = Photo(
            id: 4, libraryId: 1, relativePath: "b.jpg", fileExtension: "jpg", byteSize: 12,
            modifiedAt: .distantPast, state: .present
        )
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject, noteKey: 0)
        list.applyThumbnailForTesting(solid(0.2))
        row.layoutSubtreeIfNeeded()
        let line = row as! ListRowView
        XCTAssertEqual(line.tile.frame.width, 32, accuracy: 0.1)
        XCTAssertEqual(line.tile.frame.height, 32, accuracy: 0.1)
        XCTAssertTrue(line.tile.rejectCrossVisibleForTesting)
        XCTAssertEqual(line.tile.rejectCrossStrokeForTesting, DecisionMarkStyle.rejectCrossMetrics(width: 32, height: 32).stroke, accuracy: 0.05)
        XCTAssertEqual(list.decisionIndicator?.symbol, "xmark")

        list.prepareForReuse()
        XCTAssertFalse(line.tile.rejectCrossVisibleForTesting)
        XCTAssertNil(list.decisionIndicator)
    }

    private func laidOutTile(width: CGFloat, height: CGFloat) -> TileView {
        let tile = TileView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        tile.layoutSubtreeIfNeeded()
        return tile
    }

    private func renderedReject(image: CGImage, side: CGFloat) -> (tile: TileView, bitmap: Bitmap) {
        let tile = laidOutTile(width: side, height: side)
        tile.configure(state: .present, toolTip: "")
        tile.setImage(image)
        tile.setPhotoVeil(opacity: DecisionMarkStyle.rejectVeilOpacity)
        tile.setRejectCross(visible: true)
        tile.layoutSubtreeIfNeeded()
        return (tile, render(tile))
    }

    private func renderedKeep(image: CGImage, side: CGFloat) -> Bitmap {
        let tile = laidOutTile(width: side, height: side)
        tile.configure(state: .present, toolTip: "")
        tile.setImage(image)
        tile.setPhotoVeil(opacity: 1)
        tile.setRejectCross(visible: false)
        tile.layoutSubtreeIfNeeded()
        return render(tile)
    }

    private func solid(_ shade: CGFloat) -> CGImage {
        let side = 48
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(srgbRed: shade, green: shade, blue: shade, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()!
    }

    private struct Bitmap {
        var width: Int
        var height: Int
        var bytes: [UInt8]
    }

    private func render(_ tile: TileView) -> Bitmap {
        let scale: CGFloat = 2
        let width = Int((tile.bounds.width * scale).rounded())
        let height = Int((tile.bounds.height * scale).rounded())
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            )!
            context.scaleBy(x: scale, y: scale)
            tile.layer?.render(in: context)
        }
        return Bitmap(width: width, height: height, bytes: bytes)
    }

    private func sample(_ bitmap: Bitmap, fx: CGFloat, fy: CGFloat) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let x = min(bitmap.width - 1, max(0, Int((fx * CGFloat(bitmap.width)).rounded(.down))))
        let y = min(bitmap.height - 1, max(0, Int((fy * CGFloat(bitmap.height)).rounded(.down))))
        let index = (y * bitmap.width + x) * 4
        return (
            CGFloat(bitmap.bytes[index]) / 255,
            CGFloat(bitmap.bytes[index + 1]) / 255,
            CGFloat(bitmap.bytes[index + 2]) / 255
        )
    }

    private func parts(_ color: NSColor) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let converted = color.usingColorSpace(.sRGB) ?? color
        return (converted.redComponent, converted.greenComponent, converted.blueComponent)
    }
}
