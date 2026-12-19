import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C14 : comportements de la portée de la vue (vue exclusive, slice 007) gardés pendant
/// l'extraction de son type.
@MainActor
final class ViewScopeCharacterizationTests: XCTestCase {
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

    func testAPeriodAndANoteViewReplaceEachOtherAndEachChangeIsPublishedAsBefore() throws {
        let model = host.model!
        let march = PeriodSelection.month(year: 2024, month: 3)
        let entered = changes { model.selectPeriod(march) }
        XCTAssertEqual(model.viewScope.activePeriod, march)
        XCTAssertEqual(model.displayedPhotos.map(\.relativePath), ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        XCTAssertEqual(changes { model.selectPeriod(march) }, 0, "la même période : aucun effet")

        let replaced = changes { model.applyNoteFilter(.unrated) }
        XCTAssertNil(model.viewScope.activePeriod, "la vue des notes remplace la période")
        XCTAssertEqual(model.viewScope.activeNoteFilter, .unrated)
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)

        let left = changes { model.clearNoteFilter() }
        XCTAssertNil(model.viewScope.activeNoteFilter)
        XCTAssertEqual(changes { model.clearNoteFilter() }, 0, "sans vue des notes, rien à quitter")
        XCTAssertEqual([entered, replaced, left], [15, 13, 12], "chaque changement de vue prévient la fenêtre")
    }

    func testChangingLibraryClearsThePeriodAndNothingIsRestoredOnReturn() async throws {
        let model = host.model!
        model.selectPeriod(.outside)
        XCTAssertEqual(model.viewScope.activePeriod, .outside)
        XCTAssertEqual(model.displayedPhotos.map(\.relativePath), ["vrac/e.jpg", "vrac/f.jpg", "vrac/g.jpg", "vrac/h.jpg"])
        let library = try XCTUnwrap(model.selectedLibraryID)
        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library && model.libraryRun.activeRun == nil }
        XCTAssertNil(model.viewScope.activePeriod)
        XCTAssertNil(model.viewScope.activeNoteFilter)
        model.select(libraryID: library)
        await host.waitUntil { model.photos.count == SelectionTestHost.paths.count && model.libraryRun.activeRun == nil }
        XCTAssertNil(model.viewScope.activePeriod, "la période n'est pas restaurée")
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)
    }
}
