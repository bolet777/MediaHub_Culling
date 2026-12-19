import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 009 (T018, T026) : disposition et déplacement de la surface de dessin, puis la vraie fenêtre à sa taille
/// minimale avec la vue agrandie ouverte.
///
/// **Ce que ces tests prouvent** : des tailles en points, des bornes de déplacement, des positions conservées, des
/// cadres de vues. **Ce qu'ils ne prouvent pas** : le rendu graphique, les couleurs, la lisibilité réelle à l'œil,
/// VoiceOver, ni un vrai écran Retina ou à échelle non entière (les échelles 1 ; 1,5 ; 2 ; 3 sont **simulées** par
/// `scaleOverride`). L'essai graphique est à faire à la main (`quickstart.md`).
@MainActor
final class ViewerLayoutTests: XCTestCase {
    private var window: NSWindow!
    private var canvas: ViewerCanvasView!

    override func setUp() async throws {
        _ = NSApplication.shared
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        canvas = nil
    }

    private func image(_ width: Int, _ height: Int) -> CGImage {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!.makeImage()!
    }

    /// Une surface de dessin de `width × height` points, à l'échelle simulée `scale`, qui montre `content`.
    private func mount(
        _ width: CGFloat, _ height: CGFloat, scale: Double, content: ViewerPlan.Content, token: Int = 1,
        aim: ViewerPoint = ViewerPoint(x: 0.5, y: 0.5)
    ) {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled, .resizable],
            backing: .buffered, defer: false
        )
        canvas = ViewerCanvasView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        canvas.scaleOverride = scale
        canvas.windowIsMainAndActive = { _ in true }
        window.contentView = canvas
        canvas.setFrameSize(NSSize(width: width, height: height))
        let zone = ViewerZone(width: Double(width), height: Double(height), scale: scale)
        var displayZoom = 1.0
        switch content {
        case let .fit(_, originalWidth, originalHeight):
            displayZoom = ViewerGeometry.fitZoom(
                imageWidth: originalWidth, imageHeight: originalHeight, zone: zone
            )
        default:
            break
        }
        canvas.apply(
            plan: ViewerPlan(content: content, recenterToken: token, aim: aim, displayZoom: displayZoom),
            focusToken: 0
        )
        canvas.layoutSubtreeIfNeeded()
    }

    /// `scrollPhase` / `momentumPhase` : indices CG (`scrollWheelEventScrollPhase` / `MomentumPhase`), voir test anti-inertie.
    private func scrollWheelPixels(
        wheel1: Int32, modifiers: NSEvent.ModifierFlags = [], scrollPhase: Int64 = 0, momentumPhase: Int64 = 0
    ) -> NSEvent {
        let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: wheel1, wheel2: 0, wheel3: 0)!
        if scrollPhase != 0 {
            cg.setIntegerValueField(.scrollWheelEventScrollPhase, value: scrollPhase)
        }
        if momentumPhase != 0 {
            cg.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentumPhase)
        }
        cg.flags = CGEventFlags(rawValue: UInt64(modifiers.rawValue))
        return NSEvent(cgEvent: cg)!
    }

    private enum CGScrollPhaseField {
        static let scrollBegan: Int64 = 1
        static let momentumChanged: Int64 = 2
        static let momentumEnded: Int64 = 3
    }

    private func key(_ code: UInt16, modifiers: NSEvent.ModifierFlags = []) {
        canvas.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
        )!)
    }

    // MARK: Taille en points (T018)

    func testActualSizeInPointsIsPixelsDividedByTheScaleFactor() {
        for scale in [1.0, 1.5, 2.0, 3.0] {
            mount(400, 300, scale: scale, content: .actual(image(3000, 2000)))
            let size = canvas.contentSize
            XCTAssertEqual(size?.width ?? 0, 3000 / scale, accuracy: 1e-9, "b = \(scale)")
            XCTAssertEqual(size?.height ?? 0, 2000 / scale, accuracy: 1e-9, "b = \(scale)")
            XCTAssertEqual(canvas.zone.scale, scale)
        }
    }

    func testFittedSizeNeverExceedsTheImageOrTheZone() {
        // 3 000 × 2 000 dans une zone de 400 × 300 points à b = 2 : 800 × 600 pixels, zoom 0,3.
        mount(400, 300, scale: 2, content: .fit(image(1000, 700), originalWidth: 3000, originalHeight: 2000))
        let size = canvas.contentSize
        XCTAssertEqual(size?.width ?? 0, 400, accuracy: 1e-9)
        XCTAssertEqual(size?.height ?? 0, 800.0 * 2000 / 3000 / 2, accuracy: 1e-9)
        // Petite image : jamais agrandie.
        mount(400, 300, scale: 2, content: .fit(image(100, 80), originalWidth: 100, originalHeight: 80))
        XCTAssertEqual(canvas.contentSize?.width ?? 0, 50, accuracy: 1e-9, "100 px à b = 2 : 50 points, non agrandie")
        XCTAssertFalse(canvas.canPan)
    }

    func testProvisionalThumbnailIsFittedToTheZoneAndIsNeverDrawnAsActual() {
        mount(400, 300, scale: 2, content: .thumbnail(image(512, 384), dimmed: false))
        XCTAssertFalse(canvas.isDrawingActual)
        XCTAssertEqual(canvas.contentSize?.width ?? 0, 400, accuracy: 1e-9)
        XCTAssertFalse(canvas.canPan)
    }

    // MARK: Déplacement borné (T018)

    func testPanIsBoundedOnEveryEdgeAndLeavesNoGap() {
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000))) // 1 500 × 1 000 points dans 400 × 300
        XCTAssertTrue(canvas.canPan)
        // Centrée à l'arrivée.
        XCTAssertEqual(canvas.origin.x, (400 - 1500) / 2, accuracy: 0.5)
        XCTAssertEqual(canvas.origin.y, (300 - 1000) / 2, accuracy: 0.5)
        canvas.pan(by: 99_999, 99_999)
        XCTAssertEqual(canvas.origin.x, 0, accuracy: 1e-9, "bord gauche et haut atteints, jamais de vide")
        XCTAssertEqual(canvas.origin.y, 0, accuracy: 1e-9)
        canvas.pan(by: -99_999, -99_999)
        XCTAssertEqual(canvas.origin.x, 400 - 1500, accuracy: 0.5)
        XCTAssertEqual(canvas.origin.y, 300 - 1000, accuracy: 0.5)
    }

    func testShiftArrowsMoveTheImageBySixtyFourPointsAndStopAtTheEdges() {
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000)))
        let start = canvas.origin
        key(123, modifiers: .shift) // Maj + ← : on voit plus à gauche
        XCTAssertEqual(canvas.origin.x, start.x + ViewerGeometry.keyboardStep, accuracy: 0.5)
        XCTAssertEqual(canvas.origin.y, start.y, accuracy: 1e-9)
        key(125, modifiers: .shift) // Maj + ↓ : on voit plus bas
        XCTAssertEqual(canvas.origin.y, start.y - ViewerGeometry.keyboardStep, accuracy: 0.5)
        for _ in 0..<40 { key(124, modifiers: .shift) }
        XCTAssertEqual(canvas.origin.x, 400 - 1500, accuracy: 0.5, "borné à droite")
        XCTAssertEqual(ViewerGeometry.keyboardStep, 64)
    }

    func testMomentumAfterCommandScrollDoesNotPanOrZoomUntilANewGesture() {
        var committed: [Double] = []
        mount(400, 300, scale: 2, content: .fit(image(1000, 700), originalWidth: 4001, originalHeight: 3000))
        canvas.onCommitDisplayZoom = { committed.append($0) }
        let zoom0 = canvas.plan.displayZoom
        canvas.scrollWheel(with: scrollWheelPixels(wheel1: -30, modifiers: .command))
        XCTAssertGreaterThan(committed.last ?? zoom0, zoom0, "⌘ + défilement zoome")
        if !canvas.canPan {
            let mid = (canvas.plan.displayZoom + 1) / 2
            canvas.apply(
                plan: ViewerPlan(
                    content: .fit(image(1000, 700), originalWidth: 4001, originalHeight: 3000), recenterToken: 1,
                    aim: ViewerPoint(x: 0.5, y: 0.5), displayZoom: mid
                ),
                focusToken: 0
            )
        }
        XCTAssertTrue(canvas.canPan, "le pan volontaire doit être testable après zoom")
        let afterZoomOrigin = canvas.origin
        let commitsAfterZoom = committed.count
        canvas.scrollWheel(with: scrollWheelPixels(
            wheel1: -40, momentumPhase: CGScrollPhaseField.momentumChanged
        ))
        XCTAssertEqual(committed.count, commitsAfterZoom, "inertie : pas de zoom supplémentaire")
        XCTAssertEqual(canvas.origin.x, afterZoomOrigin.x, accuracy: 1e-9, "inertie : pas de pan horizontal")
        XCTAssertEqual(canvas.origin.y, afterZoomOrigin.y, accuracy: 1e-9, "inertie : pas de pan vertical")
        canvas.scrollWheel(with: scrollWheelPixels(
            wheel1: -10, momentumPhase: CGScrollPhaseField.momentumEnded
        ))
        XCTAssertEqual(committed.count, commitsAfterZoom)
        XCTAssertEqual(canvas.origin, afterZoomOrigin)
        let beforeVoluntaryPan = canvas.origin
        canvas.scrollWheel(with: scrollWheelPixels(
            wheel1: -18, scrollPhase: CGScrollPhaseField.scrollBegan
        ))
        XCTAssertEqual(committed.count, commitsAfterZoom, "nouveau geste sans ⌘ : toujours pas de zoom")
        XCTAssertNotEqual(canvas.origin, beforeVoluntaryPan, "nouveau défilement volontaire : le pan reprend")
    }

    func testCommandScrollZoomsAndPlainScrollPansAtActual() {
        var committed: [Double] = []
        mount(400, 300, scale: 2, content: .fit(image(1000, 700), originalWidth: 4001, originalHeight: 3000))
        canvas.onCommitDisplayZoom = { committed.append($0) }
        let startZoom = canvas.plan.displayZoom
        canvas.scrollWheel(with: scrollWheelPixels(wheel1: -30, modifiers: .command))
        XCTAssertFalse(committed.isEmpty)
        XCTAssertGreaterThan(committed.last ?? 0, startZoom)
        committed.removeAll()
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000)))
        canvas.onCommitDisplayZoom = { committed.append($0) }
        let beforePan = canvas.origin
        canvas.scrollWheel(with: scrollWheelPixels(wheel1: -20, modifiers: []))
        XCTAssertTrue(committed.isEmpty, "sans ⌘ : pas de zoom")
        XCTAssertNotEqual(canvas.origin, beforePan, "sans ⌘ : déplacement")
    }

    func testFittedIntermediateZoomCanPanWhenLargerThanTheZone() {
        mount(400, 300, scale: 2, content: .fit(image(1000, 700), originalWidth: 4001, originalHeight: 3000))
        var zoom = canvas.plan.displayZoom
        canvas.apply(
            plan: ViewerPlan(
                content: .fit(image(1000, 700), originalWidth: 4001, originalHeight: 3000), recenterToken: 1,
                aim: ViewerPoint(x: 0.5, y: 0.5), displayZoom: zoom * 1.5
            ),
            focusToken: 0
        )
        XCTAssertTrue(canvas.canPan)
        XCTAssertGreaterThan(canvas.contentSize?.width ?? 0, 400)
    }

    func testShiftArrowsDoNothingWhenTheImageIsFitted() {
        mount(400, 300, scale: 2, content: .fit(image(800, 600), originalWidth: 3000, originalHeight: 2000))
        let before = canvas.origin
        key(123, modifiers: .shift)
        XCTAssertEqual(canvas.origin, before)
        XCTAssertFalse(canvas.canPan)
    }

    func testDragAndWheelMoveTheImageAndStayBounded() throws {
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000)))
        let start = canvas.origin
        /// Point de la vue (origine en haut à gauche) converti en point de fenêtre (origine en bas à gauche).
        func mouse(_ type: NSEvent.EventType, viewX: CGFloat, viewY: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: NSPoint(x: viewX, y: canvas.bounds.height - viewY), modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )!
        }
        canvas.mouseDown(with: mouse(.leftMouseDown, viewX: 200, viewY: 150))
        canvas.mouseDragged(with: mouse(.leftMouseDragged, viewX: 230, viewY: 120))
        XCTAssertEqual(canvas.origin.x, start.x + 30, accuracy: 0.5, "l'image suit la main")
        XCTAssertEqual(canvas.origin.y, start.y - 30, accuracy: 0.5)
        canvas.mouseDragged(with: mouse(.leftMouseDragged, viewX: 20_000, viewY: 20_000))
        XCTAssertEqual(canvas.origin.x, 0, accuracy: 1e-9, "glisser reste borné")
        XCTAssertEqual(canvas.origin.y, 0, accuracy: 1e-9)
        canvas.mouseUp(with: mouse(.leftMouseUp, viewX: 20_000, viewY: 20_000))

        // Molette : un évènement local, jamais posté au système.
        let cg = try XCTUnwrap(CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -40, wheel2: -25, wheel3: 0
        ))
        let wheel = try XCTUnwrap(NSEvent(cgEvent: cg))
        let before = canvas.origin
        canvas.scrollWheel(with: wheel)
        XCTAssertNotEqual(canvas.origin, before, "la molette déplace l'image")
        for _ in 0..<400 { canvas.scrollWheel(with: wheel) }
        XCTAssertGreaterThanOrEqual(canvas.origin.x, 400 - 1500 - 0.5, "borné par la molette aussi")
        XCTAssertGreaterThanOrEqual(canvas.origin.y, 300 - 1000 - 0.5)
        XCTAssertLessThanOrEqual(canvas.origin.x, 0)
        XCTAssertLessThanOrEqual(canvas.origin.y, 0)
    }

    func testPanoramaAndPortraitMoveOnASingleAxis() {
        // Panorama : 9 000 × 1 200 px à b = 2 → 4 500 × 600 points dans 800 × 700 : horizontal seulement.
        mount(800, 700, scale: 2, content: .actual(image(9000, 1200)))
        XCTAssertTrue(canvas.canPan)
        let panoramaY = canvas.origin.y
        XCTAssertEqual(panoramaY, (700 - 600) / 2, accuracy: 0.5, "centré verticalement")
        canvas.pan(by: 0, 500)
        XCTAssertEqual(canvas.origin.y, panoramaY, accuracy: 1e-9, "aucun déplacement vertical")
        canvas.pan(by: -300, 0)
        XCTAssertNotEqual(canvas.origin.x, (800 - 4500) / 2, "déplacement horizontal possible")

        // Portrait : 1 200 × 9 000 px.
        mount(800, 700, scale: 2, content: .actual(image(1200, 9000)))
        let portraitX = canvas.origin.x
        XCTAssertEqual(portraitX, (800 - 600) / 2, accuracy: 0.5, "centré horizontalement")
        canvas.pan(by: 400, 0)
        XCTAssertEqual(canvas.origin.x, portraitX, accuracy: 1e-9)
        canvas.pan(by: 0, -200)
        XCTAssertNotEqual(canvas.origin.y, (700 - 4500) / 2)
    }

    func testRecenterOnTheAimedPointAtEntryAndWhenTheTokenChanges() {
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000)), token: 1, aim: ViewerPoint(x: 0.6, y: 0.3))
        XCTAssertEqual((400.0 / 2 - canvas.origin.x) / 1500, 0.6, accuracy: 0.01, "le point visé est au centre")
        XCTAssertEqual((300.0 / 2 - canvas.origin.y) / 1000, 0.3, accuracy: 0.01)
        // Un point près du bord ne peut pas être centré : on ne laisse jamais de vide.
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000)), token: 1, aim: ViewerPoint(x: 0.99, y: 0.01))
        XCTAssertEqual(canvas.origin.x, 400 - 1500, accuracy: 0.5)
        XCTAssertEqual(canvas.origin.y, 0, accuracy: 0.5)
        // Même jeton : la position déplacée est conservée.
        canvas.pan(by: 10, 0)
        let moved = canvas.origin
        canvas.apply(plan: ViewerPlan(content: .actual(image(3000, 2000)), recenterToken: 1, aim: ViewerPoint(x: 0.1, y: 0.9)), focusToken: 0)
        XCTAssertEqual(canvas.origin, moved)
        // Nouveau jeton : on recentre.
        canvas.apply(plan: ViewerPlan(content: .actual(image(3000, 2000)), recenterToken: 2, aim: ViewerPoint(x: 0.5, y: 0.5)), focusToken: 0)
        XCTAssertEqual(canvas.origin.x, (400 - 1500) / 2, accuracy: 0.5)
    }

    func testResizingTheWindowKeepsTheVisiblePointAtTheCenterAtOneHundredPercent() {
        mount(400, 300, scale: 2, content: .actual(image(3000, 2000)), aim: ViewerPoint(x: 0.3, y: 0.6))
        func aim() -> ViewerPoint {
            ViewerGeometry.aimAtCenter(
                origin: canvas.origin, imageSize: canvas.contentSize!, zoneWidth: Double(canvas.bounds.width),
                zoneHeight: Double(canvas.bounds.height)
            )
        }
        let before = aim()
        canvas.setFrameSize(NSSize(width: 700, height: 500))
        canvas.layoutSubtreeIfNeeded()
        let after = aim()
        XCTAssertEqual(after.x, before.x, accuracy: 0.01)
        XCTAssertEqual(after.y, before.y, accuracy: 0.01)
        canvas.setFrameSize(NSSize(width: 5000, height: 4000))
        canvas.layoutSubtreeIfNeeded()
        XCTAssertFalse(canvas.canPan, "image entière dans la zone : plus de déplacement, centrée")
        XCTAssertEqual(canvas.effectiveOrigin.x, ViewerGeometry.alignedOrigin((5000 - 1500) / 2, scale: 2), accuracy: 1e-9)
    }

    func testZoneChangesAreReportedWithTheScreenScale() {
        mount(400, 300, scale: 2, content: .none)
        var zones: [ViewerZone] = []
        canvas.onZoneChange = { zones.append($0) }
        canvas.scaleOverride = 1
        canvas.viewDidChangeBackingProperties()
        canvas.setFrameSize(NSSize(width: 500, height: 320))
        canvas.layoutSubtreeIfNeeded()
        XCTAssertEqual(zones.last, ViewerZone(width: 500, height: 320, scale: 1))
        XCTAssertTrue(zones.contains(ViewerZone(width: 400, height: 300, scale: 1)), "un changement d'écran est annoncé")
    }

    func testDoubleClickAimsAtTheClickedPointAndTogglesWithoutAnImage() {
        var aims: [ViewerPoint?] = []
        mount(400, 300, scale: 2, content: .fit(image(800, 600), originalWidth: 3000, originalHeight: 2000))
        canvas.onToggleActual = { aims.append($0) }
        // Image ajustée : 400 × 266,7 points, centrée ; coin haut gauche à (0, 16,67).
        canvas.doubleClick(at: NSPoint(x: 100, y: 16.666 + 66.6675))
        let aim = aims.last ?? nil
        XCTAssertEqual(aim?.x ?? -1, 0.25, accuracy: 0.01)
        XCTAssertEqual(aim?.y ?? -1, 0.25, accuracy: 0.01)
        mount(400, 300, scale: 2, content: .none)
        canvas.onToggleActual = { aims.append($0) }
        canvas.doubleClick(at: NSPoint(x: 10, y: 10))
        XCTAssertEqual(aims.count, 2)
        XCTAssertNil(aims.last ?? nil, "sans image, le contrôleur dit pourquoi Z n'a pas d'effet")
    }

    // MARK: Rendu de la vraie vue (pixels lus dans la vue dessinée)

    /// Couleur de la vue dessinée au point `(x, y)` (en points, origine en haut à gauche), lue dans un bitmap de la vue.
    private func color(in rep: NSBitmapImageRep, atViewPoint x: Double, _ y: Double) throws -> (r: Int, g: Int, b: Int) {
        let factor = Double(rep.pixelsWide) / Double(canvas.bounds.width)
        let px = min(rep.pixelsWide - 1, max(0, Int(x * factor))), py = min(rep.pixelsHigh - 1, max(0, Int(y * factor)))
        let color = try XCTUnwrap(rep.colorAt(x: px, y: py)?.usingColorSpace(.sRGB))
        return (Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
    }

    private func assertCorners(_ rep: NSBitmapImageRep, left: Double, top: Double, width: Double, height: Double, _ label: String) throws {
        let inset = 4.0
        let spots = [
            (left + inset, top + inset), (left + width - inset, top + inset),
            (left + inset, top + height - inset), (left + width - inset, top + height - inset),
        ]
        for (index, spot) in spots.enumerated() {
            let got = try color(in: rep, atViewPoint: spot.0, spot.1)
            // La gestion des couleurs décale un peu les valeurs : on cherche le coin de référence le plus proche.
            func distance(_ c: (r: UInt8, g: UInt8, b: UInt8)) -> Int {
                abs(got.r - Int(c.r)) + abs(got.g - Int(c.g)) + abs(got.b - Int(c.b))
            }
            let nearest = ViewerFixtures.cornerColors.indices.min { distance(ViewerFixtures.cornerColors[$0]) < distance(ViewerFixtures.cornerColors[$1]) }
            XCTAssertEqual(nearest, index, "\(label) : le coin \(index) montre la couleur \(got) : image à l'endroit")
        }
    }

    func testTheRealViewDrawsTheImageUprightAtOneHundredPercentAndFitted() throws {
        let upright = try ViewerFixtures.makeUpright() // 600 × 400, un carré de couleur à chaque coin
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        canvas = ViewerCanvasView(frame: NSRect(x: 0, y: 0, width: 700, height: 500))
        window.contentView = canvas
        canvas.setFrameSize(NSSize(width: 700, height: 500))
        let scale = canvas.scale

        // 100 % : l'image mesure 600 ÷ b par 400 ÷ b points, centrée, sans réduction.
        canvas.apply(plan: ViewerPlan(content: .actual(upright), recenterToken: 1, aim: ViewerPoint(x: 0.5, y: 0.5)), focusToken: 0)
        var rep = try XCTUnwrap(canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds))
        canvas.cacheDisplay(in: canvas.bounds, to: rep)
        var origin = canvas.effectiveOrigin
        try assertCorners(rep, left: origin.x, top: origin.y, width: 600 / scale, height: 400 / scale, "100 % (b = \(scale))")

        // Ajusté : la même image, vue réduite dans une zone plus petite, toujours debout.
        canvas.setFrameSize(NSSize(width: 250, height: 150))
        let fittedZone = ViewerZone(width: 250, height: 150, scale: scale)
        let fittedZoom = ViewerGeometry.fitZoom(imageWidth: 600, imageHeight: 400, zone: fittedZone)
        canvas.apply(
            plan: ViewerPlan(
                content: .fit(upright, originalWidth: 600, originalHeight: 400), recenterToken: 2,
                aim: ViewerPoint(x: 0.5, y: 0.5), displayZoom: fittedZoom
            ),
            focusToken: 0
        )
        rep = try XCTUnwrap(canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds))
        canvas.cacheDisplay(in: canvas.bounds, to: rep)
        origin = canvas.effectiveOrigin
        let size = try XCTUnwrap(canvas.contentSize)
        XCTAssertLessThan(size.width, 600 / scale, "réduite")
        try assertCorners(rep, left: origin.x, top: origin.y, width: size.width, height: size.height, "ajusté")
    }

    // MARK: Fenêtre à sa taille minimale (T026)

    func testWindowAtItsMinimumSizeWithTheViewerOpenAndAVeryLongName() async throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-layout-\(UUID().uuidString)")
        let preferencesName = "culling-test-viewer-layout-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-viewer-layout")
        let longName = String(repeating: "très-long-nom-de-fichier-", count: 8) + "fin.jpg"
        try library.addImage("p/\(longName)", width: 800, height: 600)
        for index in 0..<3 { try library.addImage("p/IMG_\(index).jpg", width: 800, height: 600) }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"), cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 4, Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640), styleMask: [.titled, .resizable, .closable],
            backing: .buffered, defer: false
        )
        let host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(nanoseconds: 300_000_000)

        let named = try XCTUnwrap(model.photos.first { $0.fileName == longName })
        model.selectedPhotoID = named.id
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        func settle() async {
            var last = host.fittingSize
            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 60_000_000)
                host.layoutSubtreeIfNeeded()
                if host.fittingSize == last, find(ViewerCanvasView.self, in: host).first != nil { break }
                last = host.fittingSize
            }
        }
        await settle()

        let fitting = host.fittingSize
        XCTAssertLessThanOrEqual(fitting.width, 1020.5, "la fenêtre garde sa taille minimale (\(fitting))")
        XCTAssertLessThanOrEqual(fitting.height, 640.5, "\(fitting)")
        let canvas = try XCTUnwrap(find(ViewerCanvasView.self, in: host).first)
        let canvasFrame = canvas.convert(canvas.bounds, to: nil)
        XCTAssertGreaterThan(canvasFrame.width, 300)
        XCTAssertGreaterThan(canvasFrame.height, 300)
        // Le panneau de droite (340 points) reste visible, à droite de la vue agrandie.
        XCTAssertLessThanOrEqual(canvasFrame.maxX, host.bounds.width - 340 + 1, "340 points réservés au panneau de droite")
        XCTAssertLessThanOrEqual(canvasFrame.maxY, host.bounds.height + 1)
        XCTAssertGreaterThan(canvasFrame.minX, 150, "la barre latérale reste à gauche")
        XCTAssertEqual(model.selectedPhotoID, named.id)
        model.closeViewer()
    }

    /// L'en-tête (nom de bibliothèque, nombre, « Mots-clés ») disparaît dès l'ouverture, hors plein écran,
    /// et sa place va à l'image. La barre de la photo reste. Le retour à la grille réaffiche l'en-tête.
    /// Slice 096 : le nom et le nombre sont le titre et le sous-titre de la barre d'outils, et les commandes y sont.
    /// Dans la vue agrandie, la barre ne garde que le titre (D2) ; au retour, le sous-titre et les commandes reviennent.
    func testOpeningTheViewerRemovesTheLibraryHeaderAndGivesThatSpaceToTheImage() async throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-header-\(UUID().uuidString)")
        let preferencesName = "culling-test-viewer-header-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-viewer-header")
        try library.addImage("p/wide-a.jpg", width: 2400, height: 1600)
        try library.addImage("p/wide-b.jpg", width: 2400, height: 1600)
        try library.addImage("p/wide-c.jpg", width: 2400, height: 1600)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"), cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        await model.start()?.value
        await model.add(folder: library.root)
        // La ligne d'état (lecture des mots-clés, synchronisation des choix) n'apparaît que pendant l'ouverture :
        // la grille de départ est mesurée après elle, sinon sa hauteur dépend de la vitesse de la lecture.
        try await waitUntil("les trois photos, ouverture finie", timeout: 8) {
            model.photos.count == 3 && model.libraryRun.activeRun == nil && model.decisionState.pickSync == .idle
        }

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        let host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        XCTAssertFalse(window.styleMask.contains(.fullScreen), "la fenêtre de l'essai n'est pas en plein écran")

        let first = try XCTUnwrap(model.displayedPhotos.first)
        model.selectedPhotoID = first.id
        try await waitUntil("grille et en-tête", diagnostic: { self.outline(host) }) {
            self.identified("library-header", in: host) != nil
                && self.identified("keyword-filter-bar", in: host) != nil
                && self.find(PhotoGridView.self, in: host).first != nil
        }
        host.layoutSubtreeIfNeeded()
        let headerFrame = windowFrame(of: try XCTUnwrap(identified("library-header", in: host)))
        let keywordFrame = windowFrame(of: try XCTUnwrap(identified("keyword-filter-bar", in: host)))
        let grid = try XCTUnwrap(find(PhotoGridView.self, in: host).first)
        let gridFrame = windowFrame(of: grid)
        // Slice 096 : ce que la vue agrandie retire va du haut du contenu (sous la barre d'outils) au bas de la
        // barre des mots-clés ; l'en-tête restant y est compris.
        let contentTop = window.contentLayoutRect.maxY
        XCTAssertLessThanOrEqual(headerFrame.maxY, contentTop + 1, "l'en-tête est sous la barre d'outils")
        // Sans pastille ni période, l'en-tête restant et la barre des mots-clés sont vides : la grille commence
        // sous la barre d'outils, et la vue agrandie n'a rien à retirer du contenu.
        let removed = contentTop - keywordFrame.minY
        XCTAssertEqual(removed, 0, accuracy: 1, "rien au-dessus de la grille (\(headerFrame), \(keywordFrame))")
        XCTAssertEqual(gridFrame.maxY, contentTop, accuracy: 2, "la grille commence sous la barre d'outils")
        // Slice 096 : le nom et le nombre sont le titre et le sous-titre de la fenêtre ; Filtres est dans la barre.
        let libraryName = try XCTUnwrap(model.selectedLibrary?.name)
        XCTAssertEqual(window.title, libraryName, "le nom de la bibliothèque est le titre")
        XCTAssertFalse(window.subtitle.isEmpty, "le nombre est le sous-titre")
        let filters = try XCTUnwrap(identified("filters-button", in: host), "le bouton Filtres est dans la barre")
        XCTAssertTrue(WindowChrome.isInToolbar(filters), "le bouton Filtres est dans la barre d'outils")
        XCTAssertNotNil(identified("filter-search-field", in: host), "la recherche est dans la barre")
        XCTAssertLessThanOrEqual(host.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(host.fittingSize.height, 640.5)

        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        XCTAssertEqual(model.selectedPhotoID, first.id)
        XCTAssertFalse(window.styleMask.contains(.fullScreen), "ouvrir une photo ne passe pas en plein écran")
        try await waitUntil("image ajustée dans la zone libérée") {
            host.layoutSubtreeIfNeeded()
            guard self.identified("library-header", in: host) == nil,
                  self.identified("keyword-filter-bar", in: host) == nil,
                  let canvas = self.find(ViewerCanvasView.self, in: host).first,
                  case .fit = canvas.plan.content
            else { return false }
            if case .fitted = model.viewer.level { return true }
            return false
        }

        XCTAssertNil(identified("library-header", in: host), "le nom et le nombre ne gardent pas de vue")
        XCTAssertNil(identified("keyword-filter-bar", in: host), "la barre des mots-clés ne garde pas de vue")
        XCTAssertNil(identified("filters-button", in: host), "le bouton Filtres ne garde pas de vue")
        // D2 : la barre d'outils ne garde que le titre.
        XCTAssertEqual(window.title, libraryName, "la vue agrandie garde le titre")
        XCTAssertEqual(window.subtitle, "", "la vue agrandie retire le sous-titre")
        for name in ["filter-search-field", "search-mode-name", "search-mode-content", "sort-button", "display-button"] {
            XCTAssertNil(identified(name, in: host), "\(name) quitte la barre dans la vue agrandie")
        }
        let bar = try XCTUnwrap(identified("viewer-bar", in: host), "la barre de la photo reste")
        let canvas = try XCTUnwrap(find(ViewerCanvasView.self, in: host).first)
        host.layoutSubtreeIfNeeded()
        let barFrame = windowFrame(of: bar)
        let canvasFrame = windowFrame(of: canvas)
        for name in ["viewer-back", "viewer-title", "viewer-decision", "viewer-zoom"] {
            let piece = try XCTUnwrap(identified(name, in: host), "\(name) manque dans la barre")
            let pieceFrame = windowFrame(of: piece)
            XCTAssertGreaterThan(pieceFrame.width, 8, name)
            XCTAssertGreaterThan(pieceFrame.height, 8, name)
            XCTAssertGreaterThanOrEqual(pieceFrame.minX, barFrame.minX - 1, name)
            XCTAssertLessThanOrEqual(pieceFrame.maxX, barFrame.maxX + 1, name)
            XCTAssertGreaterThanOrEqual(pieceFrame.minY, barFrame.minY - 1, name)
            XCTAssertLessThanOrEqual(pieceFrame.maxY, barFrame.maxY + 1, name)
        }
        if case let .fitted(percent) = model.viewer.level {
            XCTAssertLessThan(percent, 100)
        } else {
            XCTFail("le niveau affiché n'est pas l'ajustement : \(model.viewer.level)")
        }
        XCTAssertEqual(barFrame.maxY, contentTop, accuracy: 2, "la barre de la photo prend la place haute, sous la barre d'outils, sans bande vide")
        XCTAssertEqual(canvasFrame.minX, gridFrame.minX, accuracy: 2)
        XCTAssertEqual(canvasFrame.width, gridFrame.width, accuracy: 2, "la colonne ne change pas de largeur")
        XCTAssertEqual(canvasFrame.minY, gridFrame.minY, accuracy: 2, "le bas de l'image reste celui de la grille")
        let gained = canvasFrame.maxY - gridFrame.maxY
        let spentOnBar = barFrame.maxY - canvasFrame.maxY
        XCTAssertEqual(gained, removed - spentOnBar, accuracy: 3, "l'image gagne exactement la place de l'en-tête moins la barre (retiré \(removed), gagné \(gained), barre \(spentOnBar))")
        // Slice 096 (règle changée) : la grille a repris la place de l'en-tête parti dans la barre d'outils ; la
        // comparer à l'image ne dit plus rien de l'image. L'image a toute la hauteur sous la barre d'outils, moins
        // la barre de la photo, ni plus ni moins (l'égalité ci-dessus le dit aussi, par la grille).
        XCTAssertEqual(
            canvasFrame.height, contentTop - gridFrame.minY - spentOnBar, accuracy: 2,
            "l'image a toute la hauteur sous la barre d'outils, moins la barre de la photo"
        )
        XCTAssertLessThanOrEqual(canvasFrame.maxX, host.bounds.width - 340 + 1, "le panneau de droite reste")
        XCTAssertGreaterThan(canvasFrame.minX, 150, "la barre latérale reste")
        XCTAssertLessThanOrEqual(host.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(host.fittingSize.height, 640.5)

        guard case let .fit(_, width, height) = canvas.plan.content else {
            return XCTFail("l'image ajustée n'est pas dessinée")
        }
        XCTAssertEqual(width, 2400)
        XCTAssertEqual(height, 1600)
        let zoom = ViewerGeometry.fitZoom(imageWidth: width, imageHeight: height, zone: canvas.zone)
        XCTAssertLessThan(zoom, 1, "cette photo dépasse la zone : le 100 % reste un autre mode")
        let fitted = ViewerGeometry.displaySizeInPoints(imageWidth: width, imageHeight: height, zoom: zoom, scale: canvas.zone.scale)
        XCTAssertEqual(canvas.contentSize?.width ?? -1, fitted.width, accuracy: 0.5)
        XCTAssertEqual(canvas.contentSize?.height ?? -1, fitted.height, accuracy: 0.5)
        XCTAssertEqual(canvas.zone.width, Double(canvas.bounds.width), accuracy: 0.5)
        XCTAssertEqual(canvas.zone.height, Double(canvas.bounds.height), accuracy: 0.5)
        XCTAssertEqual(model.viewer.zone.width, canvas.zone.width, accuracy: 0.5)
        XCTAssertEqual(model.viewer.zone.height, canvas.zone.height, accuracy: 0.5)
        let touchesWidth = abs(fitted.width - canvas.bounds.width) < 1
        let touchesHeight = abs(fitted.height - canvas.bounds.height) < 1
        XCTAssertTrue(touchesWidth || touchesHeight, "l'ajustement n'utilise pas toute la zone \(canvas.bounds.size) : \(fitted)")

        model.viewer.toggleActual()
        try await waitUntil("zoom 100 %") {
            host.layoutSubtreeIfNeeded()
            return canvas.isDrawingActual && model.viewer.level == .actual
        }
        XCTAssertTrue(model.viewer.isActualRequested)
        XCTAssertEqual(canvas.contentSize?.width ?? -1, 2400 / canvas.scale, accuracy: 0.5, "100 % : un pixel d'image reste un pixel d'écran")
        XCTAssertEqual(canvas.contentSize?.height ?? -1, 1600 / canvas.scale, accuracy: 0.5)
        let origin = canvas.origin
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(canvas.isDrawingActual)
        XCTAssertTrue(model.viewer.isActualRequested, "un passage de disposition ne quitte pas le 100 %")
        XCTAssertEqual(canvas.origin.x, origin.x, accuracy: 0.5)
        XCTAssertEqual(canvas.origin.y, origin.y, accuracy: 0.5)
        XCTAssertNotNil(identified("viewer-zoom", in: host), "l'indication de zoom reste dans la barre")
        XCTAssertEqual(model.viewer.level, .actual)

        canvas.windowIsMainAndActive = { _ in true }
        canvas.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 124
        )!)
        let next = try XCTUnwrap(model.displayedPhotos.dropFirst().first)
        XCTAssertEqual(model.selectedPhotoID, next.id, "la flèche avance dans la grille affichée")
        XCTAssertEqual(model.viewerPosition?.position, 2)
        XCTAssertEqual(model.viewerPosition?.count, 3)
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        XCTAssertNil(identified("library-header", in: host))
        XCTAssertNil(identified("keyword-filter-bar", in: host))
        XCTAssertEqual(model.viewer.photoID, next.id)
        XCTAssertNotNil(identified("viewer-title", in: host))
        XCTAssertNotNil(identified("viewer-back", in: host))

        model.closeViewer()
        try await waitUntil("retour à la grille") {
            host.layoutSubtreeIfNeeded()
            return !model.viewerSession.isViewerOpen
                && self.identified("filters-button", in: host) != nil
                && self.identified("library-header", in: host) != nil
                && self.identified("keyword-filter-bar", in: host) != nil
                && self.find(PhotoGridView.self, in: host).first != nil
                && self.find(ViewerCanvasView.self, in: host).isEmpty
        }
        XCTAssertEqual(model.selectedPhotoID, next.id, "la sélection suivie dans la vue est celle de la grille")
        XCTAssertNotNil(identified("filters-button", in: host), "le bouton Filtres revient")
        XCTAssertNotNil(identified("filter-search-field", in: host), "la recherche revient")
        XCTAssertFalse(window.subtitle.isEmpty, "le sous-titre revient")
        XCTAssertNil(identified("viewer-bar", in: host))
        let restoredGrid = windowFrame(of: try XCTUnwrap(find(PhotoGridView.self, in: host).first))
        XCTAssertEqual(restoredGrid.minY, gridFrame.minY, accuracy: 2)
        XCTAssertEqual(restoredGrid.maxY, gridFrame.maxY, accuracy: 2, "la grille reprend sa hauteur")

        // Slice 026 : la liste des mots-clés est la section du panneau « Filtrer les photos ». Elle suit la session :
        // la vue agrandie masque l'en-tête et le panneau sans vider le brouillon ; le retour les ramène.
        model.openFilterPanel()
        model.loadKeywordList()
        model.toggleDraftDecision(.keep)
        XCTAssertTrue(model.isFilterPanelOpen)
        XCTAssertTrue(model.keywordList.isOpen)
        try await waitUntil("panneau et liste des mots-clés") {
            host.layoutSubtreeIfNeeded()
            return self.identified("filter-panel", in: host) != nil
                && self.identified("filter-section-keywords", in: host) != nil
        }
        let draftBefore = model.filterPanel.draft
        model.openViewer()
        try await waitUntil("panneau masqué avec l'en-tête") {
            host.layoutSubtreeIfNeeded()
            return model.viewerSession.isViewerOpen && self.identified("filter-panel", in: host) == nil
                && self.identified("filters-button", in: host) == nil
                && self.identified("filter-panel-veil", in: host) == nil
                && self.find(ViewerCanvasView.self, in: host).first != nil
        }
        XCTAssertTrue(model.filterPanel.isPresent, "la session est tenue, pas vidée")
        XCTAssertFalse(model.isFilterPanelOpen)
        XCTAssertTrue(model.keywordList.isOpen, "la liste reste ouverte dans le modèle")
        XCTAssertEqual(model.filterPanel.draft, draftBefore)
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty, "rien n'est appliqué par la vue agrandie")
        XCTAssertNil(identified("library-header", in: host))
        XCTAssertLessThanOrEqual(host.fittingSize.height, 640.5, "le panneau masqué n'exige pas une fenêtre plus haute")
        model.closeViewer()
        try await waitUntil("panneau revenu avec l'en-tête") {
            host.layoutSubtreeIfNeeded()
            return !model.viewerSession.isViewerOpen && self.identified("library-header", in: host) != nil
                && self.identified("filter-panel", in: host) != nil
        }
        XCTAssertTrue(model.isFilterPanelOpen)
        XCTAssertEqual(model.filterPanel.draft, draftBefore)
        XCTAssertTrue(model.keywordList.isOpen)
        XCTAssertEqual(model.selectedPhotoID, next.id)
        model.abandonFilterDraft()
    }

    private struct WaitError: Error, CustomStringConvertible {
        let label: String
        var description: String { "délai dépassé : \(label)" }
    }

    private func waitUntil(
        _ label: String, timeout: TimeInterval = 8,
        diagnostic: (@MainActor () -> String)? = nil,
        _ condition: @MainActor () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 20_000_000) }
        if !condition() {
            let extra = diagnostic?() ?? ""
            throw WaitError(label: extra.isEmpty ? label : "\(label)\n\(extra)")
        }
    }

    /// Repères utiles quand une attente échoue.
    private func outline(_ view: NSView) -> String {
        var identifiers: [String] = []
        var texts: [String] = []
        func walk(_ view: NSView) {
            let id = view.accessibilityIdentifier()
            if !id.isEmpty { identifiers.append(id) }
            if let field = view as? NSTextField, !field.stringValue.isEmpty { texts.append(field.stringValue) }
            view.subviews.forEach(walk)
        }
        walk(view)
        return "marqueurs \(identifiers) textes \(texts) grille \(find(PhotoGridView.self, in: view).count)"
    }

    private func windowFrame(of view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func identified(_ identifier: String, in root: NSView) -> NSView? {
        var matches: [NSView] = []
        func walk(_ view: NSView) {
            if view.accessibilityIdentifier() == identifier { matches.append(view) }
            view.subviews.forEach(walk)
        }
        // Slice 096 : les commandes sont dans la barre d'outils, hors de `contentView` : la recherche part du cadre.
        walk(WindowChrome.root(of: root))
        return matches.max {
            windowFrame(of: $0).width * windowFrame(of: $0).height < windowFrame(of: $1).width * windowFrame(of: $1).height
        }
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
