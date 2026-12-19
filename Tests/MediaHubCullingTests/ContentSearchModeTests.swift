import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchModeTests: XCTestCase {
    private var support: URL!
    private var library: TemporaryLibrary!
    private var model: AppModel!

    override func setUp() async throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-search-mode-\(UUID().uuidString)")
        library = try TemporaryLibrary(prefix: "content-search-mode-lib")
        try library.addImage("2024/01/a.jpg", shade: 0.2)
        try library.addImage("2024/01/b.jpg", shade: 0.5)
        let preferences = "content-search-mode-\(UUID().uuidString)"
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 2, Date() < deadline { await Task.yield() }
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
    }

    override func tearDown() {
        model?.shutDown()
        library?.remove()
        try? FileManager.default.removeItem(at: support)
    }

    func testDefaultModeIsNameAndContentDraftDoesNotFilter() {
        XCTAssertEqual(model.filterBar.filterSearchMode, .name)
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("soleil")
        XCTAssertTrue(model.filterBar.filters.name.isEmpty)
        XCTAssertEqual(model.displayedPhotos.count, 2)
        XCTAssertNil(model.contentSearchController?.activeQueryText)
    }

    func testEnterValidatesContentSearchAndEscapeKeepsActiveQuery() async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("  mer  ")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "mer")
        model.setContentSearchDraftText("autre brouillon")
        model.leaveFilterSearch()
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "mer")
    }

    func testEmptyEnterLeavesSearchInactive() {
        model.setFilterSearchMode(.content)
        model.setFilterSearchFocused(true)
        model.setContentSearchDraftText("   ")
        model.submitFilterSearchField()
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertTrue(model.filterBar.isFilterSearchFocused)
    }

    func testChipCountsInBadgeAndClearAllRemovesOnlyContent() async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("chien")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(model.appliedFilterCount, 1)
        XCTAssertTrue(model.filterChips.contains(.content))
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(model.appliedFilterCount, 2)
        model.clearAllFilters()
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
    }

    func testClearDraftDoesNotRemoveValidatedChip() async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("forêt")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        model.setContentSearchDraftText("brouillon")
        model.clearActiveSearchFieldDraft()
        XCTAssertTrue(model.isContentSearchActive)
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "")
    }

    func testCrossModeDoesNotRemoveOtherPastille() async throws {
        model.setFilterSearchText("a.jpg")
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("ciel")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertFalse(model.filterBar.filters.name.isEmpty)
        XCTAssertTrue(model.isContentSearchActive)
    }

    func testSortMenuIncludesProximityOnlyWhileActive() async throws {
        XCTAssertEqual(model.sortMenuChoices.map(\.title), ["Croissant", "Décroissant"])
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("test")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(
            model.sortMenuChoices.map(\.title),
            [ContentSearchText.Sort.proximity, "Croissant", "Décroissant"]
        )
        model.removeContentSearchChip()
        XCTAssertEqual(model.sortMenuChoices.map(\.title), ["Croissant", "Décroissant"])
    }
}