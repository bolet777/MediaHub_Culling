import AppKit
import CullingCore
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 010 (T018) : la disposition de la comparaison dans la **vraie fenêtre** à sa taille minimale (1020 × 640) et à
/// une taille large : deux volets côte à côte, de largeur voisine, aucune zone de dessin écrasée, panneau de droite et
/// barre latérale conservés.
@MainActor
final class CompareLayoutTests: XCTestCase {
    private var support: URL!
    private var preferencesName = ""
    private var library: TemporaryLibrary!
    private var model: AppModel!
    private var window: NSWindow!
    private var hosting: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-compare-layout-\(UUID().uuidString)")
        preferencesName = "culling-test-compare-layout-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-compare-layout")
        for index in 0..<6 {
            try library.addImage("p/IMG_\(index).jpg", width: 800, height: 600, shade: Double(index) / 10)
        }
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        await model.start()?.value
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640), styleMask: [.titled, .resizable, .closable],
            backing: .buffered, defer: false
        )
        hosting = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == 6 }
    }

    override func tearDown() async throws {
        model?.shutDown()
        window?.orderOut(nil)
        window = nil
        hosting = nil
        model = nil
        library?.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func canvases(in view: NSView? = nil) -> [ViewerCanvasView] {
        let view = view ?? window.contentView
        var found: [ViewerCanvasView] = []
        if let match = view as? ViewerCanvasView { found.append(match) }
        for sub in view?.subviews ?? [] { found += canvases(in: sub) }
        return found
    }

    private func openComparison() async {
        model.selectedPhotoID = model.displayedPhotos[1].id
        model.markOrCompare()
        model.selectedPhotoID = model.displayedPhotos[4].id
        model.markOrCompare()
        await waitUntil { self.model.viewerSession.isComparing && self.canvases().count == 2 }
        hosting.layoutSubtreeIfNeeded()
    }

    /// `minimumPane` : largeur attendue au moins pour un volet (≈ 215 points au minimum de la fenêtre : déclaré, `spec.md`).
    private func check(width: CGFloat, height: CGFloat, minimumPane: CGFloat) async {
        window.setContentSize(NSSize(width: width, height: height))
        hosting.layoutSubtreeIfNeeded()
        await openComparison()
        let panes = canvases().sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        XCTAssertEqual(panes.count, 2, "deux volets")
        guard panes.count == 2 else { return }
        let a = panes[0].convert(panes[0].bounds, to: nil), b = panes[1].convert(panes[1].bounds, to: nil)
        XCTAssertLessThanOrEqual(a.maxX, b.minX + 1, "côte à côte, sans recouvrement")
        XCTAssertEqual(a.width, b.width, accuracy: 2, "deux volets de largeur égale")
        XCTAssertEqual(a.minY, b.minY, accuracy: 1, "alignés")
        XCTAssertGreaterThan(a.width, minimumPane, "zone de dessin non écrasée à \(Int(width)) × \(Int(height))")
        XCTAssertGreaterThan(a.height, 250)
        XCTAssertGreaterThan(a.minX, 150, "la barre latérale est conservée")
        XCTAssertLessThan(b.maxX, hosting.bounds.maxX - 150, "le panneau de droite est conservé")
        XCTAssertEqual(panes.filter { $0.isActivePane }.count, 1)
        XCTAssertTrue(panes[1].isActivePane, "la seconde photo, à droite, est active")
        model.closeComparison()
        await waitUntil { self.canvases().isEmpty }
    }

    func testTwoPanesFitSideBySideAtTheMinimumWindowSize() async {
        await check(width: 1020, height: 640, minimumPane: 200)
    }

    func testTwoPanesFitSideBySideInALargeWindow() async {
        await check(width: 1680, height: 1000, minimumPane: 400)
    }
}
