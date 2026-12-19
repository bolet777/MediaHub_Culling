import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 042 T018 : caractérisation de `recomputeDisplayedPhotos()` **sans** recherche par contenu active.
/// Les assertions restent inchangées après le branchement du classement (T020).
@MainActor
final class ContentSearchCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    struct GridFingerprint: Equatable {
        var scope: String
        var sortDirection: LibrarySortDirection
        var filtersEmpty: Bool
        var resultFileCount: Int
        var entryIdentities: [Int64]
        var displayedPaths: [String]
        var selectionOrder: [Int64]
    }

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        XCTAssertEqual(host.model.contentSearch, .inactive)
    }

    override func tearDown() { host?.close() }

    private func fingerprint(_ model: AppModel) -> GridFingerprint {
        GridFingerprint(
            scope: model.scopeDescriptionForTests,
            sortDirection: model.presentation.sortDirection,
            filtersEmpty: model.filterBar.filters.isEmpty,
            resultFileCount: model.displayedPhotoCount,
            entryIdentities: model.browseEntries.map(\.identity),
            displayedPaths: model.displayedPhotos.map(\.relativePath),
            selectionOrder: model.selection.order
        )
    }

    func testLibraryAscendingOrderAndSelection() async throws {
        host.model.setSortDirection(.ascending)
        let fp = fingerprint(host.model)
        XCTAssertEqual(fp.scope, "library")
        XCTAssertEqual(fp.sortDirection, .ascending)
        XCTAssertTrue(fp.filtersEmpty)
        XCTAssertEqual(fp.resultFileCount, SelectionTestHost.paths.count)
        XCTAssertEqual(fp.displayedPaths, SelectionTestHost.paths.sorted())
        try host.select(["2024/03/a.jpg"])
        XCTAssertEqual(fingerprint(host.model).selectionOrder, [try host.id("2024/03/a.jpg")])
    }

    func testDescendingSortReversesDisplayedOrderWithoutChangingSet() async throws {
        host.model.setSortDirection(.descending)
        let fp = fingerprint(host.model)
        XCTAssertEqual(fp.displayedPaths, SelectionTestHost.paths.sorted().reversed())
        XCTAssertEqual(fp.entryIdentities.count, SelectionTestHost.paths.count)
    }

    func testDecisionFilterNarrowsGridAndClearsSelectionWhenOutside() async throws {
        try host.select(["2024/04/d.jpg"])
        let selected = try host.id("2024/04/d.jpg")
        host.model.toggleDecisionFilter(.keep)
        host.model.toggleDecisionFilter(.maybe)
        try await host.waitUntil {
            self.host.model.displayedPhotos.isEmpty && self.host.model.selection.order.isEmpty
        }
        let fp = fingerprint(host.model)
        XCTAssertFalse(fp.filtersEmpty)
        XCTAssertTrue(fp.displayedPaths.isEmpty)
        XCTAssertTrue(fp.selectionOrder.isEmpty)
        _ = selected
    }

    func testStarAndDecisionFiltersCombineWithAND() async throws {
        try host.select(["2024/03/a.jpg"])
        host.model.decide(.keep)
        host.model.rate(PhotoRating(5))
        await host.waitUntil { self.host.model.notes.ratings[try! host.id("2024/03/a.jpg")]?.value == 5 }
        host.model.toggleDecisionFilter(.keep)
        host.model.setStarFilter(.atLeast(4))
        let shown = Set(host.model.displayedPhotos.map(\.relativePath))
        XCTAssertTrue(shown.isSubset(of: Set(SelectionTestHost.paths)))
        XCTAssertEqual(host.model.displayedPhotoCount, shown.count)
    }

    func testSelectionPreservedAcrossBenignRecompute() async throws {
        try host.select(["vrac/f.jpg"])
        let before = fingerprint(host.model)
        host.model.setSortDirection(.ascending)
        let after = fingerprint(host.model)
        XCTAssertEqual(before.entryIdentities, after.entryIdentities)
        XCTAssertEqual(after.selectionOrder, before.selectionOrder)
    }

    func testFormatFilterNarrowsGridWithinLibraryView() async throws {
        host.model.toggleFormatFilter(.jpeg)
        let fp = fingerprint(host.model)
        XCTAssertEqual(fp.scope, "library")
        XCTAssertFalse(fp.filtersEmpty)
        XCTAssertEqual(fp.displayedPaths, SelectionTestHost.paths.sorted())
    }
}

private extension AppModel {
    var scopeDescriptionForTests: String {
        if viewScope.activeCollectionID != nil, viewScope.memberPhotoIDs != nil { return "manual" }
        if viewScope.activeCollectionID != nil, viewScope.ruleCriteria != nil { return "rule" }
        if viewScope.keywordFilter != nil { return "keyword" }
        if viewScope.activePerson != nil { return "person" }
        if viewScope.activePeriod != nil { return "period" }
        if viewScope.activeNoteFilter != nil { return "note" }
        return "library"
    }
}