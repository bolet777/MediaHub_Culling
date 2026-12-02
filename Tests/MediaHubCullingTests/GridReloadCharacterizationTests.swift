import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 012, T001 : **caractérisation** de la grille **avant** toute modification de la production.
///
/// Ces tests décrivent ce que fait `PhotoGridView.apply` aujourd'hui (sélection multiple, photo principale,
/// origine de la zone visible, ordre inversé, état modifié à identifiant constant). Ils sont **verts sur le
/// code inchangé** ; les mêmes assertions doivent rester vertes après la slice, sauf là où `research.md`
/// consigne qu'une règle change. Fenêtre hors écran, aucune touche système : ils prouvent le code de la
/// grille, pas le comportement de la vraie fenêtre.
@MainActor
final class GridReloadCharacterizationTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var published = 0

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-reload-characterization-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.collectionView.windowIsMainAndActive = { _ in true }
        grid.onSelectionChange = { [unowned self] _ in published += 1 }
        // Comme en production : la sélection vient du modèle (`usesModelSelection`), la principale est celle du modèle.
        grid.onSelectionGesture = { _ in .empty }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    // MARK: - Aides

    private func photo(_ id: Int64, state: PhotoState = .unavailable) -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: "p/IMG_\(id).jpg", fileExtension: "jpg",
            byteSize: 10 + id, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: state
        )
    }

    private func photos(_ ids: [Int64]) -> [Photo] { ids.map { photo($0) } }

    private let focusToken = 0

    private func apply(_ list: [Photo], library: Int64 = 1, state: SelectionState) {
        grid.apply(
            photos: list, libraryID: library, rootURL: nil, thumbnails: thumbnails,
            selectedID: state.primary, selection: state, focusToken: focusToken, decisions: [:]
        )
        grid.layoutSubtreeIfNeeded()
    }

    private func settle() {
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func selectedIDs() -> Set<Int64> {
        Set(grid.collectionView.selectionIndexPaths.compactMap { path in
            path.item < grid.photos.count ? grid.photos[path.item].id : nil
        })
    }

    private func originY() -> CGFloat { grid.contentView.bounds.origin.y }

    private func scroll(toY y: CGFloat) {
        grid.contentView.scroll(to: NSPoint(x: 0, y: y))
        grid.reflectScrolledClipView(grid.contentView)
        settle()
    }

    private func item(_ index: Int) -> PhotoItem? {
        grid.collectionView.item(at: IndexPath(item: index, section: 0)) as? PhotoItem
    }

    /// 100 photos choisies parmi 400, dans un ordre qui n'est pas celui de la grille ; la principale est la dernière.
    private func bigSelection(from ids: [Int64]) -> SelectionState {
        let chosen = stride(from: 1, to: ids.count, by: 4).prefix(100).map { ids[$0] }
        let shuffled = chosen.reversed().map { $0 }
        return SelectionState(order: shuffled, anchor: shuffled.first)
    }

    private let baseIDs: [Int64] = (0..<400).map { 1000 + Int64($0) }

    // MARK: - (a) sélection multiple et principale

    func testHundredSelectedPhotosAndThePrimarySurviveInsertionsInTheMiddleThenRemoval() {
        let base = photos(baseIDs)
        let state = bigSelection(from: baseIDs)
        XCTAssertEqual(state.count, 100)
        apply(base, state: state)
        settle()
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(grid.selectedID, state.primary)

        // Ajout de 20 photos au milieu (ce que fait la découverte), même sélection du modèle.
        let added = (0..<20).map { 9000 + Int64($0) }
        var grown = baseIDs
        grown.insert(contentsOf: added, at: 200)
        apply(photos(grown), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), grown)
        XCTAssertEqual(selectedIDs(), state.ids, "la sélection multiple est conservée après l'ajout")
        XCTAssertEqual(grid.selectedID, state.primary, "la principale est conservée après l'ajout")
        XCTAssertEqual(grid.collectionView.selectionIndexPaths.count, 100)

        // Retrait des mêmes photos.
        apply(photos(baseIDs), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), baseIDs)
        XCTAssertEqual(selectedIDs(), state.ids, "la sélection multiple est conservée après le retrait")
        XCTAssertEqual(grid.selectedID, state.primary)
        XCTAssertEqual(published, 0, "(e) apply ne publie jamais de changement de sélection")
    }

    func testTheSelectionKeepsItsPhotosWhenPhotosBeforeThemAreRemoved() {
        let base = photos(baseIDs)
        let state = SelectionState(order: [baseIDs[300], baseIDs[250], baseIDs[10]], anchor: baseIDs[300])
        apply(base, state: state)
        settle()
        let remaining = Array(baseIDs.dropFirst(100))
        apply(photos(remaining), state: state)
        settle()
        // Une photo sortie de la liste n'est plus sélectionnée dans la grille ; le modèle, lui, décide ailleurs.
        XCTAssertEqual(selectedIDs(), [baseIDs[300], baseIDs[250]])
        XCTAssertEqual(grid.selectedID, baseIDs[10], "la principale est celle du modèle, même masquée")
        XCTAssertEqual(published, 0)
    }

    // MARK: - (b) origine de la zone visible

    func testScrollOriginAfterCellUpdatesAndAfterTheLibraryChangedPath() {
        let base = photos(baseIDs)
        let state = SelectionState.single(baseIDs[5])
        apply(base, state: state)
        settle()
        let contentHeight = grid.collectionView.collectionViewLayout?.collectionViewContentSize.height ?? 0
        XCTAssertGreaterThan(contentHeight, 520 * 3, "assez de contenu pour défiler")
        scroll(toY: 1200)
        let before = originY()
        XCTAssertGreaterThan(before, 1000)

        // Mise à jour par cellules : 20 photos ajoutées APRÈS la zone visible.
        var after = baseIDs
        after.insert(contentsOf: (0..<20).map { 9000 + Int64($0) }, at: 390)
        apply(photos(after), state: state)
        settle()
        let afterCells = originY()
        print("T001|origine|ajout après la zone|avant=\(before)|après=\(afterCells)")
        XCTAssertEqual(afterCells, before, accuracy: 0.5, "ajout après la zone visible : l'origine ne bouge pas")

        // Mise à jour par cellules : 20 photos ajoutées AVANT la zone visible.
        var early = after
        early.insert(contentsOf: (0..<20).map { 9500 + Int64($0) }, at: 10)
        apply(photos(early), state: state)
        settle()
        let afterEarly = originY()
        print("T001|origine|ajout avant la zone|avant=\(afterCells)|après=\(afterEarly)")
        XCTAssertEqual(afterEarly, afterCells, accuracy: 0.5, "ajout avant la zone : l'origine (en points) ne bouge pas")

        // Chemin « bibliothèque changée » (`reloadData`).
        scroll(toY: 1200)
        let beforeReload = originY()
        apply(photos(early), library: 2, state: state)
        settle()
        let afterReload = originY()
        print("T001|origine|bibliothèque changée|avant=\(beforeReload)|après=\(afterReload)")
        XCTAssertEqual(afterReload, beforeReload, accuracy: 0.5, "constat : reloadData() par apply garde l'origine (même hauteur de contenu)")
        XCTAssertEqual(published, 0)
    }

    func testReloadDataEffectOnTheCollectionSelectionAndOnTheGridSelection() {
        let state = bigSelection(from: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        XCTAssertEqual(grid.collectionView.selectionIndexPaths.count, 100)
        // `reloadData()` seul, sans `reflect` : que devient la sélection d'`NSCollectionView` ?
        grid.collectionView.reloadData()
        let afterRawReload = grid.collectionView.selectionIndexPaths.count
        print("T001|reloadData|sélection de la collection après reloadData seul|\(afterRawReload)")
        XCTAssertEqual(afterRawReload, 0, "constat (macOS 26.7.3) : reloadData() efface la sélection d'NSCollectionView")
        // Par `apply` (chemin « bibliothèque changée ») la grille la repose entièrement.
        apply(photos(baseIDs), library: 2, state: state)
        settle()
        XCTAssertEqual(selectedIDs(), state.ids, "reflect repose toute la sélection après un rechargement")
        XCTAssertEqual(grid.selectedID, state.primary)
        XCTAssertEqual(published, 0)
    }

    // MARK: - (c) ordre inversé, identifiants constants

    func testReversingTheOrderKeepsEveryCellOnItsOwnPhotoAndTheSelection() {
        let state = bigSelection(from: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        let reversed = Array(baseIDs.reversed())
        apply(photos(reversed), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), reversed)
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(grid.selectedID, state.primary)
        for index in visibleIndexes() {
            guard let cell = item(index) else { continue }
            XCTAssertEqual(
                cell.view.toolTip, "p/IMG_\(reversed[index]).jpg",
                "la cellule \(index) affiche la photo \(reversed[index])"
            )
        }
        XCTAssertEqual(published, 0)
    }

    // MARK: - (d) état modifié à identifiant constant

    func testAChangedStateAtAConstantIDReloadsOnlyThatCellAndKeepsTheSelection() {
        let state = bigSelection(from: baseIDs)
        var list = photos(baseIDs)
        apply(list, state: state)
        settle()
        let target = 2
        let others = visibleIndexes().filter { $0 != target }
        let identitiesBefore = others.map { item($0).map(ObjectIdentifier.init) }
        let countsBefore = others.map { item($0)?.configurationCount ?? -1 }
        XCTAssertEqual(item(target)?.view.alphaValue, 0.55, "photo indisponible : cellule atténuée")
        list[target] = photo(baseIDs[target], state: .unreadable)
        apply(list, state: state)
        settle()
        XCTAssertEqual(grid.photos[target].state, .unreadable)
        XCTAssertEqual(item(target)?.view.alphaValue, 1, "la cellule modifiée est rechargée avec son nouvel état")
        XCTAssertEqual(others.map { item($0).map(ObjectIdentifier.init) }, identitiesBefore, "les autres cellules restent les mêmes")
        XCTAssertEqual(others.map { item($0)?.configurationCount ?? -1 }, countsBefore, "les autres cellules ne sont pas rechargées")
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(grid.selectedID, state.primary)
        XCTAssertEqual(published, 0)
    }

    private func visibleIndexes() -> [Int] {
        grid.collectionView.indexPathsForVisibleItems().map(\.item).sorted()
    }
}
