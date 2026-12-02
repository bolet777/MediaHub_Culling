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
        canvas.apply(plan: ViewerPlan(content: content, recenterToken: token, aim: aim), focusToken: 0)
        canvas.layoutSubtreeIfNeeded()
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
        canvas.apply(plan: ViewerPlan(content: .fit(upright, originalWidth: 600, originalHeight: 400), recenterToken: 2, aim: ViewerPoint(x: 0.5, y: 0.5)), focusToken: 0)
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
        XCTAssertTrue(model.isViewerOpen)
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

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
