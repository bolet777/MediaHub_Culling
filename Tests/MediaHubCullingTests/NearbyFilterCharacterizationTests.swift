import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 087, caractérisation (écrite et verte **avant** tout changement de `Sources/`).
/// CT-1 : filtre de date et recherche par contenu se combinent (classement sur la vue filtrée), dans les deux ordres.
/// CT-2 : changer de bibliothèque remet tous les filtres à zéro, sans retour.
/// CT-3 : « Appliquer » du panneau conserve ce que le brouillon ne porte pas (le nom de fichier).
/// CT-4 : chaque critère enregistrable seul permet l'enregistrement intelligent.
/// CT-5 : ordre des chips `captureDays`, `content` et `similarPhoto` après les critères de la barre.
/// CT-6 : ligne de coordonnées de 085 — couverte par `LocationLineTests` et `LocationLineLayoutTests`, inchangés.
/// CT-7 : un couple dont un seul membre passe le critère de date n'est pas une entrée.
/// Jours : a 27/07, b 28/07, c 09/08, d 10/08/2024, f 17/03/2024 ; e lue sans date ; g, h non lues.
@MainActor
final class NearbyFilterCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg"
    private let e = "vrac/e.jpg", f = "vrac/f.jpg", g = "vrac/g.jpg", h = "vrac/h.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(a, .dated(day("2024-07-27"), .original))
        try read(b, .dated(day("2024-07-28"), .original))
        try read(c, .dated(day("2024-08-09"), .original))
        try read(d, .dated(day("2024-08-10"), .original))
        try read(e, .undated)
        try read(f, .dated(day("2024-03-17"), .original))
    }

    override func tearDown() { host?.close() }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func range(_ from: String, _ to: String) -> CaptureDayRange { CaptureDayRange(day(from), day(to)) }
    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }
    private func ids(_ paths: [String]) throws -> Set<Int64> { Set(try paths.map { try host.id($0) }) }

    private func read(_ path: String, _ capture: CaptureRead, keywords: [String] = []) throws {
        let photo = try host.photo(path)
        let raw = keywords.enumerated().map { RawKeyword(field: .digiKamTagsList, ord: $0, value: $1) }
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: raw, capture: capture
        ), forPhoto: photo.id), .written)
    }

    private func applyDate(_ range: CaptureDayRange?) async {
        model.setCaptureDayFilter(range)
        await host.waitUntil { self.model.captureDayStats != nil || range == nil }
    }

    private func startContentSearch(_ text: String) async throws {
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model, fixedScore: 0.5)
        model.validateContentSearch(description: text)
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
    }

    private var rankedIDs: [Int64] { model.contentSearchController?.rankedEntries.map(\.entryIdentity) ?? [] }

    // MARK: - CT-1 Date + recherche par contenu

    func testCT1_ADateAppliedDuringAContentSearchNarrowsTheRankingWithoutChangingTheQuery() async throws {
        try await startContentSearch("la mer")
        let before = rankedIDs
        let vector = model.contentSearchController?.cachedQueryVector
        XCTAssertEqual(Set(before), try ids(SelectionTestHost.paths), "sans date : toute la vue est classée")
        XCTAssertEqual(model.displayedPhotos.map(\.id), before)

        await applyDate(range("2024-07-28", "2024-08-09"))
        let kept = try ids([b, c])
        await host.waitUntil { Set(self.rankedIDs) == kept && self.model.displayedPhotos.count == 2 }
        XCTAssertEqual(Set(rankedIDs), kept, "hors intervalle (a, d, f), sans date (e) et non lues (g, h) exclues")
        XCTAssertEqual(model.displayedPhotos.map(\.id), before.filter(kept.contains), "ordre relatif du classement gardé")
        XCTAssertEqual(model.contentSearchController?.lastCoverage?.entriesInView, model.browseEntries.count)
        XCTAssertEqual(model.contentSearchController?.cachedQueryVector, vector)
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "la mer")
        XCTAssertTrue(model.isContentSearchActive)
        XCTAssertEqual(model.filterChips, [.captureDays, .content])

        await applyDate(nil)
        await host.waitUntil { self.model.displayedPhotos.count == SelectionTestHost.paths.count }
        XCTAssertEqual(model.displayedPhotos.map(\.id), before, "date retirée : classement d'origine")
        XCTAssertEqual(model.contentSearchController?.cachedQueryVector, vector)
    }

    func testCT1_ADateSetBeforeTheContentSearchLimitsWhatIsRanked() async throws {
        await applyDate(range("2024-07-01", "2024-08-31"))
        XCTAssertEqual(shown(), [a, b, c, d])
        try await startContentSearch("la mer")
        XCTAssertEqual(Set(rankedIDs), try ids([a, b, c, d]), "seule la vue filtrée par la date est classée")
        XCTAssertEqual(Set(model.displayedPhotos.map(\.id)), try ids([a, b, c, d]))
        XCTAssertEqual(model.contentSearchController?.lastCoverage?.entriesInView, 4)
    }

    // MARK: - CT-2 Changement de bibliothèque

    func testCT2_ChangingLibraryClearsEveryFilterAndComingBackDoesNotRestoreThem() async throws {
        let first = try XCTUnwrap(model.selectedLibraryID)
        await applyDate(range("2024-07-01", "2024-08-31"))
        model.toggleDecisionFilter(.undecided)
        model.setFilterSearchText("a.jpg")
        XCTAssertEqual(model.filterChips, [.decision(.undecided), .name, .captureDays])

        await model.add(folder: host.other.root)
        await host.waitUntil { self.model.libraryList.libraries.count == 2 && self.model.libraryRun.activeRun == nil }
        if model.selectedLibraryID == first {
            let second = try XCTUnwrap(model.libraryList.libraries.first { $0.id != first }).id
            model.select(libraryID: second)
        }
        await host.waitUntil { self.model.selectedLibraryID != first && self.model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.filterBar.filters.isEmpty, "les filtres ne valent que pour la bibliothèque affichée")
        XCTAssertEqual(model.filterChips, [])
        XCTAssertNil(model.captureDayStats)

        model.select(libraryID: first)
        await host.waitUntil { self.model.selectedLibraryID == first && self.model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.filterBar.filters.isEmpty, "jamais restaurés au retour")
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)
    }

    // MARK: - CT-3 « Appliquer » garde ce que le brouillon ne porte pas

    func testCT3_ApplyingThePanelKeepsTheFileNameCriterion() async throws {
        model.setFilterSearchText("a.jpg")
        XCTAssertEqual(model.filterBar.filters.name, "a.jpg")
        model.openFilterPanel()
        model.setDraftCaptureFrom(day("2024-07-27"))
        model.applyFilterDraft()
        await host.waitUntil { self.model.captureDayStats != nil }
        XCTAssertEqual(model.filterBar.filters.name, "a.jpg", "le nom n'est pas dans le brouillon : « Appliquer » le garde")
        XCTAssertEqual(model.filterBar.filters.captureDays, CaptureDayRange(day: day("2024-07-27")))
        XCTAssertEqual(shown(), [a])
        XCTAssertEqual(model.filterChips, [.name, .captureDays])
    }

    // MARK: - CT-4 Enregistrement intelligent

    func testCT4_EachSavableCriterionAloneOffersTheSmartCollectionSave() async throws {
        let path = ["Lieux", "Mer"]
        try read(a, .dated(day("2024-07-27"), .original), keywords: ["Lieux/Mer"])
        XCTAssertFalse(model.canSaveCollection, "sans critère : rien à enregistrer")

        let gestures: [(String, () async -> Void)] = [
            ("décision", { self.model.toggleDecisionFilter(.undecided) }),
            ("étoiles", { self.model.setStarFilter(.unrated) }),
            ("mot-clé", { self.model.setKeywordCriterion(pathKey: KeywordNormalization.key(of: path), components: path) }),
            ("nom", { self.model.setFilterSearchText("a.jpg") }),
            ("format", { self.model.toggleFormatFilter(.jpeg) }),
            ("date", { await self.applyDate(self.range("2024-07-01", "2024-08-31")) }),
        ]
        for (label, gesture) in gestures {
            await gesture()
            XCTAssertNotNil(model.combinationToSave, label)
            XCTAssertTrue(model.canSaveCollection, label)
            model.clearAllFilters()
            await host.waitUntil { self.model.filterBar.filters.isEmpty }
            XCTAssertFalse(model.canSaveCollection, "\(label) retiré")
        }
    }

    func testCT4_AContentSearchBlocksTheSmartCollectionSaveWithItsHelp() async throws {
        await applyDate(range("2024-07-01", "2024-08-31"))
        XCTAssertTrue(model.canSaveCollection)
        try await startContentSearch("la mer")
        XCTAssertTrue(model.offersSmartCollectionSave, "le bouton reste présent")
        XCTAssertFalse(model.canSaveCollection, "mais inactif")
        XCTAssertEqual(model.smartCollectionSaveHelp, ContentSearchText.smartCollectionBlocked)
    }

    // MARK: - CT-5 Chips de date, de contenu et de photo semblable

    func testCT5_TheDateChipComesAfterTheFormatAndBeforeTheSearchChips() async throws {
        model.toggleFormatFilter(.jpeg)
        await applyDate(range("2024-07-01", "2024-08-31"))
        model.toggleDecisionFilter(.undecided)
        XCTAssertEqual(model.filterChips, [.decision(.undecided), .format(.jpeg), .captureDays])

        try await startContentSearch("la mer")
        XCTAssertEqual(model.filterChips, [.decision(.undecided), .format(.jpeg), .captureDays, .content])

        model.beginSimilarPhotoSearch(entryIdentity: try host.id(b))
        await host.waitUntil { self.model.isSimilarPhotoSearchActive && !self.model.isContentSearchActive }
        XCTAssertEqual(model.filterChips, [.decision(.undecided), .format(.jpeg), .captureDays, .similarPhoto])

        model.removeFilterChip(.captureDays)
        XCTAssertEqual(model.filterChips, [.decision(.undecided), .format(.jpeg), .similarPhoto], "la date se retire seule")
    }

    // MARK: - CT-7 Couple et date (projection pure)

    private func photo(_ id: Int64, _ path: String) -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: path, fileExtension: (path as NSString).pathExtension.lowercased(),
            byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
    }

    func testCT7_ACoupleWithOnlyOneMemberInTheDateRangeIsNoEntry() {
        let photos = [photo(1, "vrac/a.jpg"), photo(2, "vrac/a.dng"), photo(3, "vrac/b.jpg"), photo(4, "vrac/b.dng")]
        let pairs = [
            StoredCapturePair(libraryID: 1, folderKey: "vrac", stemKey: "a", jpegAssetID: 1, dngAssetID: 2, separated: false),
            StoredCapturePair(libraryID: 1, folderKey: "vrac", stemKey: "b", jpegAssetID: 3, dngAssetID: 4, separated: false),
        ]
        let july = day("2024-07-28")
        let days = CaptureDaySnapshot(days: [1: july, 3: july, 4: july], readWithoutDay: [2])
        let base = LibraryProjection.base(LibraryProjection.Input(
            photos: photos, scope: .library, periodIndex: PeriodIndex.build(from: photos),
            filters: FilterCriteria(captureDays: CaptureDayRange(day: july)), filterKeywordIDs: [], decisions: [:],
            displayedNote: { _ in .unrated(provenance: .none, differs: false, review: nil) },
            capturePairs: pairs, sortDirection: .ascending, captureDays: days
        ))
        XCTAssertEqual(base.entries.map(\.identity), [1, 3])
        XCTAssertEqual(base.entries.map(\.kind), [.single, .couple], "a : DNG sans date, le JPEG seul ; b : les deux passent")
        XCTAssertEqual(base.resultFileCount, 3)
        XCTAssertEqual(base.captureStats?.undated, 1)
    }
}
