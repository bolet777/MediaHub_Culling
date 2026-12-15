import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Slice 063 : calcul de la grille, sans `AppModel`, à partir de valeurs synthétiques.
final class LibraryProjectionTests: XCTestCase {
    private func photo(_ id: Int64, _ path: String) -> Photo {
        let ext = (path as NSString).pathExtension.lowercased()
        return Photo(
            id: id, libraryId: 1, relativePath: path, fileExtension: ext,
            byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
    }

    /// 1 et 2 : couple JPEG/DNG de 2024/01 ; 3 : 2024/02 ; 4 : hors structure.
    private lazy var photos: [Photo] = [
        photo(1, "2024/01/a.jpg"), photo(2, "2024/01/a.dng"),
        photo(3, "2024/02/b.jpg"), photo(4, "divers/c.jpg"),
    ]
    private let pair = StoredCapturePair(
        libraryID: 1, folderKey: "2024/01", stemKey: "a", jpegAssetID: 1, dngAssetID: 2, separated: false
    )

    private func input(
        scope: ViewScope = .library,
        filters: FilterCriteria = FilterCriteria(),
        decisions: [Int64: PhotoDecision] = [:],
        stars: [Int64: Int] = [:],
        pairs: [StoredCapturePair]? = nil,
        direction: LibrarySortDirection = .ascending,
        noteReads: Counter? = nil
    ) -> LibraryProjection.Input {
        LibraryProjection.Input(
            photos: photos, scope: scope, periodIndex: PeriodIndex.build(from: photos),
            filters: filters, filterKeywordIDs: [], decisions: decisions,
            displayedNote: { id in
                noteReads?.value += 1
                if let value = stars[id] { return .stars(value, provenance: .culling, differs: false, review: nil) }
                return .unrated(provenance: .none, differs: false, review: nil)
            },
            capturePairs: pairs ?? [pair], sortDirection: direction
        )
    }

    final class Counter { var value = 0 }

    private func ids(_ base: LibraryProjection.Base) -> [Int64] { base.entries.map(\.identity) }

    // MARK: - Portée, filtres, couples, ordre

    func testLibraryGroupsACompleteCoupleAndCountsFilesBeforeGrouping() {
        let base = LibraryProjection.base(input())
        XCTAssertEqual(ids(base), [1, 3, 4])
        XCTAssertEqual(base.entries.first?.kind, .couple)
        XCTAssertEqual(base.entries.first?.memberIDs, [1, 2])
        XCTAssertEqual(base.photos.map(\.id), [1, 3, 4])
        XCTAssertEqual(base.resultFileCount, 4)
    }

    func testEachScopeKeepsOnlyItsPhotos() {
        let keyword = KeywordFilter(pathKey: "k", components: ["k"])
        let person = ActivePerson(nameKey: "p", displayName: "P")
        XCTAssertEqual(ids(LibraryProjection.base(input(scope: .keyword(keyword, ids: [3], collectionID: nil)))), [3])
        XCTAssertEqual(ids(LibraryProjection.base(input(scope: .manualCollection(id: 9, memberIDs: [4, 3])))), [3, 4])
        XCTAssertEqual(ids(LibraryProjection.base(input(scope: .person(person, ids: [1])))), [1])
        XCTAssertEqual(ids(LibraryProjection.base(input(scope: .period(.month(year: 2024, month: 2))))), [3])
        XCTAssertEqual(
            ids(LibraryProjection.base(input(scope: .note(.atLeast(3)), stars: [3: 4, 4: 2]))), [3]
        )
        let rule = FilterCriteria(decisions: [.keep])
        XCTAssertEqual(
            ids(LibraryProjection.base(input(scope: .rule(id: 9, criteria: rule, keywordIDs: []), decisions: [4: .keep]))),
            [4]
        )
    }

    func testBarFiltersApplyInsideTheScope() {
        let base = LibraryProjection.base(input(
            scope: .manualCollection(id: 9, memberIDs: [3, 4]),
            filters: FilterCriteria(decisions: [.reject]),
            decisions: [1: .reject, 4: .reject]
        ))
        XCTAssertEqual(ids(base), [4])
        XCTAssertEqual(base.resultFileCount, 1)
    }

    func testACoupleWithOneMemberFilteredOutBecomesASingleEntry() {
        let base = LibraryProjection.base(input(filters: FilterCriteria(formats: [.jpeg])))
        XCTAssertEqual(ids(base), [1, 3, 4])
        XCTAssertEqual(base.entries.first?.kind, .single)
        XCTAssertEqual(base.resultFileCount, 3)
    }

    func testASeparatedCoupleIsTwoEntries() {
        var separated = pair
        separated.separated = true
        XCTAssertEqual(ids(LibraryProjection.base(input(pairs: [separated]))), [1, 2, 3, 4])
    }

    func testDescendingReversesTheOrderAndKeepsTheCouple() {
        let base = LibraryProjection.base(input(direction: .descending))
        XCTAssertEqual(ids(base), [4, 3, 1])
        XCTAssertEqual(base.entries.last?.kind, .couple)
    }

    func testTheDisplayedNoteIsReadOnlyWhenACriterionNeedsIt() {
        let reads = Counter()
        _ = LibraryProjection.base(input(filters: FilterCriteria(decisions: [.undecided]), noteReads: reads))
        XCTAssertEqual(reads.value, 0)
        _ = LibraryProjection.base(input(filters: FilterCriteria(stars: .atLeast(1)), noteReads: reads))
        XCTAssertEqual(reads.value, photos.count)
    }

    func testAnEmptyResult() {
        let base = LibraryProjection.base(input(filters: FilterCriteria(decisions: [.keep])))
        XCTAssertEqual(base.entries, [])
        XCTAssertEqual(base.photos, [])
        XCTAssertEqual(base.resultFileCount, 0)
    }

    // MARK: - Classement

    func testRankingFollowsTheOrderAndIgnoresMissingIdentities() {
        let base = LibraryProjection.base(input())
        let ranked = LibraryProjection.ranked(base.entries, order: [4, 99, 1], pathSort: nil, photos: photos)
        XCTAssertEqual(ranked.entries.map(\.identity), [4, 1])
        XCTAssertEqual(ranked.entries.last?.kind, .couple)
        XCTAssertEqual(ranked.photos.map(\.id), [4, 1])
        let proximity = LibraryProjection.ranked(base.entries, order: [4, 1], pathSort: .proximity, photos: photos)
        XCTAssertEqual(proximity.entries.map(\.identity), [4, 1])
    }

    func testSessionPathSortReplacesTheRankingOrder() {
        let base = LibraryProjection.base(input())
        let ascending = LibraryProjection.ranked(base.entries, order: [4, 3, 1], pathSort: .pathAscending, photos: photos)
        XCTAssertEqual(ascending.entries.map(\.identity), [1, 3, 4])
        let descending = LibraryProjection.ranked(base.entries, order: [1, 3, 4], pathSort: .pathDescending, photos: photos)
        XCTAssertEqual(descending.entries.map(\.identity), [4, 3, 1])
    }

    func testRankingWithNoKnownIdentityIsEmpty() {
        let base = LibraryProjection.base(input())
        let ranked = LibraryProjection.ranked(base.entries, order: [42], pathSort: nil, photos: photos)
        XCTAssertTrue(ranked.entries.isEmpty)
        XCTAssertTrue(ranked.photos.isEmpty)
    }

    // MARK: - Sélection

    func testWithoutViewChangeTheWholeSelectionIsKeptAndCouplesRemapped() {
        let before = LibraryProjection.base(input(pairs: []))
        let after = LibraryProjection.base(input())
        let next = LibraryProjection.selection(
            current: SelectionState(order: [2, 3], anchor: 2), viewChanged: false,
            previous: before.entries, next: after.entries, displayed: ids(after)
        )
        XCTAssertEqual(next.order, [1, 3])
        // Règle existante de `SelectionTransition.remap` : une ancre absente passe au dernier élément.
        XCTAssertEqual(next.anchor, 3)
    }

    func testWithoutViewChangeAPhotoThatLeftIsDropped() {
        let before = LibraryProjection.base(input())
        let after = LibraryProjection.base(input(scope: .manualCollection(id: 9, memberIDs: [3])))
        let next = LibraryProjection.selection(
            current: SelectionState(order: [3, 4], anchor: 3), viewChanged: false,
            previous: before.entries, next: after.entries, displayed: ids(after)
        )
        XCTAssertEqual(next.order, [3])
    }

    func testAViewChangeKeepsOnlyTheVisiblePrimary() {
        let before = LibraryProjection.base(input())
        let after = LibraryProjection.base(input(scope: .period(.year(2024))))
        let kept = LibraryProjection.selection(
            current: SelectionState(order: [1, 3], anchor: 1), viewChanged: true,
            previous: before.entries, next: after.entries, displayed: ids(after)
        )
        XCTAssertEqual(kept, .single(3))
        let cleared = LibraryProjection.selection(
            current: SelectionState(order: [3, 4], anchor: 3), viewChanged: true,
            previous: before.entries, next: after.entries, displayed: ids(after)
        )
        XCTAssertEqual(cleared, .empty)
    }
}
