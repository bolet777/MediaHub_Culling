import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, W5 : comportements des décisions et des étiquettes de choix (observation, avis, révision,
/// erreur, photos visibles) gardés pendant l'extraction de leur type.
@MainActor
final class DecisionStateCharacterizationTests: XCTestCase {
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

    func testADecisionArrivesByObservationAndADecisionFilterFollowsIt() async throws {
        let model = host.model!
        let a = try host.id("2024/03/a.jpg")
        let b = try host.id("2024/03/b.jpg")
        let revision = model.decisionState.decisionRevision
        model.toggleDecisionFilter(.keep)
        XCTAssertTrue(model.displayedPhotos.isEmpty, "aucune photo conservée")
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)

        try host.select(["2024/03/a.jpg"])
        let decided = changes { model.decide(.keep) }
        XCTAssertNil(model.decisionState.decisions[a], "jamais une copie optimiste : la décision vient de l'observation")
        XCTAssertEqual(model.decisionState.decisionRevision, revision + 1)
        XCTAssertNil(model.decisionState.decisionError)
        await host.waitUntil { model.decisionState.decisions[a] == .keep }
        XCTAssertEqual(model.decisionState.pickNotice, PickNotice(
            text: L10n.text("PickNotice.decisionCullingNEstPasEncore"),
            primary: L10n.text("PickNotice.enregistrerDansImage")
        ), "la décision n'est pas encore dans l'image")

        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(model.displayedPhotos.map(\.id), [a])
        try host.select(["2024/03/a.jpg"])
        let rejected = changes { model.decide(.reject) }
        await host.waitUntil { model.decisionState.decisions[a] == .reject }
        XCTAssertTrue(model.displayedPhotos.isEmpty, "le filtre suit la décision observée")
        XCTAssertEqual(model.decisionState.decisionRevision, revision + 2)
        model.toggleDecisionFilter(.keep)

        try host.select(["2024/03/b.jpg"])
        XCTAssertNil(model.decisionState.decisions[b])
        let unchanged = changes { model.decide(.clear) }
        XCTAssertEqual(model.decisionState.decisionRevision, revision + 3, "une décision identique compte comme écrite")
        XCTAssertNil(model.decisionState.pickNotice, "aucune décision : rien à dire")
        XCTAssertEqual([decided, rejected, unchanged], [4, 4, 2])
    }

    func testAnErrorIsShownThenClearedByTheNextDecisionAndByDismissal() async throws {
        let model = host.model!
        let path = "2024/04/d.jpg"
        let d = try host.id(path)
        try host.select([path])
        try FileManager.default.removeItem(at: host.library.url(path))
        model.rate(PhotoRating(2))
        XCTAssertNotNil(model.decisionState.decisionError)
        let dismissed = changes { model.dismissDecisionError() }
        XCTAssertNil(model.decisionState.decisionError)

        model.rate(PhotoRating(3))
        XCTAssertNotNil(model.decisionState.decisionError)
        let decided = changes { model.decide(.maybe) }
        XCTAssertNil(model.decisionState.decisionError, "la décision suivante enregistrée efface le message")
        await host.waitUntil { model.decisionState.decisions[d] == .maybe }
        XCTAssertEqual([dismissed, decided], [2, 4])
    }

    func testChangingLibraryDropsDecisionsAndTheReturnReadsThemBack() async throws {
        let model = host.model!
        let path = "vrac/e.jpg"
        let e = try host.id(path)
        try host.select([path])
        model.decide(.maybe)
        await host.waitUntil { model.decisionState.decisions[e] == .maybe }
        let library = try XCTUnwrap(model.selectedLibraryID)

        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library && model.libraryRun.activeRun == nil }
        XCTAssertNil(model.decisionState.decisions[e])
        XCTAssertNil(model.decisionState.pickNotice)
        XCTAssertNil(model.decisionState.decisionError)
        XCTAssertEqual(model.decisionState.pickSync, .idle)

        model.select(libraryID: library)
        await host.waitUntil { model.photos.count == SelectionTestHost.paths.count && model.decisionState.decisions[e] != nil }
        XCTAssertEqual(model.decisionState.decisions[e], .maybe, "la décision vient du catalogue au retour")
        XCTAssertEqual(model.decisionState.decisions.count, 1)
    }

    func testRestartingTheLibraryDropsTheNoticeBeforeTheCatalogAnswers() async throws {
        let model = host.model!
        let path = "vrac/g.jpg"
        let g = try host.id(path)
        try host.select([path])
        model.decide(.keep)
        await host.waitUntil { model.decisionState.decisions[g] == .keep && model.decisionState.pickNotice != nil }
        let library = try XCTUnwrap(model.selectedLibraryID)
        model.select(libraryID: library, restart: true)
        XCTAssertNil(model.decisionState.pickNotice, "l'avis ne survit pas à la relance")
        XCTAssertTrue(model.decisionState.decisions.isEmpty, "les décisions reviennent par l'observation")
        await host.waitUntil { model.decisionState.decisions[g] == .keep && model.libraryRun.activeRun == nil }
    }

    func testVisiblePhotosAreHandedToThePickReading() throws {
        let model = host.model!
        let ids = try ["2024/03/a.jpg", "vrac/f.jpg"].map { try host.id($0) }
        let first = changes { model.noteVisiblePhotos(ids) }
        XCTAssertEqual(model.decisionState.pickVisible.get(), ids)
        let same = changes { model.noteVisiblePhotos(ids) }
        model.noteVisiblePhotos([])
        XCTAssertEqual(model.decisionState.pickVisible.get(), [])
        XCTAssertEqual([first, same], [0, 0], "les photos visibles ne préviennent pas la fenêtre")
    }
}
