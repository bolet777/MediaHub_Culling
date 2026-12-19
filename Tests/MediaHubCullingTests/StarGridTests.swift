import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Recliquer l'étoile 1 éteint la note. Un autre rang pose cette note, même s'il est déjà affiché.
final class ThumbnailStarClickTests: XCTestCase {
    func testRepeatedOneClearsAndAnyOtherRankSets() {
        XCTAssertNil(ThumbnailStarClick.value(clicked: 1, current: 1))
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: 0), PhotoRating(1))
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: 3), PhotoRating(1))
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 1, current: nil), PhotoRating(1))
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 3, current: 3), PhotoRating(3))
        XCTAssertEqual(ThumbnailStarClick.value(clicked: 5, current: 1), PhotoRating(5))
    }
}

/// La bande peint une clé déjà calculée. Elle ne relit rien et ne recharge pas les autres vignettes.
@MainActor
final class StarGridTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var model: AppModel!
    private let photoCount = 24

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-star-grid-\(UUID().uuidString)")
        preferencesName = "culling-test-star-grid-\(UUID().uuidString)"
        folder = try TemporaryLibrary(prefix: "culling-star-grid")
        for photo in 0..<photoCount {
            try folder.addImage("p/IMG_\(String(format: "%03d", photo)).jpg", shade: Double(photo) / 40)
        }
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in model.selectedPhotoID = $0 }
        grid.onDecision = { [unowned self] in model.decide($0) }
        grid.onRate = { [unowned self] in model.rate($0) }
        grid.collectionView.windowIsMainAndActive = { _ in true }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        await model.add(folder: folder.root)
        await waitUntil { self.model.photos.count == self.photoCount }
        render(keys: [:])
        grid.layoutSubtreeIfNeeded()
        await waitUntil { !self.grid.collectionView.indexPathsForVisibleItems().isEmpty }
    }

    override func tearDown() async throws {
        model.shutDown()
        window.orderOut(nil)
        window = nil
        grid = nil
        model = nil
        folder.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func testBandsStayUnderThePhotoAndAKeyChangeDoesNotReloadOrScroll() async throws {
        let ids = model.photos.map(\.id)
        var keys = Dictionary(uniqueKeysWithValues: ids.map { ($0, 0) })
        keys[ids[0]] = 4
        keys[ids[1]] = -1
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()
        select(0)
        model.decide(.keep)
        await waitUntil { self.model.decisionState.decisions[ids[0]] == .keep }
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()

        let rated = try XCTUnwrap(cell(0))
        let review = try XCTUnwrap(cell(1))
        let empty = try XCTUnwrap(cell(2))
        XCTAssertEqual(rated.noteBand, .stars(4))
        XCTAssertEqual(rated.noteBand.accessibilityLabel, "4 étoiles")
        XCTAssertEqual(review.noteBand, .review)
        XCTAssertEqual(review.noteBand.accessibilityLabel, "À vérifier")
        XCTAssertEqual(empty.noteBand, .stars(0))
        XCTAssertEqual(empty.noteBand.accessibilityLabel, "Sans note")
        XCTAssertEqual(rated.fileNameText, model.photos[0].fileName)
        XCTAssertFalse(rated.imageFrame.intersects(rated.fileNameFrame), "le nom recouvre la photo")
        XCTAssertFalse(rated.fileNameFrame.intersects(rated.noteFrame), "le nom recouvre la bande")
        XCTAssertGreaterThanOrEqual(rated.fileNameFrame.minY, rated.noteFrame.maxY - 0.5)
        XCTAssertGreaterThanOrEqual(rated.imageFrame.minY, rated.fileNameFrame.maxY - 0.5)
        XCTAssertFalse(rated.imageFrame.intersects(rated.noteFrame), "la bande recouvre la photo")
        XCTAssertGreaterThanOrEqual(rated.imageFrame.minY, rated.noteFrame.maxY - 0.5)
        let nameHit = rated.view.hitTest(rated.view.convert(
            NSPoint(x: rated.fileNameFrame.midX, y: rated.fileNameFrame.midY), to: rated.view.superview
        ))
        XCTAssertFalse(nameHit is NSTextField)
        let badge = try XCTUnwrap(rated.decisionBadgeFrameInCell())
        XCTAssertFalse(rated.imageFrame.intersects(badge), "l'icône de décision recouvre la photo")
        XCTAssertTrue(rated.noteFrame.contains(badge), "l'icône de décision quitte la bande")
        let hit = rated.view.hitTest(rated.view.convert(
            NSPoint(x: rated.noteFrame.midX, y: rated.noteFrame.midY), to: rated.view.superview
        ))
        XCTAssertFalse(hit is NSImageView)
        XCTAssertFalse(hit is NSTextField)
        XCTAssertFalse(hit is NSButton)

        grid.contentView.scroll(to: NSPoint(x: 0, y: 40))
        grid.reflectScrolledClipView(grid.contentView)
        let origin = grid.contentView.bounds.origin
        let counts = visibleCells().map(\.configurationCount)
        let updates = Dictionary(uniqueKeysWithValues: grid.collectionView.indexPathsForVisibleItems().compactMap { path -> (Int, Int)? in
            guard let item = cell(path.item) else { return nil }
            return (path.item, item.noteUpdateCount)
        })
        keys[ids[0]] = 2
        render(keys: keys)
        XCTAssertEqual(grid.contentView.bounds.origin, origin, "changer une note fait défiler")
        XCTAssertEqual(visibleCells().map(\.configurationCount), counts, "les vignettes sont rechargées")
        XCTAssertEqual(cell(0)?.noteBand, .stars(2))
        XCTAssertEqual(cell(0)?.noteUpdateCount, (updates[0] ?? 0) + 1)
        XCTAssertEqual(cell(1)?.noteBand, .review)
        XCTAssertEqual(cell(1)?.noteUpdateCount, updates[1] ?? 0)
    }

    /// Étoiles et nom au bord gauche de la photo, icône de décision au bord droit, sur la même
    /// ligne, bande de 18 pt, y compris à la largeur minimale d'une cellule (190 pt) ; rien sans décision.
    func testDecisionIconSitsRightOfTheStarsOnOneLineAtEveryWidth() async throws {
        let ids = model.photos.map(\.id)
        var keys = Dictionary(uniqueKeysWithValues: ids.map { ($0, 0) })
        keys[ids[0]] = 3
        keys[ids[1]] = -1
        keys[ids[2]] = 5
        select(0)
        model.decide(.keep)
        await waitUntil { self.model.decisionState.decisions[ids[0]] == .keep }
        select(1)
        model.decide(.maybe)
        await waitUntil { self.model.decisionState.decisions[ids[1]] == .maybe }
        select(2)
        model.decide(.reject)
        await waitUntil { self.model.decisionState.decisions[ids[2]] == .reject }

        for width in [CGFloat(190), 300, 760] {
            let view = NoteCellView(
                tile: TileView(), caption: FileNameLabel(), band: NoteBandView(), mark: DecisionMarkView()
            )
            view.frame = NSRect(x: 0, y: 0, width: width, height: 150)
            view.caption.stringValue = "DSC_1037.jpg"
            view.layoutSubtreeIfNeeded()
            view.layout()
            XCTAssertEqual(view.caption.stringValue, "DSC_1037.jpg")
            XCTAssertEqual(view.caption.alignment, .left)
            XCTAssertEqual(view.caption.lineBreakMode, .byTruncatingMiddle)
            XCTAssertFalse(view.tile.frame.intersects(view.caption.frame), "le nom recouvre la photo, \(width)")
            XCTAssertFalse(view.caption.frame.intersects(view.band.frame), "le nom recouvre la bande, \(width)")
            XCTAssertGreaterThanOrEqual(view.caption.frame.minY, view.band.frame.maxY - 0.5)
            XCTAssertGreaterThanOrEqual(view.tile.frame.minY, view.caption.frame.maxY - 0.5)
            XCTAssertEqual(view.caption.frame.minX, view.tile.frame.minX, accuracy: 0.5, "nom au bord gauche de la photo, \(width)")
            XCTAssertEqual(view.band.frame.height, GridMetrics.noteBandHeight, "hauteur de la bande, largeur \(width)")
            view.band.show(.stars(3))
            view.mark.setDecision(.keep)
            view.band.layout()
            view.layout()
            let stars = view.band.subviews.compactMap { $0 as? NSImageView }.filter { !$0.isHidden }
            XCTAssertEqual(stars.count, 5)
            let starsMinX = try XCTUnwrap(stars.map(\.frame.minX).min())
            let starsMaxX = try XCTUnwrap(stars.map(\.frame.maxX).max())
            XCTAssertEqual(starsMinX, view.tile.frame.minX, accuracy: 0.5, "étoiles au bord gauche de la photo, \(width)")
            XCTAssertEqual(view.caption.frame.minX, starsMinX, accuracy: 0.5, "le nom et les étoiles partent du même bord")
            let mark = view.mark.frame
            XCTAssertLessThan(starsMaxX, mark.minX, "les étoiles ne rencontrent pas l'icône")
            XCTAssertEqual(mark.maxX, width, accuracy: 0.5, "icône au bord droit de la photo, \(width)")
            XCTAssertGreaterThan(mark.minX, width / 2, "icône dans la moitié droite, \(width)")
            XCTAssertEqual(mark.width, mark.height, "cadre carré")
            XCTAssertEqual(mark.size, NSSize(width: GridMetrics.noteBandHeight, height: GridMetrics.noteBandHeight))
            XCTAssertEqual(mark.midY, stars[0].frame.midY, accuracy: 0.5, "même ligne que les étoiles, \(width)")
            XCTAssertEqual(mark.midY, view.band.frame.midY, accuracy: 0.5)
            XCTAssertTrue(view.band.frame.contains(mark))
            XCTAssertNil(view.mark.hitTest(NSPoint(x: mark.midX, y: mark.midY)))
            view.band.show(.review)
            view.band.layout()
            let review = try XCTUnwrap(view.band.subviews.compactMap { $0 as? NSTextField }.first)
            XCTAssertEqual(review.alignment, .left)
            XCTAssertEqual(review.frame.minX, 0, accuracy: 0.5, "« À vérifier » au bord gauche")
            view.mark.setDecision(nil)
            XCTAssertTrue(view.mark.isHidden, "sans décision, l'emplacement reste vide")
        }

        render(keys: keys)
        grid.layoutSubtreeIfNeeded()
        let symbols = (0..<4).map { cell($0)?.decisionIndicator?.symbol }
        XCTAssertEqual(symbols, ["checkmark", "clock", "xmark", nil])
        for index in 0..<3 {
            let item = try XCTUnwrap(cell(index))
            let mark = try XCTUnwrap(item.decisionBadgeFrameInCell())
            XCTAssertEqual(item.noteFrame.height, GridMetrics.noteBandHeight)
            XCTAssertEqual(mark.midY, item.noteFrame.midY, accuracy: 0.5)
            XCTAssertEqual(mark.maxX, item.noteFrame.maxX, accuracy: 0.5)
            XCTAssertFalse(item.imageFrame.intersects(mark))
        }
        XCTAssertNil(cell(3)?.decisionBadgeFrameInCell())
    }

    func testClickingAStarRatesTheSelectionAndClearsOnlyARepeatedOne() async throws {
        var received: [PhotoRating?] = []
        grid.onRate = { received.append($0) }
        var state = SelectionState.empty
        let ids = model.photos.map(\.id)
        grid.onSelectionGesture = { gesture in
            state = SelectionRules.apply(gesture, to: state, displayed: ids)
            return state
        }
        var keys = Dictionary(uniqueKeysWithValues: ids.map { ($0, 0) })
        keys[ids[0]] = 4
        keys[ids[1]] = 1
        keys[ids[2]] = 3
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()

        clickStar(0, rank: 2)
        XCTAssertEqual(received, [PhotoRating(2)])
        XCTAssertEqual(state, .single(ids[0]))

        keys[ids[0]] = 1
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()
        clickStar(0, rank: 1)
        XCTAssertNil(received.last!)

        keys[ids[0]] = 3
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()
        clickStar(0, rank: 3)
        XCTAssertEqual(received.last!, PhotoRating(3))

        keys[ids[0]] = 1
        keys[ids[1]] = 1
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()
        grid.perform(.selectionGesture(.click(ids[0])))
        grid.perform(.selectionGesture(.command(ids[1])))
        clickStar(0, rank: 1)
        XCTAssertNil(received.last!)
        XCTAssertEqual(state.ids, Set([ids[0], ids[1]]))

        keys[ids[0]] = 1
        keys[ids[1]] = 4
        render(keys: keys)
        grid.layoutSubtreeIfNeeded()
        grid.perform(.selectionGesture(.click(ids[0])))
        grid.perform(.selectionGesture(.command(ids[1])))
        clickStar(1, rank: 1)
        XCTAssertEqual(received.last!, PhotoRating(1))
        XCTAssertEqual(state.ids, Set([ids[0], ids[1]]))

        grid.perform(.selectionGesture(.click(ids[0])))
        clickStar(2, rank: 2)
        XCTAssertEqual(received.last!, PhotoRating(2))
        XCTAssertEqual(state, .single(ids[2]))
    }

    func testRatingAndReleaseRepaintTheBandWithoutWritingTheFile() async throws {
        let before = try folder.snapshot()
        let id = model.photos[0].id
        select(0)
        model.rate(PhotoRating(4))
        await waitUntil { self.model.displayedRatingKey(id) == 4 }
        render(keys: model.displayedRatingKeys)
        XCTAssertEqual(cell(0)?.noteBand, .stars(4))

        try writeRating(.stars(5), for: id)
        await waitUntil { self.model.notes.fileRatings[id]?.imageToken == .stars(5) }
        model.releaseNote()
        await waitUntil { self.model.notes.ratings[id] == nil && self.model.displayedRatingKey(id) == 5 }
        render(keys: model.displayedRatingKeys)
        XCTAssertEqual(cell(0)?.noteBand, .stars(5))
        XCTAssertEqual(cell(0)?.noteBand.accessibilityLabel, "5 étoiles")

        let reviewID = model.photos[1].id
        try writeRating(.rejected, for: reviewID)
        await waitUntil { self.model.displayedRatingKey(reviewID) == -1 }
        render(keys: model.displayedRatingKeys)
        XCTAssertEqual(cell(1)?.noteBand, .review)
        XCTAssertEqual(try folder.snapshot(), before)
    }

    private func render(keys: [Int64: Int]) {
        guard let libraryID = model.selectedLibraryID else { return }
        grid.apply(
            photos: model.photos, libraryID: libraryID, rootURL: model.selectedRoot,
            thumbnails: model.thumbnails, selectedID: model.selectedPhotoID,
            focusToken: model.gridFocusToken, decisions: model.decisionState.decisions, noteKeys: keys
        )
    }

    private func clickStar(_ index: Int, rank: Int) {
        let item = cell(index)!
        let frame = item.starFrameInCell(rank: rank)!
        let point = item.view.convert(CGPoint(x: frame.midX, y: frame.midY), to: nil)
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 1,
            windowNumber: window.windowNumber, context: nil, eventNumber: index + rank,
            clickCount: 1, pressure: 1
        )!
        grid.collectionView.mouseDown(with: event)
    }

    private func select(_ index: Int) {
        let path = IndexPath(item: index, section: 0)
        grid.collectionView.selectionIndexPaths = [path]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [path])
    }

    private func cell(_ index: Int) -> PhotoItem? {
        grid.collectionView.item(at: IndexPath(item: index, section: 0)) as? PhotoItem
    }

    private func visibleCells() -> [PhotoItem] {
        grid.collectionView.indexPathsForVisibleItems().sorted { $0.item < $1.item }.compactMap { cell($0.item) }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func writeRating(_ token: ExternalRatingToken, for photoID: Int64) throws {
        let read = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, keywords: [],
            fileRating: FileRatingRead(
                imageToken: token, imageFailed: false
            )
        )
        XCTAssertEqual(try model.catalog?.writeKeywordRead(read, forPhoto: photoID), .written)
    }
}
