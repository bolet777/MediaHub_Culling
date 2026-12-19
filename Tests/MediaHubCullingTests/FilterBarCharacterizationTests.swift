import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C12 : comportements de la barre de filtres et de son champ de recherche gardés pendant
/// l'extraction de leur type.
@MainActor
final class FilterBarCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = host.model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testEachGestureOfTheBarAndTheFieldIsPublishedAsBefore() throws {
        let model = host.model!
        var counts: [Int] = []
        counts.append(changes { model.toggleDecisionFilter(.undecided) })
        XCTAssertEqual(model.filterBar.filters.decisions, [.undecided])
        counts.append(changes { model.setFilterSearchFocused(true) })
        XCTAssertEqual(changes { model.setFilterSearchFocused(true) }, 0, "le même focus : rien")
        counts.append(changes { model.setFilterSearchText("a") })
        XCTAssertEqual(model.filterBar.filters.name, "a")
        XCTAssertEqual(changes { model.setFilterSearchText("a") }, 0, "le même texte n'est pas une saisie")
        XCTAssertEqual(changes { model.setContentSearchDraftText("ciel") }, 0, "en mode Nom, le brouillon Contenu est refusé")
        counts.append(changes { model.setFilterSearchMode(.content) })
        XCTAssertEqual(changes { model.setFilterSearchText("b") }, 0, "en mode Contenu, le texte Nom est refusé")
        counts.append(changes { model.setContentSearchDraftText("ciel") })
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "ciel")
        XCTAssertEqual(model.filterBar.filterSearchText, "a", "chaque mode garde son texte")
        counts.append(changes { model.clearActiveSearchFieldDraft() })
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "")
        XCTAssertEqual(model.filterBar.filterSearchText, "a")
        counts.append(changes { model.leaveFilterSearch() })
        XCTAssertFalse(model.filterBar.isFilterSearchFocused)
        counts.append(changes { model.clearAllFilters() })
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterBar.filterSearchText, "")
        XCTAssertEqual(model.filterBar.filterSearchMode, .content, "« Tout effacer » garde le mode")
        XCTAssertEqual(counts, [5, 1, 5, 2, 1, 1, 2, 8], "chaque geste prévient la fenêtre")
    }

    func testTheFieldModeItsDraftsAndTheCriteriaAreDroppedWithTheLibrary() async throws {
        let model = host.model!
        model.setFilterSearchText("vrac")
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("mer")
        model.setFilterSearchFocused(true)
        model.toggleFormatFilter(.jpeg)
        XCTAssertEqual(model.filterBar.filters.formats, [.jpeg])
        let library = try XCTUnwrap(model.selectedLibraryID)
        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library && model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterBar.filterSearchText, "")
        XCTAssertEqual(model.filterBar.filterSearchMode, .name)
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "")
        XCTAssertFalse(model.filterBar.isFilterSearchFocused)
        model.select(libraryID: library)
        await host.waitUntil { model.photos.count == SelectionTestHost.paths.count && model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.filterBar.filters.isEmpty, "rien n'est restauré au retour")
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)
    }
}
