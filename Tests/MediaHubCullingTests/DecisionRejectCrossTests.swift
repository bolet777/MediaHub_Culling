import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionRejectCrossTests: XCTestCase {
    func testCrossScalesFromListThumbToLargeGridAndStaysInsideTheFrame() throws {
        let list = laidOutTile(width: 32, height: 32)
        let grid = laidOutTile(width: 280, height: 210)
        let portrait = laidOutTile(width: 140, height: 240)
        let landscape = laidOutTile(width: 240, height: 140)
        list.setRejectCross(visible: true)
        grid.setRejectCross(visible: true)
        portrait.setRejectCross(visible: true)
        landscape.setRejectCross(visible: true)
        list.layoutSubtreeIfNeeded()
        grid.layoutSubtreeIfNeeded()
        portrait.layoutSubtreeIfNeeded()
        landscape.layoutSubtreeIfNeeded()

        XCTAssertEqual(
            list.rejectCrossStrokeForTesting,
            RejectCrossInlay.metrics(width: 32, height: 32).stroke,
            accuracy: 0.01
        )
        XCTAssertEqual(
            grid.rejectCrossStrokeForTesting,
            RejectCrossInlay.metrics(width: 280, height: 210).stroke,
            accuracy: 0.01
        )
        XCTAssertEqual(
            portrait.rejectCrossStrokeForTesting,
            landscape.rejectCrossStrokeForTesting,
            accuracy: 0.01
        )
        XCTAssertGreaterThan(grid.rejectCrossStrokeForTesting, list.rejectCrossStrokeForTesting * 4)
        XCTAssertEqual(list.rejectCrossLayerOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertEqual(grid.rejectCrossLayerOpacityForTesting, 1, accuracy: 0.001)

        let inlay = try XCTUnwrap(grid.rejectInlayForTesting)
        let center = sampleImage(inlay, fx: 0.5, fy: 0.5)
        let arm = sampleImage(inlay, fx: 0.72, fy: 0.72)
        XCTAssertEqual(center.alpha, arm.alpha, accuracy: 0.03, "le croisement \(center) ne double pas le bras \(arm)")
        XCTAssertEqual(center.alpha, RejectCrossInlay.bodyOpacity, accuracy: 0.04)
        XCTAssertLessThan(sampleImage(inlay, fx: 0.01, fy: 0.01).alpha, 0.02, "le coin arrondi reste vide")
        XCTAssertEqual(inlay.width, Int((280 * inlayScale(grid)).rounded()))
        XCTAssertEqual(inlay.height, Int((210 * inlayScale(grid)).rounded()))
    }

    func testCrossReadsOnLightAndDarkPhotosWithoutReplacingTheImage() {
        let lightImage = solid(0.94)
        let darkImage = solid(0.06)
        let light = renderedReject(image: lightImage, side: 160)
        let dark = renderedReject(image: darkImage, side: 160)
        let veiled = renderedVeilOnly(image: lightImage, side: 160)

        let lightCenter = sample(light.bitmap, fx: 0.5, fy: 0.5)
        let darkCenter = sample(dark.bitmap, fx: 0.5, fy: 0.5)
        let lightEdge = sample(light.bitmap, fx: 0.5, fy: 0.08)
        let veilCenter = sample(veiled, fx: 0.5, fy: 0.5)
        XCTAssertGreaterThan(
            (lightCenter.red - lightCenter.blue) - (lightEdge.red - lightEdge.blue),
            0.012,
            "clair centre \(lightCenter) bord \(lightEdge)"
        )
        XCTAssertGreaterThan(
            (darkCenter.red - darkCenter.blue) - (lightEdge.red - lightEdge.blue),
            0.01,
            "sombre \(darkCenter)"
        )
        XCTAssertGreaterThan(veilCenter.red - lightCenter.red, 0.08, "le X doit assombrir une photo claire")
        XCTAssertLessThan(veilCenter.red - lightCenter.red, 0.30, "la photo reste lisible sous le X")
        XCTAssertGreaterThan(abs(lightCenter.red - darkCenter.red), 0.12, "la photo reste visible à travers le X")
        XCTAssertTrue(light.tile.imageContentsForTesting === lightImage)
        XCTAssertTrue(dark.tile.imageContentsForTesting === darkImage)
        XCTAssertEqual(light.tile.rejectCrossLayerOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertEqual(light.tile.photoVeilOpacityForTesting, 0.50, accuracy: 0.001)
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

    func testListThumbShowsTheSameCrossAndDropsItOnReuse() throws {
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
        XCTAssertEqual(
            line.tile.rejectCrossStrokeForTesting,
            RejectCrossInlay.metrics(width: 32, height: 32).stroke,
            accuracy: 0.05
        )
        let thumb = try XCTUnwrap(line.tile.rejectInlayForTesting)
        XCTAssertEqual(thumb.width, Int((32 * inlayScale(line.tile)).rounded()))
        XCTAssertLessThan(sampleImage(thumb, fx: 0.02, fy: 0.02).alpha, 0.05)
        XCTAssertEqual(list.decisionIndicator?.symbol, "xmark")

        list.prepareForReuse()
        XCTAssertFalse(line.tile.rejectCrossVisibleForTesting)
        XCTAssertNil(list.decisionIndicator)
    }

    /// Captures hors écran. `CULLING_REJECT_INLAY_SNAPSHOT=<dossier>`. Pas un essai dans la fenêtre.
    func testWriteOffscreenInlayCaptures() throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_REJECT_INLAY_SNAPSHOT"] else {
            throw XCTSkip("CULLING_REJECT_INLAY_SNAPSHOT n'est pas défini : aucune capture.")
        }
        let folder = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let scene = scenic(width: 640, height: 480, dark: false)
        let night = scenic(width: 640, height: 480, dark: true)

        try writeTile(
            image: scene, width: 320, height: 220, selected: false,
            to: folder.appendingPathComponent("paysage-clair.png")
        )
        try writeTile(
            image: scene, width: 320, height: 220, selected: true,
            to: folder.appendingPathComponent("paysage-clair-selection.png")
        )
        try writeTile(
            image: night, width: 280, height: 200, selected: false,
            to: folder.appendingPathComponent("paysage-sombre.png")
        )
        try writeTile(
            image: scene, width: 180, height: 280, selected: false,
            to: folder.appendingPathComponent("portrait.png")
        )
        try writeTile(
            image: scene, width: 32, height: 32, selected: false,
            to: folder.appendingPathComponent("liste-32.png")
        )
        let inlay = try XCTUnwrap(
            RejectCrossInlay.image(width: 320, height: 220, scale: 2, cornerRadius: 10)
        )
        try writePNG(inlay, to: folder.appendingPathComponent("filigrane-seul.png"))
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

    private func renderedVeilOnly(image: CGImage, side: CGFloat) -> Bitmap {
        let tile = laidOutTile(width: side, height: side)
        tile.configure(state: .present, toolTip: "")
        tile.setImage(image)
        tile.setPhotoVeil(opacity: DecisionMarkStyle.rejectVeilOpacity)
        tile.setRejectCross(visible: false)
        tile.layoutSubtreeIfNeeded()
        return render(tile)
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

    private func writeTile(image: CGImage, width: CGFloat, height: CGFloat, selected: Bool, to url: URL) throws {
        let tile = laidOutTile(width: width, height: height)
        tile.configure(state: .present, toolTip: "")
        tile.setImage(image)
        tile.setPhotoVeil(opacity: DecisionMarkStyle.rejectVeilOpacity)
        tile.setRejectCross(visible: true)
        if selected {
            tile.applyChrome(selected: true, role: .primary, grouped: false, fileName: "a.jpg")
        }
        tile.layoutSubtreeIfNeeded()
        let bitmap = render(tile)
        var bytes = bitmap.bytes
        let png: CGImage? = bytes.withUnsafeMutableBytes { raw in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let context = CGContext(
                data: raw.baseAddress, width: bitmap.width, height: bitmap.height, bitsPerComponent: 8,
                bytesPerRow: bitmap.width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            )
            return context?.makeImage()
        }
        try writePNG(try XCTUnwrap(png), to: url)
    }

    private func writePNG(_ image: CGImage, to url: URL) throws {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            XCTFail("PNG \(url.lastPathComponent)")
            return
        }
        try data.write(to: url)
    }

    private func scenic(width: Int, height: Int, dark: Bool) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let sky = dark ? 0.16 : 0.72
        context.setFillColor(CGColor(srgbRed: sky * 0.75, green: sky * 0.82, blue: sky, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(srgbRed: dark ? 0.12 : 0.28, green: dark ? 0.10 : 0.22, blue: dark ? 0.08 : 0.16, alpha: 1))
        context.fillEllipse(in: CGRect(x: width / 8, y: height / 5, width: width / 2, height: height / 2))
        context.setFillColor(CGColor(srgbRed: dark ? 0.45 : 0.86, green: dark ? 0.38 : 0.78, blue: dark ? 0.28 : 0.62, alpha: 1))
        context.saveGState()
        context.translateBy(x: CGFloat(width) * 0.15, y: CGFloat(height) * 0.22)
        context.rotate(by: -0.45)
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(width) * 0.9, height: CGFloat(height) * 0.16))
        context.restoreGState()
        context.setFillColor(CGColor(srgbRed: dark ? 0.55 : 0.95, green: dark ? 0.48 : 0.9, blue: dark ? 0.32 : 0.7, alpha: 1))
        for index in 0 ..< 8 {
            let y = CGFloat(height) * (0.18 + CGFloat(index) * 0.08)
            context.fill(CGRect(x: CGFloat(width) * 0.2, y: y, width: CGFloat(width) * 0.55, height: 3))
        }
        return context.makeImage()!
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

    private func inlayScale(_ tile: TileView) -> CGFloat {
        tile.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    }

    private func sampleImage(
        _ image: CGImage, fx: CGFloat, fy: CGFloat
    ) -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            )!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let x = min(width - 1, max(0, Int((fx * CGFloat(width)).rounded(.down))))
        let y = min(height - 1, max(0, Int((fy * CGFloat(height)).rounded(.down))))
        let index = (y * width + x) * 4
        let alpha = CGFloat(bytes[index + 3]) / 255
        guard alpha > 0 else { return (0, 0, 0, 0) }
        return (
            CGFloat(bytes[index]) / 255 / alpha,
            CGFloat(bytes[index + 1]) / 255 / alpha,
            CGFloat(bytes[index + 2]) / 255 / alpha,
            alpha
        )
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
