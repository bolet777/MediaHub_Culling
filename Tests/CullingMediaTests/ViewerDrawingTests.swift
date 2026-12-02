import CoreGraphics
import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 009, T006 : le **dessin** à 100 % sur un bitmap : une grille de lignes d'un pixel doit ressortir **identique
/// à la source, pixel pour pixel**, sans interpolation, à chaque facteur d'échelle, avec l'origine alignée sur la
/// grille physique. Ce test prouve la fonction de dessin ; le rendu d'une vraie fenêtre sur un vrai écran reste un
/// contrôle manuel (capture d'écran de la mire).
final class ViewerDrawingTests: XCTestCase {
    /// Source : lignes d'un pixel alternées (noir / blanc) et colonnes colorées tous les 3 pixels, en RGBA.
    private func gridSource(width: Int, height: Int) throws -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let o = (y * width + x) * 4
                var (r, g, b): (UInt8, UInt8, UInt8) = y % 2 == 0 ? (0, 0, 0) : (255, 255, 255)
                if x % 3 == 0 { (r, g, b) = (230, 40, 40) }
                if x % 7 == 0, y % 2 == 1 { (r, g, b) = (30, 60, 220) }
                bytes[o] = r; bytes[o + 1] = g; bytes[o + 2] = b; bytes[o + 3] = 255
            }
        }
        return try ViewerFixtures.image(fromRGBA: bytes, width: width, height: height)
    }

    /// Bitmap de `zonePoints × scale` pixels dont le contexte est exprimé en points.
    private func context(zoneWidth: Int, zoneHeight: Int, scale: Double) throws -> (CGContext, Int, Int) {
        let pw = Int((Double(zoneWidth) * scale).rounded()), ph = Int((Double(zoneHeight) * scale).rounded())
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
        ctx.scaleBy(x: scale, y: scale)
        return (ctx, pw, ph)
    }

    private func rendered(_ ctx: CGContext) throws -> CGImage { try XCTUnwrap(ctx.makeImage()) }

    /// Compare la source à la région du bitmap où elle doit se trouver (origine du bitmap en haut à gauche).
    private func assertIdentical(
        _ output: CGImage, to source: CGImage, atPixelX px: Int, y py: Int, _ message: String,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let out = try ViewerFixtures.pixels(of: output)
        let src = try ViewerFixtures.pixels(of: source)
        var differing = 0
        for y in 0..<source.height {
            for x in 0..<source.width {
                let o = ((py + y) * output.width + (px + x)) * 4, s = (y * source.width + x) * 4
                if out[o] != src[s] || out[o + 1] != src[s + 1] || out[o + 2] != src[s + 2] { differing += 1 }
            }
        }
        XCTAssertEqual(differing, 0, "\(message) : \(differing) pixels diffèrent de la source", file: file, line: line)
    }

    func testAOnePixelGridIsDrawnPixelForPixelAtEveryScaleWithoutInterpolation() throws {
        let source = try gridSource(width: 60, height: 40)
        for scale in [1.0, 2.0, 3.0] {
            for flipped in [false, true] {
                let (ctx, _, ph) = try context(zoneWidth: 80, zoneHeight: 60, scale: scale)
                if flipped {
                    // Vue retournée : origine en haut à gauche, y vers le bas.
                    ctx.translateBy(x: 0, y: 60)
                    ctx.scaleBy(x: 1, y: -1)
                }
                // Origine en points, volontairement pas sur la grille physique pour b > 1.
                let origin = ViewerPoint(x: 5.1, y: 4.2)
                let size = ViewerGeometry.displaySizeInPoints(imageWidth: 60, imageHeight: 40, zoom: 1, scale: scale)
                ViewerDrawing.draw(source, in: ctx, origin: origin, size: size, scale: scale, interpolation: .none, flipped: flipped, canvasHeight: 60)
                let output = try rendered(ctx)
                _ = ph
                let px = Int((ViewerGeometry.alignedOrigin(origin.x, scale: scale) * scale).rounded())
                let py = Int((ViewerGeometry.alignedOrigin(origin.y, scale: scale) * scale).rounded())
                try assertIdentical(output, to: source, atPixelX: px, y: py, "b = \(scale), retournée = \(flipped)")
            }
        }
    }

    func testTheOriginIsAlignedOnThePhysicalPixelGridSoNoHalfPixelBlursTheImage() throws {
        let source = try gridSource(width: 30, height: 20)
        let scale = 2.0
        // 5,3 point = 10,6 pixels : doit être arrondi à 10,5 point (21 pixels... ici 10,6 → 11 pixels) sans flou.
        let (ctx, _, _) = try context(zoneWidth: 50, zoneHeight: 40, scale: scale)
        let size = ViewerGeometry.displaySizeInPoints(imageWidth: 30, imageHeight: 20, zoom: 1, scale: scale)
        ViewerDrawing.draw(source, in: ctx, origin: ViewerPoint(x: 5.3, y: 3.3), size: size, scale: scale, interpolation: .none, flipped: false, canvasHeight: 40)
        let output = try rendered(ctx)
        let aligned = Int((ViewerGeometry.alignedOrigin(5.3, scale: scale) * scale).rounded())
        XCTAssertEqual(aligned, 11)
        // Aucun pixel de la région n'est une couleur intermédiaire absente de la source (un demi-pixel en créerait).
        let allowed = Set(try colors(of: source))
        let out = try ViewerFixtures.pixels(of: output)
        let alignedY = Int((ViewerGeometry.alignedOrigin(3.3, scale: scale) * scale).rounded())
        var foreign = 0
        for y in 0..<20 {
            for x in 0..<30 {
                let o = ((alignedY + y) * output.width + (aligned + x)) * 4
                if !allowed.contains(Color(out[o], out[o + 1], out[o + 2])) { foreign += 1 }
            }
        }
        XCTAssertEqual(foreign, 0, "aucun pixel mélangé")
    }

    func testAZoomOfOneIsNotTheSameAsDrawingTheImageOneToOneInPoints() throws {
        // À b = 2, dessiner l'image « un pixel par point » (taille en points = pixels) l'étalerait sur 2 × 2 pixels
        // physiques : c'est 200 %, pas 100 %. Le dessin à 100 % utilise pixels ÷ b.
        let source = try gridSource(width: 20, height: 20)
        let (ctx, pw, _) = try context(zoneWidth: 60, zoneHeight: 60, scale: 2)
        let size = ViewerGeometry.displaySizeInPoints(imageWidth: 20, imageHeight: 20, zoom: 1, scale: 2)
        XCTAssertEqual(size.width, 10, "20 pixels = 10 points à b = 2")
        ViewerDrawing.draw(source, in: ctx, origin: ViewerPoint(x: 10, y: 10), size: size, scale: 2, interpolation: .none, flipped: false, canvasHeight: 60)
        let out = try ViewerFixtures.pixels(of: try rendered(ctx))
        // L'image occupe les pixels physiques 20…39 ; le pixel (45, 45) est encore le fond gris.
        let background = out[0]
        XCTAssertEqual(out[(45 * pw + 45) * 4], background, "hors de l'image de 20 pixels : fond")
        XCTAssertNotEqual(out[(25 * pw + 25) * 4], background, "dans l'image")
    }

    /// Mutation V02 : le paramètre d'interpolation doit être **respecté**. À 1 : 1 aligné, lisser ou non donne le même
    /// résultat (rien à rééchantillonner) ; la différence ne s'observe qu'avec une image étirée. L'interpolation
    /// `none` ne doit jamais créer de couleur absente de la source, l'interpolation `high` en crée.
    func testNoInterpolationNeverInventsAColourAndSmoothingDoes() throws {
        let checker = try ViewerFixtures.image(
            fromRGBA: [0, 0, 0, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 255], width: 2, height: 2
        )
        let allowed: Set<Color> = [Color(0, 0, 0), Color(255, 255, 255)]
        func foreignColours(_ mode: ViewerDrawing.Interpolation) throws -> Int {
            let (ctx, _, _) = try context(zoneWidth: 16, zoneHeight: 16, scale: 1)
            ViewerDrawing.draw(
                checker, in: ctx, origin: ViewerPoint(x: 0, y: 0), size: ViewerSize(width: 16, height: 16), scale: 1,
                interpolation: mode, flipped: false, canvasHeight: 16
            )
            return try colors(of: try rendered(ctx)).filter { !allowed.contains($0) }.count
        }
        XCTAssertEqual(try foreignColours(.none), 0, "sans interpolation : seulement noir et blanc")
        XCTAssertGreaterThan(try foreignColours(.high), 0, "garde-fou du test : le lissage, lui, mélange")
    }

    func testTheFittedModeDrawsTheImageAtTheRequestedSize() throws {
        let source = try gridSource(width: 60, height: 40)
        let (ctx, pw, _) = try context(zoneWidth: 80, zoneHeight: 60, scale: 2)
        // 20 × 13,5 points = 40 × 27 pixels à partir du pixel (20, 20).
        ViewerDrawing.draw(source, in: ctx, origin: ViewerPoint(x: 10, y: 10), size: ViewerSize(width: 20, height: 13.5), scale: 2, interpolation: .high, flipped: false, canvasHeight: 60)
        let out = try ViewerFixtures.pixels(of: try rendered(ctx))
        let background = out[0]
        XCTAssertNotEqual(out[(30 * pw + 30) * 4], background, "dans l'image")
        XCTAssertEqual(out[(55 * pw + 30) * 4], background, "sous l'image (27 pixels de haut, de 20 à 46)")
        XCTAssertEqual(out[(30 * pw + 65) * 4], background, "à droite de l'image (de 20 à 59)")
    }

    private struct Color: Hashable {
        let r: UInt8, g: UInt8, b: UInt8
        init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { self.r = r; self.g = g; self.b = b }
    }

    private func colors(of image: CGImage) throws -> [Color] {
        let p = try ViewerFixtures.pixels(of: image)
        return stride(from: 0, to: p.count, by: 4).map { Color(p[$0], p[$0 + 1], p[$0 + 2]) }
    }
}
