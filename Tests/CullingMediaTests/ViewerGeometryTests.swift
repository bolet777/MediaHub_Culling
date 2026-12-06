import CullingMedia
import XCTest

/// Slice 009, T005 : géométrie **pure** de la vue agrandie (`data-model.md`, section 2) : zoom ajusté, taille en points
/// à chaque facteur d'échelle, pourcentage affiché, bornes du déplacement, point visé, invariants I6 et I7. Jeux fixes
/// **et** aléatoires (graine fixe). Aucune fenêtre.
final class ViewerGeometryTests: XCTestCase {
    private let scales: [Double] = [1, 1.5, 2, 3]

    private func zone(_ w: Double, _ h: Double, _ b: Double) -> ViewerZone { ViewerZone(width: w, height: h, scale: b) }

    // MARK: - Zoom ajusté et taille en points

    func testFitZoomNeverExceedsOneAndShrinksALargeImageToTheZoneInPhysicalPixels() {
        // 6 000 × 4 000 dans une zone de 1 000 × 700 points à b = 2 : 2 000 × 1 400 pixels physiques.
        let z = ViewerGeometry.fitZoom(imageWidth: 6000, imageHeight: 4000, zone: zone(1000, 700, 2))
        XCTAssertEqual(z, min(2000.0 / 6000, 1400.0 / 4000), accuracy: 1e-12)
        XCTAssertLessThan(z, 1)
        // Une image plus petite que la zone n'est jamais agrandie.
        XCTAssertEqual(ViewerGeometry.fitZoom(imageWidth: 16, imageHeight: 16, zone: zone(1000, 700, 2)), 1)
        XCTAssertEqual(ViewerGeometry.fitZoom(imageWidth: 100, imageHeight: 100, zone: zone(1000, 700, 1)), 1)
    }

    func testActualSizeInPointsIsPixelsDividedByTheScale() {
        let expected: [Double: (Double, Double)] = [1: (6000, 4000), 1.5: (4000, 2666.6666666666665), 2: (3000, 2000), 3: (2000, 1333.3333333333333)]
        for b in scales {
            let size = ViewerGeometry.displaySizeInPoints(imageWidth: 6000, imageHeight: 4000, zoom: 1, scale: b)
            XCTAssertEqual(size.width, expected[b]!.0, accuracy: 1e-9, "b = \(b)")
            XCTAssertEqual(size.height, expected[b]!.1, accuracy: 1e-9, "b = \(b)")
        }
        // À b = 2, 6 000 px de large mesurent 3 000 points : jamais 6 000 (ce serait 200 %).
        XCTAssertEqual(ViewerGeometry.displaySizeInPoints(imageWidth: 6000, imageHeight: 4000, zoom: 1, scale: 2).width, 3000)
    }

    func testTheFittedImageFitsTheZoneInPhysicalPixelsAtEveryScale() {
        for b in scales {
            let zone = zone(1013.5, 702.25, b)
            let z = ViewerGeometry.fitZoom(imageWidth: 6000, imageHeight: 4000, zone: zone)
            let size = ViewerGeometry.displaySizeInPoints(imageWidth: 6000, imageHeight: 4000, zoom: z, scale: b)
            XCTAssertLessThanOrEqual(size.width, zone.width + 1e-9, "b = \(b)")
            XCTAssertLessThanOrEqual(size.height, zone.height + 1e-9, "b = \(b)")
        }
    }

    // MARK: - Pourcentage affiché

    func testOneHundredPercentOnlyForAZoomOfExactlyOne() {
        XCTAssertEqual(ViewerGeometry.percent(zoom: 1), 100)
        XCTAssertEqual(ViewerGeometry.percent(zoom: 0.9999999999), 99, "jamais arrondi vers le haut jusqu'à 100")
        XCTAssertEqual(ViewerGeometry.percent(zoom: 0.996), 99, "99,6 % s'écrit 99")
        XCTAssertEqual(ViewerGeometry.percent(zoom: 0.38), 38)
        XCTAssertEqual(ViewerGeometry.percent(zoom: 0.3799999), 37)
        XCTAssertEqual(ViewerGeometry.percent(zoom: 0.004), 1, "au moins 1")
        for zoom in stride(from: 0.001, to: 0.9999, by: 0.0173) {
            XCTAssertLessThan(ViewerGeometry.percent(zoom: zoom), 100, "zoom \(zoom)")
        }
    }

    // MARK: - Alignement

    func testAlignedOriginIsAMultipleOfOneOverTheScale() {
        for b in scales {
            for value in [0.0, 0.1, 0.49, 3.3333, -17.77, 123.456, -0.26] {
                let aligned = ViewerGeometry.alignedOrigin(value, scale: b)
                let pixels = aligned * b
                XCTAssertEqual(pixels, pixels.rounded(), accuracy: 1e-9, "b = \(b), valeur \(value)")
                XCTAssertLessThanOrEqual(abs(aligned - value), 0.5 / b + 1e-12)
            }
        }
    }

    // MARK: - Bornes du déplacement

    func testAnImageThatFitsIsCenteredOnThatAxisAndNeverMoves() {
        let size = ViewerSize(width: 300, height: 200)
        let origin = ViewerGeometry.clampedOrigin(ViewerPoint(x: 999, y: -999), imageSize: size, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(origin.x, 350)
        XCTAssertEqual(origin.y, 250)
    }

    func testALargeImageIsBoundedOnEveryEdge() {
        let size = ViewerSize(width: 3000, height: 2000)
        let farRight = ViewerGeometry.clampedOrigin(ViewerPoint(x: 500, y: 500), imageSize: size, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(farRight.x, 0, "le bord gauche de l'image ne passe pas à droite du bord de la zone")
        XCTAssertEqual(farRight.y, 0)
        let farLeft = ViewerGeometry.clampedOrigin(ViewerPoint(x: -9999, y: -9999), imageSize: size, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(farLeft.x, 1000 - 3000)
        XCTAssertEqual(farLeft.y, 700 - 2000)
    }

    func testAPanoramaMovesOnOneAxisOnly() {
        let size = ViewerGeometry.displaySizeInPoints(imageWidth: 9000, imageHeight: 1200, zoom: 1, scale: 2) // 4 500 × 600
        let origin = ViewerGeometry.clampedOrigin(ViewerPoint(x: -300, y: -300), imageSize: size, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(origin.x, -300)
        XCTAssertEqual(origin.y, 50, "centrée verticalement : 600 dans 700")
        let portrait = ViewerGeometry.displaySizeInPoints(imageWidth: 1200, imageHeight: 9000, zoom: 1, scale: 2) // 600 × 4 500
        let o2 = ViewerGeometry.clampedOrigin(ViewerPoint(x: -50, y: -400), imageSize: portrait, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(o2.x, 200, "centré horizontalement")
        XCTAssertEqual(o2.y, -400)
    }

    // MARK: - Point visé

    func testTheAimedPointComesToTheCenterOfTheZoneWhenTheImageAllowsIt() {
        let size = ViewerSize(width: 3000, height: 2000)
        let origin = ViewerGeometry.origin(forAim: ViewerPoint(x: 0.5, y: 0.5), imageSize: size, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(origin.x, -1000)
        XCTAssertEqual(origin.y, -650)
        let aim = ViewerGeometry.aimAtCenter(origin: origin, imageSize: size, zoneWidth: 1000, zoneHeight: 700)
        XCTAssertEqual(aim.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(aim.y, 0.5, accuracy: 1e-9)
        // Un point près du coin : borné (pas de vide), le point visé n'est pas au centre.
        let corner = ViewerGeometry.origin(forAim: ViewerPoint(x: 0.02, y: 0.02), imageSize: size, zoneWidth: 1000, zoneHeight: 700, scale: 2)
        XCTAssertEqual(corner.x, 0)
        XCTAssertEqual(corner.y, 0)
    }

    func testTheAimUnderAZonePointIsTheNormalizedPositionInTheImage() {
        let size = ViewerSize(width: 400, height: 200)
        let aim = ViewerGeometry.aim(atZonePoint: ViewerPoint(x: 300, y: 150), origin: ViewerPoint(x: 100, y: 100), imageSize: size)
        XCTAssertEqual(aim.x, 0.5, accuracy: 1e-12)
        XCTAssertEqual(aim.y, 0.25, accuracy: 1e-12)
        let outside = ViewerGeometry.aim(atZonePoint: ViewerPoint(x: 0, y: 900), origin: ViewerPoint(x: 100, y: 100), imageSize: size)
        XCTAssertEqual(outside.x, 0)
        XCTAssertEqual(outside.y, 1, "borné à l'image")
    }

    // MARK: - Décodage ajusté

    func testTheFittedDecodeAsksForTheImageSizeAtFitZoomNeverMoreThanTheOriginalOrTheCeiling() {
        let z = zone(1000, 700, 2)
        XCTAssertEqual(ViewerGeometry.fitDecodeMaxPixel(imageWidth: 6000, imageHeight: 4000, zone: z), 2000)
        XCTAssertEqual(ViewerGeometry.fitDecodeMaxPixel(imageWidth: 16, imageHeight: 16, zone: z), 16, "l'original entier")
        XCTAssertEqual(ViewerGeometry.fitDecodeMaxPixel(imageWidth: 20000, imageHeight: 10000, zone: zone(3000, 2000, 2)), 4096, "plafond")
        XCTAssertEqual(ViewerGeometry.fitDecodeMaxPixel(imageWidth: 600, imageHeight: 400, zone: z), 600, "image qui tient : sans réduction")
    }

    // MARK: - Invariants I6 et I7 (jeux aléatoires, graine fixe)

    private struct Generator {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
    }

    func testInvariantsI6AndI7HoldOnRandomInputs() {
        var random = Generator(state: 20261202)
        for _ in 0..<2000 {
            let b = scales[Int(random.next() * 4) % 4]
            let w = Int(1 + random.next() * 12000), h = Int(1 + random.next() * 9000)
            let zone = ViewerZone(width: 200 + random.next() * 2200, height: 150 + random.next() * 1400, scale: b)
            // I7
            let z = ViewerGeometry.fitZoom(imageWidth: w, imageHeight: h, zone: zone)
            XCTAssertLessThanOrEqual(z, 1)
            XCTAssertGreaterThan(z, 0)
            let actual = ViewerGeometry.displaySizeInPoints(imageWidth: w, imageHeight: h, zoom: 1, scale: b)
            XCTAssertEqual(actual.width, Double(w) / b, accuracy: 1e-9)
            XCTAssertEqual(actual.height, Double(h) / b, accuracy: 1e-9)
            // I6 à 100 %, pour une origine quelconque, très éloignée ou non.
            let wanted = ViewerPoint(x: (random.next() - 0.5) * 30000, y: (random.next() - 0.5) * 30000)
            let o = ViewerGeometry.clampedOrigin(wanted, imageSize: actual, zoneWidth: zone.width, zoneHeight: zone.height, scale: b)
            assertNoGap(o.x, image: actual.width, zone: zone.width, b: b)
            assertNoGap(o.y, image: actual.height, zone: zone.height, b: b)
            // Idempotence : borner une origine déjà bornée ne la change pas.
            let again = ViewerGeometry.clampedOrigin(o, imageSize: actual, zoneWidth: zone.width, zoneHeight: zone.height, scale: b)
            XCTAssertEqual(again, o)
            // Le point visé donne aussi une origine sans vide.
            let aimed = ViewerGeometry.origin(
                forAim: ViewerPoint(x: random.next(), y: random.next()), imageSize: actual,
                zoneWidth: zone.width, zoneHeight: zone.height, scale: b
            )
            assertNoGap(aimed.x, image: actual.width, zone: zone.width, b: b)
            assertNoGap(aimed.y, image: actual.height, zone: zone.height, b: b)
        }
    }

    // MARK: - Zoom continu (slice 033)

    func testZoomLimitsNeverInvertAndFixSmallImages() {
        let large = ViewerGeometry.zoomLimits(imageWidth: 6000, imageHeight: 4000, zone: zone(1000, 700, 2))
        XCTAssertLessThan(large.min, large.max)
        XCTAssertLessThan(large.min, 1)
        let small = ViewerGeometry.zoomLimits(imageWidth: 100, imageHeight: 80, zone: zone(1000, 700, 2))
        XCTAssertTrue(small.isFixed)
        XCTAssertEqual(small.min, 1)
        XCTAssertEqual(ViewerGeometry.clampedZoom(0.2, limits: small), 1)
        XCTAssertEqual(ViewerGeometry.clampedZoom(2, limits: small), 1)
    }

    func testMagnificationAndScrollStayWithinLimits() {
        let limits = ViewerGeometry.zoomLimits(imageWidth: 4000, imageHeight: 3000, zone: zone(400, 300, 2))
        var z = limits.min
        for _ in 0..<50 {
            z = ViewerGeometry.zoomAfterMagnification(current: z, magnification: 0.05, limits: limits)
        }
        XCTAssertEqual(z, 1, accuracy: 1e-9)
        z = 1
        for _ in 0..<50 {
            z = ViewerGeometry.zoomAfterMagnification(current: z, magnification: -0.05, limits: limits)
        }
        XCTAssertEqual(z, limits.min, accuracy: 1e-9)
        z = limits.min
        z = ViewerGeometry.zoomAfterScrollDelta(current: z, deltaY: -40, limits: limits)
        XCTAssertGreaterThan(z, limits.min)
        z = ViewerGeometry.zoomAfterScrollDelta(current: z, deltaY: 400, limits: limits)
        XCTAssertEqual(z, limits.min, accuracy: 1e-9)
    }

    func testOriginPreservingAnchorKeepsAimUnderTheAnchor() {
        let zone = zone(400, 300, 2)
        let limits = ViewerGeometry.zoomLimits(imageWidth: 3000, imageHeight: 2000, zone: zone)
        let start = limits.min * 1.2
        let oldSize = ViewerGeometry.displaySizeInPoints(imageWidth: 3000, imageHeight: 2000, zoom: start, scale: 2)
        let oldOrigin = ViewerGeometry.origin(
            forAim: ViewerPoint(x: 0.25, y: 0.75), imageSize: oldSize, zoneWidth: 400, zoneHeight: 300, scale: 2
        )
        let anchor = ViewerPoint(x: 200, y: 150)
        let aimBefore = ViewerGeometry.aim(atZonePoint: anchor, origin: oldOrigin, imageSize: oldSize)
        let newZoom = start * 1.1
        let newOrigin = ViewerGeometry.originPreservingAnchor(
            anchorInZone: anchor, previousOrigin: oldOrigin, previousZoom: start, newZoom: newZoom,
            imageWidth: 3000, imageHeight: 2000, zone: zone
        )
        let newSize = ViewerGeometry.displaySizeInPoints(imageWidth: 3000, imageHeight: 2000, zoom: newZoom, scale: 2)
        let aimAfter = ViewerGeometry.aim(atZonePoint: anchor, origin: newOrigin, imageSize: newSize)
        XCTAssertEqual(aimAfter.x, aimBefore.x, accuracy: 1e-9)
        XCTAssertEqual(aimAfter.y, aimBefore.y, accuracy: 1e-9)
    }

    private func assertNoGap(_ origin: Double, image: Double, zone: Double, b: Double, file: StaticString = #filePath, line: UInt = #line) {
        if image <= zone {
            XCTAssertEqual(origin + image / 2, zone / 2, accuracy: 0.5 / b + 1e-9, "centrée", file: file, line: line)
        } else {
            XCTAssertLessThanOrEqual(origin, 1e-12, "le bord proche ne laisse pas de vide", file: file, line: line)
            XCTAssertGreaterThanOrEqual(origin + image, zone - 1e-9, "le bord lointain ne laisse pas de vide", file: file, line: line)
        }
        let pixels = origin * b
        XCTAssertEqual(pixels, pixels.rounded(), accuracy: 1e-6, "alignée sur la grille des pixels physiques", file: file, line: line)
    }
}
