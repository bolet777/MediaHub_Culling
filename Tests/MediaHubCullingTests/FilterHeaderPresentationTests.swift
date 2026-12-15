import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Slice 065 : présentation de l'en-tête de recherche, sans `AppModel`.
final class FilterHeaderPresentationTests: XCTestCase {
    private let croissant = L10n.text("AppModel.croissant")
    private let decroissant = L10n.text("AppModel.decroissant")

    // MARK: Menu « Trier »

    func testWithoutProximityTheMenuFollowsThePreference() {
        let items = SortMenuPresentation.items(proximityActive: false, sessionSort: .proximity, sortDirection: .descending)
        XCTAssertEqual(items.map(\.id), [.ascending, .descending])
        XCTAssertEqual(items.map(\.title), [croissant, decroissant])
        XCTAssertEqual(items.map(\.selected), [false, true], "une ancienne session n'a pas d'effet")
    }

    func testDuringProximityTheSessionOrderIsSelectedNotThePreference() {
        let byProximity = SortMenuPresentation.items(
            proximityActive: true, sessionSort: .proximity, sortDirection: .ascending
        )
        XCTAssertEqual(byProximity.map(\.id), [.relevance, .ascending, .descending])
        XCTAssertEqual(byProximity.first?.title, ContentSearchText.Sort.proximity)
        XCTAssertEqual(byProximity.map(\.selected), [true, false, false])

        let byPath = SortMenuPresentation.items(
            proximityActive: true, sessionSort: .pathDescending, sortDirection: .ascending
        )
        XCTAssertEqual(byPath.map(\.selected), [false, false, true])

        let none = SortMenuPresentation.items(proximityActive: true, sessionSort: nil, sortDirection: .ascending)
        XCTAssertEqual(none.map(\.selected), [false, false, false])
    }

    func testTheAccessibleValueSaysProximityOnlyWhileSortingByProximity() {
        XCTAssertEqual(
            SortMenuPresentation.accessibilityValue(proximityActive: true, sessionSort: .proximity, sortDirection: .ascending),
            ContentSearchText.Sort.proximity
        )
        XCTAssertEqual(
            SortMenuPresentation.accessibilityValue(
                proximityActive: true, sessionSort: .pathDescending, sortDirection: .ascending
            ),
            croissant,
            "trié par chemin pendant la recherche : la préférence, comme avant"
        )
        XCTAssertEqual(
            SortMenuPresentation.accessibilityValue(proximityActive: false, sessionSort: .proximity, sortDirection: .descending),
            decroissant
        )
    }

    // MARK: Textes du mode Contenu

    func testCoverageUnitDependsOnCouples() {
        XCTAssertEqual(ContentSearchHeaderText.coverageUnit(hasCouples: true), L10n.text("AppModel.coverageCaptures"))
        XCTAssertEqual(ContentSearchHeaderText.coverageUnit(hasCouples: false), L10n.text("AppModel.coveragePhotos"))
    }

    func testProgressOnlyWhileRunningWithATotal() {
        XCTAssertNil(ContentSearchHeaderText.progressSuffix(.idle))
        XCTAssertNil(ContentSearchHeaderText.progressSuffix(.running(completed: 0, total: 0)))
        XCTAssertNil(ContentSearchHeaderText.progressSuffix(.encoding(assetID: 1, completed: 2, total: 5)))
        XCTAssertEqual(
            ContentSearchHeaderText.progressSuffix(.running(completed: 3, total: 12)),
            ContentSearchText.Analysis.running(
                done: 3.formatted(.number.locale(AppLocale.formatting)),
                total: 12.formatted(.number.locale(AppLocale.formatting))
            )
        )
    }

    func testNewlyAnalyzedOfferNeedsAnActiveSearchAndAtLeastOnePhoto() {
        func result(_ count: Int) -> ContentSearchState {
            .result(
                query: ContentQuery(text: "mer", truncated: false, generation: 1),
                coverage: CoverageReport(entriesInView: 10, eligible: 10, shown: 10),
                matchStrength: .clear, newlyAnalyzedSinceQuery: count, showDespiteWeakMatch: false
            )
        }
        XCTAssertEqual(
            ContentSearchHeaderText.newlyAnalyzedLabel(isActive: true, contentSearch: result(4)),
            ContentSearchText.Header.newlyAnalyzed(4)
        )
        XCTAssertNil(ContentSearchHeaderText.newlyAnalyzedLabel(isActive: true, contentSearch: result(0)))
        XCTAssertNil(ContentSearchHeaderText.newlyAnalyzedLabel(isActive: false, contentSearch: result(4)))
        XCTAssertNil(ContentSearchHeaderText.newlyAnalyzedLabel(isActive: true, contentSearch: .searching))
    }
}
