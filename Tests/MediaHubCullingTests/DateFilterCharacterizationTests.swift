import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 081, caractérisation (écrite et verte **avant** tout changement de `Sources/`).
/// CT-3 : portée puis critères par ET ; un couple n'est une entrée que si ses deux membres passent.
/// CT-4 : le nombre d'une collection v2 dans la barre latérale égale sa grille.
/// CT-5 : ordre et retrait un à un des chips existantes.
@MainActor
final class DateFilterCharacterizationTests: XCTestCase {
    // MARK: - CT-3 Combinaison (projection pure)

    private func photo(_ id: Int64, _ path: String) -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: path, fileExtension: (path as NSString).pathExtension.lowercased(),
            byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
    }

    func testCT3_ScopeThenTwoCriteriaGiveTheIntersectionAndAHalfCoupleIsNoEntry() {
        let photos = [
            photo(1, "2024/07/a.jpg"), photo(2, "2024/07/a.dng"), photo(3, "2024/07/b.jpg"),
            photo(4, "2024/07/c.jpg"), photo(5, "2024/08/d.jpg"),
        ]
        let pair = StoredCapturePair(
            libraryID: 1, folderKey: "2024/07", stemKey: "a", jpegAssetID: 1, dngAssetID: 2, separated: false
        )
        let stars: [Int64: Int] = [1: 4, 2: 4, 3: 5, 4: 2, 5: 5]
        func base(_ filters: FilterCriteria) -> LibraryProjection.Base {
            LibraryProjection.base(LibraryProjection.Input(
                photos: photos, scope: .period(.month(year: 2024, month: 7)), periodIndex: PeriodIndex.build(from: photos),
                filters: filters, filterKeywordIDs: [], decisions: [1: .keep, 2: .keep, 3: .keep, 5: .keep],
                displayedNote: { id in
                    stars[id].map { .stars($0, provenance: .culling, differs: false, review: nil) }
                        ?? .unrated(provenance: .none, differs: false, review: nil)
                },
                capturePairs: [pair], sortDirection: .ascending
            ))
        }
        let both = base(FilterCriteria(decisions: [.keep], stars: .atLeast(4)))
        XCTAssertEqual(both.entries.map(\.identity), [1, 3], "5 est hors portée, 4 n'a ni décision ni étoiles")
        XCTAssertEqual(both.entries.first?.kind, .couple, "les deux membres passent : une entrée")
        XCTAssertEqual(both.resultFileCount, 3)

        let jpegOnly = base(FilterCriteria(decisions: [.keep], formats: [.jpeg]))
        XCTAssertEqual(jpegOnly.entries.map(\.identity), [1, 3])
        XCTAssertEqual(jpegOnly.entries.first?.kind, .single, "un seul membre passe : pas de couple, le membre seul")
    }

    // MARK: - CT-4 et CT-5 (modèle)

    private var host: SelectionTestHost!
    private var model: AppModel { host.model }
    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg", e = "vrac/e.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    private func decide(_ path: String, _ action: DecisionAction, expecting: PhotoDecision?) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.decide(action)
        await host.waitUntil { self.model.decisionState.decisions[id] == expecting }
    }

    private func tag(_ path: String, _ values: [String]) throws {
        let photo = try host.photo(path)
        let keywords = values.enumerated().map { RawKeyword(field: .digiKamTagsList, ord: $0, value: $1) }
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: keywords
        ), forPhoto: photo.id), .written)
    }

    func testCT4_AVersionTwoCollectionCountEqualsItsGrid() async throws {
        try await decide(a, .keep, expecting: .keep)
        try await decide(b, .keep, expecting: .keep)
        try await decide(e, .keep, expecting: .keep)
        try await decide(c, .reject, expecting: .reject)
        model.toggleDecisionFilter(.keep)
        model.toggleFormatFilter(.jpeg)
        XCTAssertEqual(shown(), [a, b, e])
        model.beginSavingCollection()
        model.setCollectionDraftName("Gardées")
        model.submitCollectionDraft()
        let summary = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(CollectionRule.encoding(of: FilterCriteria(decisions: [.keep], formats: [.jpeg]))?.version, 2)
        XCTAssertEqual(model.viewScope.activeCollectionID, summary.id)
        XCTAssertEqual(summary.photoCount, model.displayedPhotoCount)
        XCTAssertEqual(summary.photoCount, 3)

        // Une décision change : le nombre et la grille suivent ensemble.
        try await decide(d, .keep, expecting: .keep)
        await host.waitUntil { self.model.collectionLists.collections.first?.photoCount == 4 && self.model.displayedPhotoCount == 4 }
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, model.displayedPhotoCount)
    }

    func testCT5_ChipsKeepTheirOrderAndEachOneIsRemovedAlone() async throws {
        let path = ["Lieux", "Architecture"]
        try tag(a, ["Lieux/Architecture"])
        try await decide(a, .keep, expecting: .keep)
        try host.select([a])
        model.rate(PhotoRating(5))
        await host.waitUntil { self.model.notes.ratings[(try? self.host.id(self.a)) ?? -1]?.value == 5 }

        model.toggleFormatFilter(.png)
        model.toggleFormatFilter(.jpeg)
        model.setFilterSearchText("a.jpg")
        model.setKeywordCriterion(pathKey: KeywordNormalization.key(of: path), components: path)
        model.setStarFilter(.atLeast(4))
        model.toggleDecisionFilter(.maybe)
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(
            model.filterChips,
            [.decision(.keep), .decision(.maybe), .stars, .keyword, .name, .format(.jpeg), .format(.png)],
            "ordre fixe de la barre, quel que soit l'ordre des gestes"
        )
        XCTAssertEqual(shown(), [a])

        model.removeFilterChip(.format(.png))
        XCTAssertEqual(model.filterChips, [.decision(.keep), .decision(.maybe), .stars, .keyword, .name, .format(.jpeg)])
        model.removeFilterChip(.name)
        XCTAssertEqual(model.filterChips, [.decision(.keep), .decision(.maybe), .stars, .keyword, .format(.jpeg)])
        model.removeFilterChip(.keyword)
        XCTAssertEqual(model.filterChips, [.decision(.keep), .decision(.maybe), .stars, .format(.jpeg)])
        model.removeFilterChip(.stars)
        XCTAssertEqual(model.filterChips, [.decision(.keep), .decision(.maybe), .format(.jpeg)])
        model.removeFilterChip(.decision(.keep))
        XCTAssertEqual(model.filterChips, [.decision(.maybe), .format(.jpeg)])
        XCTAssertEqual(shown(), [], "aucune photo À revoir")
        model.removeFilterChip(.decision(.maybe))
        model.removeFilterChip(.format(.jpeg))
        XCTAssertEqual(model.filterChips, [])
        XCTAssertEqual(model.displayedPhotoCount, model.libraryPhotoCount)
    }
}
