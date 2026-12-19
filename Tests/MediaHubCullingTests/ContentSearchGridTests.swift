import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchGridTests: XCTestCase {
    private var host: SelectionTestHost!
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var subscription: AnyCancellable?

    override func setUp() async throws {
        _ = NSApplication.shared
        host = try SelectionTestHost()
        await host.open()
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("vue")
        host.model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in host.model.selectedPhotoID = $0 }
        grid.onDecision = { [unowned self] in host.model.decide($0) }
        grid.collectionView.windowIsMainAndActive = { _ in true }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        subscription = host.model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.render() }
        }
        render()
        grid.layoutSubtreeIfNeeded()
        await waitUntil { !self.grid.collectionView.indexPathsForVisibleItems().isEmpty }
        _ = window.makeFirstResponder(grid.collectionView)
    }

    override func tearDown() {
        subscription = nil
        host?.close()
        window?.orderOut(nil)
    }

    private func render() {
        guard let host, let libraryID = host.model.selectedLibraryID else { return }
        grid.apply(
            photos: host.model.displayedPhotos, libraryID: libraryID, rootURL: host.model.selectedRoot,
            thumbnails: host.model.thumbnails, selectedID: host.model.selectedPhotoID,
            selection: host.model.selection, focusToken: host.model.gridFocusToken,
            decisions: host.model.decisionState.decisions
        )
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition())
    }

    private func key(_ characters: String, code: UInt16) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private static let letterCodes: [String: UInt16] = ["p": 35, "r": 15, "x": 7, "u": 32]
    private func type(_ letter: String) { key(letter, code: Self.letterCodes[letter] ?? 0) }
    private func pressRight() { key("", code: 124) }
    private func pressLeft() { key("", code: 123) }

    func testGridMatchesRankedDisplayedPhotos() {
        XCTAssertEqual(grid.photos.map(\.relativePath), host.model.displayedPhotos.map(\.relativePath))
        XCTAssertFalse(grid.photos.isEmpty)
    }

    func testArrowsStayWithinRankedGrid() async throws {
        try host.select([host.model.displayedPhotos[0].relativePath])
        render()
        try await Task.sleep(nanoseconds: 80_000_000)
        let allowed = Set(host.model.displayedPhotos.map(\.id))
        for _ in 0..<20 {
            pressRight()
            if let id = host.model.selectedPhotoID { XCTAssertTrue(allowed.contains(id)) }
        }
        let atRight = host.model.selectedPhotoID
        pressRight()
        XCTAssertEqual(host.model.selectedPhotoID, atRight, "bloquée sur la dernière entrée classée")
        for _ in 0..<20 {
            pressLeft()
            if let id = host.model.selectedPhotoID { XCTAssertTrue(allowed.contains(id)) }
        }
        let atLeft = host.model.selectedPhotoID
        pressLeft()
        XCTAssertEqual(host.model.selectedPhotoID, atLeft, "bloquée sur la première entrée classée")
    }

    func testDecisionShortcutsApplyToSelectedPhoto() async throws {
        try host.select([grid.photos[0].relativePath])
        render()
        let id = try host.id(grid.photos[0].relativePath)
        type("x")
        await waitUntil { self.host.model.decisionState.decisions[id] == .reject }
    }

    func testAdvanceStopsAtLastRankedEntry() async throws {
        host.model.setAdvanceAfterDecision(true)
        try host.select([grid.photos.first!.relativePath])
        render()
        let lastID = grid.photos.last!.id
        for _ in 0..<max(0, grid.photos.count - 1) {
            let before = host.model.selectedPhotoID
            type("p")
            await waitUntil { self.host.model.selectedPhotoID != before }
        }
        let atLast = host.model.selectedPhotoID
        type("p")
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(host.model.selectedPhotoID, atLast)
        XCTAssertEqual(atLast, lastID)
    }

    func testSelectAllTargetsUnionOfDisplayedFiles() {
        host.model.selectAllDisplayed()
        let expected = Set(host.model.displayedPhotos.map(\.id))
        XCTAssertEqual(Set(host.model.selection.order), expected)
    }

    func testFocusedContentFieldKeepsGridFromTakingKeyboard() {
        let token = host.model.gridFocusToken
        host.model.setFilterSearchMode(.content)
        host.model.setFilterSearchFocused(true)
        host.model.requestGridFocus()
        XCTAssertEqual(host.model.gridFocusToken, token)
    }

    func testDragOfferCarriesRankedDisplayedPhotos() async throws {
        host.model.selectAllDisplayed()
        render()
        let expected = host.model.displayedPhotos.map(\.id)
        let offer = grid.makeDragOffer(for: grid.photos[0].id)
        XCTAssertEqual(offer?.photoIDs, expected)
        XCTAssertFalse(expected.isEmpty)
    }

    func testViewerNavigatesWithinRankedResults() async throws {
        try host.select([grid.photos[0].relativePath])
        render()
        let ranked = host.model.displayedPhotos.map(\.id)
        host.model.openViewer()
        XCTAssertTrue(host.model.viewerSession.isViewerOpen)
        XCTAssertEqual(host.model.viewer.photoID, ranked.first)
        guard ranked.count > 1 else { return }
        key("", code: 124)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(host.model.viewer.photoID, ranked[1])
        XCTAssertTrue(ranked.contains(host.model.viewer.photoID ?? -1))
    }
}