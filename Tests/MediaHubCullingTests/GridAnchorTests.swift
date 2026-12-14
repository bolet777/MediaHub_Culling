import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Ancrage du défilement quand la largeur de la grille change (slice 055).
@MainActor
final class GridAnchorTests: XCTestCase {
    private var window: NSWindow!
    private var host: NSView!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var selection: Int64?
    private var mode: LibraryDisplayMode = .thumbnails

    private let largeCount = 600
    private let baseWidth: CGFloat = 1000
    private let shrinkDelta: CGFloat = 341
    private let focusIndex = 250

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-anchor-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: baseWidth, height: 720),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        host = NSView(frame: NSRect(x: 0, y: 0, width: baseWidth, height: 720))
        grid = PhotoGridView(frame: host.bounds)
        host.addSubview(grid)
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        mode = .thumbnails
        render()
        settleLayout()
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        host = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos(count: Int = 600) -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func render() {
        grid.apply(
            photos: photos(count: largeCount), libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection, focusToken: 0, displayMode: mode
        )
    }

    private func settleLayout() {
        grid.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    @discardableResult
    private func resizeGrid(width: CGFloat) -> Bool {
        grid.frame = NSRect(x: 0, y: 0, width: width, height: host.bounds.height)
        XCTAssertEqual(grid.bounds.width, width, accuracy: 0.5, "la grille doit réellement changer de largeur")
        grid.layoutSubtreeIfNeeded()
        render()
        settleLayout()
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        return true
    }

    /// Ordre de l'application : la largeur change, puis la disposition, sans `apply()`.
    private func changeWidthWithoutApply(_ width: CGFloat) {
        grid.frame = NSRect(x: 0, y: 0, width: width, height: host.bounds.height)
        XCTAssertEqual(grid.bounds.width, width, accuracy: 0.5, "la grille doit réellement changer de largeur")
        grid.layoutSubtreeIfNeeded()
        grid.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func placePrimaryAndScroll() {
        selection = 1000 + Int64(focusIndex)
        render()
        settleLayout()
        XCTAssertGreaterThan(
            grid.contentView.bounds.origin.y, 100,
            "la sélection doit avoir fait défiler la grille"
        )
        assertIndexVisible(focusIndex, "avant changement de largeur")
    }

    private func frame(of index: Int) -> NSRect? {
        grid.collectionView.collectionViewLayout?
            .layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
    }

    /// La première photo réellement visible, d'après la disposition (pas la liste des cellules affichées,
    /// qui peut retarder d'un passage de mise en page).
    private func topVisibleIndexFromLayout() -> Int {
        let rect = grid.collectionView.visibleRect
        let paths = grid.collectionView.collectionViewLayout?.layoutAttributesForElements(in: rect)
            .compactMap { $0.indexPath } ?? []
        return paths.min { lhs, rhs in
            let l = frame(of: lhs.item)?.minY ?? 0, r = frame(of: rhs.item)?.minY ?? 0
            return l == r ? lhs.item < rhs.item : l < r
        }?.item ?? 0
    }

    private func rowStride(at width: CGFloat) -> CGFloat {
        GridMetrics.rowStride(forWidth: width, displayMode: mode)
    }

    private func assertIndexVisible(_ index: Int, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let frame = frame(of: index) else {
            return XCTFail("pas de frame pour \(index) (\(context))", file: file, line: line)
        }
        let visible = grid.collectionView.visibleRect
        XCTAssertTrue(
            visible.intersects(frame),
            "\(context) : photo \(index) \(frame) hors zone \(visible)", file: file, line: line
        )
    }

    private func assertVerticallyCentered(
        _ index: Int, width: CGFloat, context: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let frame = frame(of: index) else {
            return XCTFail("pas de frame (\(context))", file: file, line: line)
        }
        let visible = grid.collectionView.visibleRect
        let delta = abs(frame.midY - visible.midY)
        XCTAssertLessThanOrEqual(
            delta, rowStride(at: width),
            "\(context) : centre photo \(index) écart \(delta) > une ligne (\(visible))", file: file, line: line
        )
    }

    /// TV-001 / TV-007 : changement réel de frame, pas un `layout()` isolé.
    func testPrimaryStaysVisibleAndCenteredAfterWidthShrinksLikeInspector() {
        selection = 1000 + Int64(focusIndex)
        render()
        settleLayout()
        assertIndexVisible(focusIndex, "avant rétrécissement")
        if case .primaryCentered(let index)? = grid.scrollAnchorForTests {
            XCTAssertEqual(index, focusIndex)
        } else {
            XCTFail("primaryCentered attendu, reçu \(String(describing: grid.scrollAnchorForTests))")
        }

        let narrowed = baseWidth - shrinkDelta
        _ = resizeGrid(width: narrowed)

        assertIndexVisible(focusIndex, "après rétrécissement type inspecteur")
        assertVerticallyCentered(focusIndex, width: narrowed, context: "TV-001")
    }

    func testTwoStepColumnChangeKeepsPrimaryVisibleAndCentered() {
        selection = 1000 + Int64(focusIndex)
        render()
        settleLayout()

        resizeGrid(width: 820)
        assertIndexVisible(focusIndex, "étape intermédiaire")

        let narrowed = baseWidth - shrinkDelta
        resizeGrid(width: narrowed)

        assertIndexVisible(focusIndex, "après deux rétrécissements")
        assertVerticallyCentered(focusIndex, width: narrowed, context: "TV-002")
    }

    func testTopRowAnchorWhenPrimaryOffScreenBeforeWidthChange() {
        selection = 1000 + Int64(focusIndex)
        render()
        settleLayout()

        var origin = grid.contentView.bounds.origin
        origin.y += 2000
        grid.contentView.bounds.origin = origin
        grid.reflectScrolledClipView(grid.contentView)
        settleLayout()
        render()
        settleLayout()

        let topIndex = grid.collectionView.indexPathsForVisibleItems().map(\.item).min() ?? 0
        let topBefore = frame(of: topIndex)?.minY ?? 0
        let scrollBefore = grid.contentView.bounds.origin.y

        resizeGrid(width: baseWidth - shrinkDelta)

        let topAfter = frame(of: topIndex)?.minY ?? 0
        let scrollAfter = grid.contentView.bounds.origin.y
        let rowShift = abs((topAfter - scrollAfter) - (topBefore - scrollBefore))
        XCTAssertLessThanOrEqual(
            rowShift, rowStride(at: baseWidth - shrinkDelta) + 1,
            "TV-003 : la ligne du haut a sauté de \(rowShift)"
        )
    }

    func testNoScrollWhenWidthUnchanged() {
        selection = 1000 + Int64(focusIndex)
        render()
        settleLayout()
        let origin = grid.contentView.bounds.origin

        grid.layoutSubtreeIfNeeded()
        grid.apply(
            photos: photos(count: largeCount), libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection, focusToken: 0, displayMode: mode
        )
        settleLayout()

        XCTAssertEqual(grid.contentView.bounds.origin.y, origin.y, accuracy: 0.5, "TV-004")
    }

    func testContentBoundsAtFirstAndLastPhoto() {
        selection = 1000
        render()
        settleLayout()
        resizeGrid(width: baseWidth - shrinkDelta)
        XCTAssertLessThanOrEqual(grid.contentView.bounds.origin.y, 0.5, "TV-005 début")

        selection = 1000 + Int64(largeCount - 1)
        render()
        settleLayout()
        resizeGrid(width: baseWidth - shrinkDelta)
        assertIndexVisible(largeCount - 1, "TV-005 fin")
    }

    func testListModePrimaryCenteredAfterWidthChange() {
        mode = .list
        selection = 1000 + Int64(focusIndex)
        render()
        settleLayout()
        resizeGrid(width: baseWidth - shrinkDelta)
        assertIndexVisible(focusIndex, "liste")
        assertVerticallyCentered(focusIndex, width: baseWidth - shrinkDelta, context: "TV-006")
    }

    /// Ordre réel : `apply()` pose la sélection à largeur large, puis seul le cadre rétrécit.
    func testPrimaryStaysCenteredWhenWidthShrinksWithoutApply() {
        placePrimaryAndScroll()
        let narrowed = baseWidth - shrinkDelta
        changeWidthWithoutApply(narrowed)
        assertIndexVisible(focusIndex, "après rétrécissement sans apply")
        assertVerticallyCentered(focusIndex, width: narrowed, context: "ordre réel")
    }

    /// Après la restauration, un défilement manuel ne doit pas être annulé par un layout,
    /// et le rétrécissement suivant s'ancre sur cette nouvelle position.
    func testManualScrollAfterWidthRestoreIsNotRolledBack() {
        placePrimaryAndScroll()
        let narrowed = baseWidth - shrinkDelta
        changeWidthWithoutApply(narrowed)

        let restored = grid.contentView.bounds.origin.y
        var origin = grid.contentView.bounds.origin
        origin.y += 1_500
        grid.contentView.bounds.origin = origin
        grid.reflectScrolledClipView(grid.contentView)
        let scrolled = grid.contentView.bounds.origin.y
        XCTAssertGreaterThan(scrolled, restored + 1_000, "le défilement manuel de 1 500 pt doit prendre")

        let topIndex = topVisibleIndexFromLayout()
        let topBefore = frame(of: topIndex)?.minY ?? 0

        grid.needsLayout = true
        grid.layoutSubtreeIfNeeded()
        XCTAssertEqual(
            grid.contentView.bounds.origin.y, scrolled, accuracy: 0.5,
            "un layout sans changement de largeur ne doit pas ramener l'ancienne ancre"
        )

        let tighter = narrowed - 180
        changeWidthWithoutApply(tighter)
        let topAfter = frame(of: topIndex)?.minY ?? 0
        let scrollAfter = grid.contentView.bounds.origin.y
        let rowShift = abs((topAfter - scrollAfter) - (topBefore - scrolled))
        XCTAssertLessThanOrEqual(
            rowShift, rowStride(at: tighter) + 1,
            "le 2e rétrécissement doit ancrer la position défilée (\(rowShift) pt), pas l'ancre d'avant le défilement"
        )
        XCTAssertGreaterThan(
            scrollAfter, restored + 400,
            "le 2e rétrécissement ne doit pas revenir vers l'ancre centrée d'avant le défilement"
        )
    }

    func testListModePrimaryStaysCenteredWhenWidthShrinksWithoutApply() {
        mode = .list
        placePrimaryAndScroll()
        let narrowed = baseWidth - shrinkDelta
        changeWidthWithoutApply(narrowed)
        assertIndexVisible(focusIndex, "liste après rétrécissement sans apply")
        assertVerticallyCentered(focusIndex, width: narrowed, context: "ordre réel liste")
    }

    /// L'inspecteur disparaît : la principale est déjà visible, puis le cadre s'élargit sans `apply()`.
    func testPrimaryStaysCenteredWhenWidthGrowsWithoutApply() {
        placePrimaryAndScroll()
        let narrowed = baseWidth - shrinkDelta
        changeWidthWithoutApply(narrowed)
        assertIndexVisible(focusIndex, "avant agrandissement")
        changeWidthWithoutApply(baseWidth)
        assertIndexVisible(focusIndex, "après agrandissement sans apply")
        assertVerticallyCentered(focusIndex, width: baseWidth, context: "agrandissement")
    }
}