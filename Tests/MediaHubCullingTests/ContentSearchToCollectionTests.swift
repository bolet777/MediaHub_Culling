import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 079 : « Enregistrer comme collection… » depuis une recherche par contenu (US1 à US5, FR-014).
@MainActor
final class ContentSearchToCollectionTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    // MARK: Montage

    /// La recherche des tests est « faible » : le vrai classement, avec un score fixé sous le seuil
    /// (`weakScore`), pour que le bandeau masque la grille à chaque lancement. `showDespite` reproduit le clic
    /// « Afficher quand même » (décision Q1).
    private func search(_ text: String = "vue", showDespite: Bool = true) async throws {
        try await ContentSearchToCollectionTests.search(text, model: host.model, showDespite: showDespite)
    }

    /// La moitié du seuil de production (`ContentWeakMatchPolicy.absoluteBestScoreThreshold`) : verdict « faible » assuré.
    static let weakScore = Float(ContentWeakMatchPolicy.absoluteBestScoreThreshold / 2)

    static func search(_ text: String, model: AppModel, showDespite: Bool) async throws {
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model, fixedScore: weakScore)
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText(text)
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        if showDespite { model.setContentSearchShowDespiteWeakMatch() }
    }

    private var displayedIDs: [Int64] { host.model.displayedPhotos.map(\.id) }

    private func onlyManualCollection() throws -> ManualCollectionSummary {
        let all = host.model.collectionLists.manualCollections
        XCTAssertEqual(all.count, 1)
        return try XCTUnwrap(all.first)
    }

    private func members(_ collectionID: Int64) throws -> Set<Int64> {
        Set(try XCTUnwrap(host.model.catalog).photoIDs(inCollection: collectionID))
    }

    // MARK: US1

    func testSavingAllDisplayedResultsCreatesAManualCollectionWithExactlyThem() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try await search("chien sur la plage")
        let shown = displayedIDs
        try host.select([host.model.displayedPhotos[0].relativePath])
        let selectionBefore = host.model.selection

        XCTAssertTrue(host.model.canSaveContentSearchAsCollection)
        XCTAssertTrue(host.model.contentSearchStatusLineModel?.actions.contains(.saveAsCollection) == true)
        host.model.beginSavingContentSearchAsCollection()
        XCTAssertEqual(host.model.collectionDraft?.name, "chien sur la plage")
        XCTAssertEqual(host.model.collectionDraft?.contentSearchChoice, .allDisplayed, "« Tous » par défaut, même avec une sélection")
        host.model.submitCollectionDraft()

        XCTAssertNil(host.model.collectionDraft)
        let saved = try onlyManualCollection()
        XCTAssertEqual(saved.collection.name, "chien sur la plage")
        XCTAssertEqual(saved.collection.sourceQuery, "chien sur la plage")
        XCTAssertEqual(try members(saved.id), Set(shown))
        XCTAssertEqual(host.model.groupActions.groupResult?.text, GroupActionText.addResult(
            name: "chien sur la plage", total: shown.count, added: shown.count, already: 0, missing: 0
        ))
        // La vue reste sur la recherche, la collection n'est pas ouverte d'office.
        XCTAssertTrue(host.model.isContentSearchActive)
        XCTAssertNil(host.model.viewScope.activeCollectionID)
        XCTAssertEqual(displayedIDs, shown)
        XCTAssertEqual(host.model.selection, selectionBefore)
    }

    /// Une photo non analysée n'est pas affichée, donc jamais enregistrée (cas limite de la spec, CT-4).
    func testAnUnanalyzedPhotoIsNeverSaved() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try host.library.addImage("vrac/nouvelle.jpg", shade: 0.5)
        host.model.refresh()
        await host.waitUntil {
            self.host.model.photos.count == SelectionTestHost.paths.count + 1 && self.host.model.libraryRun.activeRun == nil
        }
        let newID = try host.id("vrac/nouvelle.jpg")
        try await search()
        XCTAssertTrue(host.model.canSaveContentSearchAsCollection)
        host.model.beginSavingContentSearchAsCollection()
        host.model.submitCollectionDraft()

        let saved = try onlyManualCollection()
        let savedIDs = try members(saved.id)
        XCTAssertFalse(savedIDs.contains(newID))
        XCTAssertEqual(savedIDs.count, SelectionTestHost.paths.count)
    }

    // MARK: US2

    func testSavingTheSelectionUsesTheSelectionFrozenWhenTheSheetOpened() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try await search()
        let shown = displayedIDs
        let picked = [shown[1], shown[3]]
        host.model.applySelection(SelectionState(order: picked, anchor: picked.first))

        host.model.beginSavingContentSearchAsCollection()
        // La sélection change pendant que la feuille est ouverte : la cible ne bouge pas.
        host.model.applySelection(SelectionState(order: [shown[0]], anchor: shown[0]))
        host.model.setContentSearchCollectionChoice(.selection)
        XCTAssertEqual(host.model.collectionDraft?.contentSearchChoice, .selection)
        host.model.submitCollectionDraft()

        let saved = try onlyManualCollection()
        XCTAssertEqual(try members(saved.id), Set(picked))
        XCTAssertEqual(host.model.groupActions.groupResult?.text, GroupActionText.addResult(
            name: "vue", total: 2, added: 2, already: 0, missing: 0
        ))
    }

    func testWithoutSelectionTheSelectionChoiceIsRefused() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try await search()
        host.model.applySelection(SelectionState(order: [], anchor: nil))
        host.model.beginSavingContentSearchAsCollection()
        guard case let .createFromContentSearch(_, _, all, selection) = host.model.collectionDraft?.mode else {
            return XCTFail("feuille attendue")
        }
        XCTAssertTrue(selection.isEmpty)
        XCTAssertEqual(all, displayedIDs)
        host.model.setContentSearchCollectionChoice(.selection)
        XCTAssertEqual(host.model.collectionDraft?.contentSearchChoice, .allDisplayed)
    }

    // MARK: US3

    func testDefaultNameIsTheNormalizedQueryCutToEightyCharacters() {
        XCTAssertEqual(ContentSearchCollectionPlan.defaultName(query: "  chien sur la plage \n"), "chien sur la plage")
        let long = String(repeating: "a", count: 79) + " bcd"
        let name = ContentSearchCollectionPlan.defaultName(query: long)
        XCTAssertEqual(name, String(repeating: "a", count: 79), "coupé à 80 puis espace final retiré")
        XCTAssertNoThrow(try CollectionName.validate(ContentSearchCollectionPlan.defaultName(
            query: String(repeating: "é", count: 120)
        )))
    }

    func testATakenOrEmptyNameKeepsTheSheetOpenAndWritesNothing() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try XCTUnwrap(host.model.catalog).createManualCollection(
            libraryID: try XCTUnwrap(host.model.selectedLibraryID), name: "VUE"
        )
        try await search()
        host.model.beginSavingContentSearchAsCollection()
        host.model.submitCollectionDraft()
        XCTAssertNotNil(host.model.collectionDraft)
        XCTAssertEqual(host.model.collectionDraft?.message, CollectionText.message(for: .nameTaken))

        host.model.setCollectionDraftName("   ")
        host.model.submitCollectionDraft()
        XCTAssertEqual(host.model.collectionDraft?.message, CollectionText.message(for: .emptyName))
        XCTAssertEqual(try XCTUnwrap(host.model.catalog).manualCollectionSummaries(
            inLibrary: try XCTUnwrap(host.model.selectedLibraryID)
        ).count, 1)
    }

    // MARK: US4 et garde FR-014

    func testWeakBannerBlocksOnlyWhileItHidesTheResults() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try await search(showDespite: false)
        XCTAssertEqual(host.model.contentSearchWeakMatchPresentation?.gridDimmedForWeakMatch, true)
        XCTAssertTrue(host.model.contentSearchStatusLineModel?.actions.contains(.saveAsCollection) == true, "proposé, inactif")
        XCTAssertFalse(host.model.canSaveContentSearchAsCollection)
        host.model.beginSavingContentSearchAsCollection()
        XCTAssertNil(host.model.collectionDraft)

        host.model.setContentSearchShowDespiteWeakMatch()
        XCTAssertNotNil(host.model.contentSearchWeakMatchPresentation?.bannerTitle, "le bandeau reste visible")
        XCTAssertTrue(host.model.canSaveContentSearchAsCollection, "Q1 : disponible après « Afficher quand même »")
    }

    /// Situation de CT-4b : rien d'analysé, la grille garde les photos non classées.
    func testNothingAnalyzedLeavesTheUnrankedGridUnsavable() async throws {
        try await search()
        XCTAssertEqual(displayedIDs.count, SelectionTestHost.paths.count)
        XCTAssertFalse(host.model.canSaveContentSearchAsCollection)
        host.model.beginSavingContentSearchAsCollection()
        XCTAssertNil(host.model.collectionDraft)
        XCTAssertTrue(host.model.collectionLists.manualCollections.isEmpty)
    }

    func testNoSearchMeansNoSave() {
        XCTAssertFalse(host.model.canSaveContentSearchAsCollection)
        XCTAssertNil(host.model.contentSearchStatusLineModel)
        host.model.beginSavingContentSearchAsCollection()
        XCTAssertNil(host.model.collectionDraft)
    }

    func testAvailabilityRule() {
        let result = ContentSearchState.result(
            query: ContentQuery(text: "q", truncated: false, generation: 1),
            coverage: CoverageReport(entriesInView: 3, eligible: 3, shown: 3),
            matchStrength: .clear, newlyAnalyzedSinceQuery: 0, showDespiteWeakMatch: false
        )
        func available(_ state: ContentSearchState, _ prefix: [Int64], _ shown: [Int64], dimmed: Bool = false) -> Bool {
            ContentSearchCollectionPlan.isAvailable(
                state: state, rankedPrefix: prefix, displayedEntries: shown, gridDimmedForWeakMatch: dimmed
            )
        }
        XCTAssertTrue(available(result, [1, 2, 3], [3, 1, 2]), "ordre d'affichage indifférent (tri par chemin)")
        XCTAssertFalse(available(result, [1, 2, 3], [1, 2, 3], dimmed: true))
        XCTAssertFalse(available(result, [], [1, 2, 3]), "0 éligible : repli non classé")
        XCTAssertFalse(available(result, [1, 2], [1, 2, 3]), "une entrée affichée hors classement")
        XCTAssertFalse(available(result, [1], []))
        XCTAssertFalse(available(.searching, [1], [1]))
        XCTAssertFalse(available(.refused(.nothingAnalyzedInView), [1], [1]))
    }

}

/// US1, scénario 3 : un couple DNG + JPEG enregistré donne ses deux fichiers.
@MainActor
final class ContentSearchToCollectionCoupleTests: XCTestCase {
    func testACoupleIsSavedWithBothFiles() async throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-079-\(UUID().uuidString)")
        let preferences = "culling-079-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-079-lib")
        defer {
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults.standard.removePersistentDomain(forName: preferences)
        }
        try library.addImage("IMG_1001.jpg", shade: 0.3)
        try library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        for index in 0..<3 { try library.addImage("seul-\(index).jpg", shade: 0.5 + Double(index) * 0.1) }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while !(model.photos.count == 5 && model.libraryRun.activeRun == nil && model.displayedPhotos.count == 4), Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let jpeg = try XCTUnwrap(model.photos.first { $0.relativePath == "IMG_1001.jpg" }).id
        let dng = try XCTUnwrap(model.photos.first { $0.relativePath == "IMG_1001.dng" }).id
        XCTAssertTrue(model.coupleIdentities.contains(jpeg))

        try await ContentSearchTestSupport.indexLibrary(model)
        try await ContentSearchToCollectionTests.search("plage", model: model, showDespite: true)
        XCTAssertTrue(model.browseEntries.contains { $0.identity == jpeg && $0.kind == .couple })
        XCTAssertFalse(model.displayedPhotos.contains { $0.id == dng })
        XCTAssertTrue(model.canSaveContentSearchAsCollection)

        model.beginSavingContentSearchAsCollection()
        model.submitCollectionDraft()

        let saved = try XCTUnwrap(model.collectionLists.manualCollections.first)
        let members = Set(try XCTUnwrap(model.catalog).photoIDs(inCollection: saved.id))
        XCTAssertTrue(members.isSuperset(of: [jpeg, dng]), "les deux fichiers du couple")
        XCTAssertEqual(members, Set(model.photos.map(\.id)).intersection(
            BrowsePublication.expand(model.browseEntries.map(\.identity), entries: model.browseEntries)
        ))
        XCTAssertEqual(saved.collection.sourceQuery, "plage")
    }
}
