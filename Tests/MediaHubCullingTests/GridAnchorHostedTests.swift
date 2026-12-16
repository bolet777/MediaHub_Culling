import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 055 — la chaîne réelle : `PhotoGrid` (NSViewRepresentable) dans un `HStack` SwiftUI dont
/// l'inspecteur n'existe que lorsqu'une photo est sélectionnée. Pas de `PhotoGridView` seule.
@MainActor
private final class HostedGridState: ObservableObject {
    @Published var selected: Int64?
    @Published var selection: SelectionState = .empty
    @Published var displayMode: LibraryDisplayMode = .thumbnails
    @Published var keepInspectorVisible = true

    func select(_ id: Int64?) {
        selected = id
        selection = .single(id)
    }
}

private struct HostedGridRoot: View {
    @ObservedObject var state: HostedGridState
    let photos: [Photo]
    let thumbnails: ThumbnailLoader

    var body: some View {
        HStack(spacing: 0) {
            PhotoGrid(
                photos: photos, libraryID: 1, rootURL: nil, thumbnails: thumbnails, focusToken: 0,
                decisions: [:], selection: state.selection, displayMode: state.displayMode,
                selectedID: Binding(get: { state.selected }, set: { state.selected = $0 }),
                onDecision: { _ in },
                onSelectionGesture: { gesture in
                    if case let .click(id) = gesture { state.select(id) }
                    return state.selection
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            if state.keepInspectorVisible {
                Rectangle().fill(Color.gray).frame(width: 1)
                Color.clear.frame(width: 340)
            }
        }
    }
}

@MainActor
final class GridAnchorHostedTests: XCTestCase {
    private var window: NSWindow!
    private var hosting: NSHostingView<HostedGridRoot>!
    private var state: HostedGridState!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!

    private let count = 800

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-hosted-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        state = HostedGridState()
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        hosting = nil
        state = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos() -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func mount(width: CGFloat, mode: LibraryDisplayMode = .thumbnails) {
        state.displayMode = mode
        let root = HostedGridRoot(state: state, photos: photos(), thumbnails: thumbnails)
        hosting = NSHostingView(rootView: root)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 720),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        pump()
    }

    private func pump(_ seconds: TimeInterval = 0.15) {
        for _ in 0..<3 {
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        }
    }

    private func findGrid(in view: NSView) -> PhotoGridView? {
        if let grid = view as? PhotoGridView { return grid }
        for sub in view.subviews { if let found = findGrid(in: sub) { return found } }
        return nil
    }

    private func itemFrame(_ grid: PhotoGridView, _ index: Int) -> NSRect? {
        grid.collectionView.collectionViewLayout?
            .layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
    }

    private func scroll(_ grid: PhotoGridView, toY y: CGFloat) {
        var origin = grid.contentView.bounds.origin
        origin.y = y
        grid.contentView.bounds.origin = origin
        grid.reflectScrolledClipView(grid.contentView)
    }

    /// Premier clic : aucune sélection, grille défilée, la sélection fait apparaître l'inspecteur.
    private func runFirstClickScenario(width: CGFloat, mode: LibraryDisplayMode, index: Int = 300) {
        mount(width: width, mode: mode)
        guard let grid = findGrid(in: hosting) else { return XCTFail("PhotoGridView introuvable") }
        let columnsBefore = grid.collectionView.bounds.width
        // Défiler pour que la photo cible soit au milieu de la zone visible.
        guard let target = itemFrame(grid, index) else { return XCTFail("pas de frame") }
        let visibleHeight = grid.collectionView.visibleRect.height
        scroll(grid, toY: max(0, target.midY - visibleHeight / 2 - 120))
        pump()
        let visibleBefore = grid.collectionView.visibleRect
        guard let frameBefore = itemFrame(grid, index), visibleBefore.contains(frameBefore) else {
            return XCTFail("la photo \(index) doit être entièrement visible avant le clic")
        }

        // Le vrai clic : `GridCollectionView.mouseDown` adresse `.selectionGesture` à la grille (le modèle change,
        // puis `reflect(reveal: false)` s'exécute tout de suite) avant que SwiftUI ne mette la vue à jour.
        grid.perform(.selectionGesture(.click(1000 + Int64(index))))
        pump()

        guard let frameAfter = itemFrame(grid, index) else { return XCTFail("pas de frame après") }
        let visibleAfter = grid.collectionView.visibleRect
        XCTAssertEqual(
            grid.collectionView.bounds.width, columnsBefore, accuracy: 1,
            "avec « Cacher l'inspecteur sans sélection » décoché, la largeur de la grille ne change pas au clic"
        )
        XCTAssertTrue(
            visibleAfter.intersects(frameAfter),
            "photo \(index) \(frameAfter) hors zone \(visibleAfter) (largeur \(grid.collectionView.bounds.width))"
        )
        if mode == .thumbnails {
            let rowStride = GridMetrics.rowStride(forWidth: grid.bounds.width, displayMode: mode)
            XCTAssertLessThanOrEqual(
                abs(frameAfter.midY - visibleAfter.midY), rowStride,
                "photo \(index) non centrée : écart \(abs(frameAfter.midY - visibleAfter.midY)) (zone \(visibleAfter))"
            )
        } else {
            XCTAssertTrue(
                visibleAfter.intersects(frameAfter),
                "photo \(index) doit rester visible en liste (zone \(visibleAfter))"
            )
        }
    }

    /// 5 colonnes → 3 colonnes (le cas rapporté par Cyril) : 1 100 pt - 341 pt.
    func testFirstClickFiveToThreeColumns() {
        runFirstClickScenario(width: 1_100, mode: .thumbnails)
    }

    func testFirstClickFourToThreeColumns() {
        runFirstClickScenario(width: 1_000, mode: .thumbnails)
    }

    func testFirstClickListMode() {
        runFirstClickScenario(width: 1_000, mode: .list, index: 300)
    }

    /// Même scénario, photo cliquée plus loin dans la bibliothèque.
    func testFirstClickFarIntoLibrary() {
        runFirstClickScenario(width: 1_100, mode: .thumbnails, index: 640)
    }

    /// Cocher « Cacher l'inspecteur sans sélection » élargit la grille ; la photo visible reste en vue.
    func testInspectorDisappearingKeepsPrimaryVisible() {
        runFirstClickScenario(width: 1_100, mode: .thumbnails)
        guard let grid = findGrid(in: hosting) else { return XCTFail("PhotoGridView introuvable") }
        let index = 300
        let before = grid.collectionView.visibleRect
        guard let frameBefore = itemFrame(grid, index), before.intersects(frameBefore) else {
            return XCTFail("précondition : la photo est visible avec l'inspecteur")
        }
        state.keepInspectorVisible = false
        pump()
        let after = grid.collectionView.visibleRect
        guard let frameAfter = itemFrame(grid, index) else { return XCTFail("pas de frame") }
        XCTAssertGreaterThan(grid.collectionView.bounds.width, 1_000, "la colonne inspecteur doit disparaître")
        XCTAssertTrue(
            after.intersects(frameAfter),
            "photo \(index) \(frameAfter) hors zone \(after) après disparition de l'inspecteur"
        )
    }

    /// Défiler à la main juste après le clic qui ouvre l'inspecteur : rien ne revient en arrière.
    func testManualScrollRightAfterFirstClickIsKept() {
        runFirstClickScenario(width: 1_100, mode: .thumbnails)
        guard let grid = findGrid(in: hosting) else { return XCTFail("PhotoGridView introuvable") }
        let restored = grid.contentView.bounds.origin.y
        scroll(grid, toY: restored + 1_500)
        let scrolled = grid.contentView.bounds.origin.y
        pump()
        grid.needsLayout = true
        pump()
        XCTAssertEqual(
            grid.contentView.bounds.origin.y, scrolled, accuracy: 0.5,
            "le défilement manuel doit rester où l'utilisateur l'a laissé"
        )
    }
}
