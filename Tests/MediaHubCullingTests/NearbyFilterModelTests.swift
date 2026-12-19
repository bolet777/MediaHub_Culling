import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 087 : filtre « Photos du même lieu » dans le modèle. Positions et jours posés par `writeKeywordRead`
/// (lectures de 080 et 085), aucune passe de lecture réelle.
/// Positions plein nord de Brest : a 0, b 0,5 km, c 5 km, d 30 km, e 100 km ; f lue sans position ; g, h non lues.
/// Jours : a 27/07, b 28/07, c 09/08, d 10/08/2024, f 17/03/2024 ; e lue sans date ; g, h non lues.
@MainActor
final class NearbyFilterModelTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg"
    private let e = "vrac/e.jpg", f = "vrac/f.jpg", g = "vrac/g.jpg", h = "vrac/h.jpg"
    private let brest = GPSPosition(latitude: 48.3904, longitude: -4.4861)!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(a, .dated(day("2024-07-27"), .original), .located(north(0)))
        try read(b, .dated(day("2024-07-28"), .original), .located(north(500)))
        try read(c, .dated(day("2024-08-09"), .original), .located(north(5_000)))
        try read(d, .dated(day("2024-08-10"), .original), .located(north(30_000)))
        try read(e, .undated, .located(north(100_000)))
        try read(f, .dated(day("2024-03-17"), .original), .unlocated)
    }

    override func tearDown() { host?.close() }

    private func north(_ meters: Double) -> GPSPosition {
        let degrees = meters / NearbyArea.earthRadiusMeters * 180 / .pi
        return GPSPosition(latitude: brest.latitude + degrees, longitude: brest.longitude)!
    }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func range(_ from: String, _ to: String) -> CaptureDayRange { CaptureDayRange(day(from), day(to)) }
    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }
    private func ids(_ paths: [String]) throws -> Set<Int64> { Set(try paths.map { try host.id($0) }) }

    private func read(_ path: String, _ capture: CaptureRead, _ location: LocationRead) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: capture, location: location
        ), forPhoto: photo.id), .written)
    }

    /// Même appel que `PhotoPreview` pour la photo montrée ; attend que sa position soit lue dans le catalogue.
    private func show(_ path: String) async throws {
        let photo = try host.photo(path)
        model.preview.show(photo: photo, library: model.selectedLibrary, root: model.selectedRoot, catalog: model.catalog)
        await host.waitUntil { self.model.preview.photoID == photo.id && self.model.preview.location != nil }
    }

    /// Le geste de l'inspecteur, puis l'attente des positions.
    private func sameLocation(_ path: String, _ radius: NearbyRadius) async throws {
        try await show(path)
        model.showPhotosOfSameLocation(radius: radius)
        await host.waitUntil { self.model.locationStats != nil }
    }

    private func applyDate(_ range: CaptureDayRange?) async {
        model.setCaptureDayFilter(range)
        await host.waitUntil { self.model.captureDayStats != nil || range == nil }
    }

    private func decide(_ path: String, _ action: DecisionAction, expecting: PhotoDecision?) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.decide(action)
        await host.waitUntil { self.model.decisionState.decisions[id] == expecting }
    }

    // MARK: - US1

    func testUS1_TheGestureKeepsThePhotosWithinTheRadiusOfTheShownPhoto() async throws {
        try await sameLocation(a, .km10)
        XCTAssertEqual(shown(), [a, b, c], "0, 0,5 et 5 km ; 30 et 100 km sortent ; f, g, h sans position")
        XCTAssertEqual(model.filterBar.filters.nearby, NearbyArea(center: north(0), radius: .km10, referenceName: "a.jpg"))
        XCTAssertEqual(model.filterChips, [.nearby])
        XCTAssertEqual(FilterBarText.chipTitle(.nearby, filters: model.filterBar.filters), "À 10 km de a.jpg")

        model.setNearbyRadius(.km1)
        XCTAssertEqual(shown(), [a, b])
        model.setNearbyRadius(.km50)
        XCTAssertEqual(shown(), [a, b, c, d])
    }

    func testUS1_TheLocationCombinesWithTheOtherCriteriaAndActsInsideTheScope() async throws {
        try await decide(b, .keep, expecting: .keep)
        try await decide(d, .keep, expecting: .keep)
        try await decide(e, .keep, expecting: .keep)
        try await sameLocation(a, .km50)
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [b, d], "ET avec la décision ; e (100 km) sort")
        await applyDate(range("2024-08-01", "2024-08-31"))
        XCTAssertEqual(shown(), [d], "ET avec la date")
        XCTAssertEqual(model.filterChips, [.decision(.keep), .captureDays, .nearby], "le lieu vient après la date")

        model.removeFilterChip(.captureDays)
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(shown(), [b], "le dossier 2024/03 puis les filtres : d (2024/04) sort")
    }

    // MARK: - US2

    func testUS2_AnotherPhotoReplacesTheCenterAndOnlyThatCriterion() async throws {
        model.toggleFormatFilter(.jpeg)
        try await sameLocation(a, .km10)
        try await sameLocation(d, .km10)
        XCTAssertEqual(model.filterBar.filters.nearby?.referenceName, "d.jpg")
        XCTAssertEqual(model.filterBar.filters.nearby?.center, north(30_000))
        XCTAssertEqual(model.filterBar.filters.formats, [.jpeg], "les autres critères restent")
        XCTAssertEqual(shown(), [d], "c est à 25 km de d")
        XCTAssertEqual(model.filterChips, [.format(.jpeg), .nearby], "un seul critère de lieu")
    }

    func testUS2_NoGestureWithoutAPosition() async throws {
        let photo = try host.photo(f)
        model.preview.show(photo: photo, library: model.selectedLibrary, root: model.selectedRoot, catalog: model.catalog)
        await host.waitUntil { self.model.preview.photoID == photo.id && self.model.preview.location == .unlocated }
        XCTAssertNil(PreviewLocationLine(model.preview.location), "pas de ligne, donc pas de menu")
        model.showPhotosOfSameLocation(radius: .km10)
        XCTAssertNil(model.filterBar.filters.nearby)
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)
    }

    func testUS2_TheCenterIsFrozenWhenThePhotoPositionChanges() async throws {
        try await sameLocation(a, .km1)
        try read(a, .dated(day("2024-07-27"), .original), .located(north(30_000)))
        await host.waitUntil { self.shown() == [self.b] }
        XCTAssertEqual(model.filterBar.filters.nearby?.center, north(0), "le centre ne suit pas la photo")
        XCTAssertEqual(shown(), [b], "a a bougé à 30 km : elle sort, le centre reste")
    }

    // MARK: - US3 et T-Count

    func testUS3_PhotosWithoutPositionAreExcludedAndCountedBeforeTheLocationCriterion() async throws {
        XCTAssertNil(model.nearbyExclusionText, "sans critère : aucun message")
        try await sameLocation(a, .km50)
        XCTAssertEqual(model.locationStats, LocationStats(unlocated: 3, unread: 2), "f (sans position), g et h (non lues)")
        XCTAssertEqual(model.nearbyExclusionText, "3 photos sans position GPS, exclues (dont 2 pas encore lues)")

        model.setFilterSearchText("f.jpg")
        XCTAssertEqual(shown(), [])
        XCTAssertEqual(model.locationStats, LocationStats(unlocated: 1, unread: 0), "seule f reste avant le lieu")
        XCTAssertEqual(model.nearbyExclusionText, "1 photo sans position GPS, exclue")
        model.setFilterSearchText("")

        // La lecture avance : le nombre baisse sans geste.
        try read(g, .undated, .located(north(2_000)))
        await host.waitUntil { self.model.locationStats?.unread == 1 }
        XCTAssertTrue(shown().contains(g))
        try read(h, .undated, .unlocated)
        await host.waitUntil { self.model.locationStats?.unread == 0 }
        XCTAssertEqual(model.nearbyExclusionText, "2 photos sans position GPS, exclues")
    }

    func testUS3_NoMessageWhenEveryPhotoOfTheViewHasAPosition() async throws {
        model.selectPeriod(.month(year: 2024, month: 3))
        try await sameLocation(a, .km10)
        XCTAssertEqual(model.locationStats?.unlocated, 0)
        XCTAssertNil(model.nearbyExclusionText)
    }

    func testTCount_EachNumberIsCountedBeforeItsOwnCriterionWithTheOtherApplied() async throws {
        await applyDate(range("2024-07-28", "2024-08-31"))
        XCTAssertEqual(model.captureDayStats?.undated, 3, "date seule : e (sans date), g et h (non lues)")
        try await sameLocation(a, .km50)
        XCTAssertEqual(shown(), [b, c, d])
        XCTAssertEqual(model.captureDayStats?.undated, 0, "avant la date, le lieu est appliqué : e, g, h n'y sont plus")
        XCTAssertEqual(model.locationStats?.unlocated, 0, "avant le lieu, la date est appliquée : f, g, h n'y sont plus")

        await applyDate(nil)
        XCTAssertEqual(model.locationStats, LocationStats(unlocated: 3, unread: 2), "lieu seul : f, g, h")
    }

    // MARK: - US4 : retirer, « Appliquer », changement de bibliothèque

    func testUS4_TheChipRemovesOnlyTheLocation() async throws {
        model.toggleFormatFilter(.jpeg)
        try await sameLocation(a, .km1)
        model.removeFilterChip(.nearby)
        XCTAssertNil(model.filterBar.filters.nearby)
        XCTAssertEqual(model.filterChips, [.format(.jpeg)])
        XCTAssertEqual(model.displayedPhotos.count, SelectionTestHost.paths.count)
    }

    func testUS4_ApplyingThePanelKeepsTheLocation() async throws {
        try await sameLocation(a, .km50)
        model.openFilterPanel()
        model.setDraftCaptureFrom(day("2024-07-28"))
        model.applyFilterDraft()
        await host.waitUntil { self.model.captureDayStats != nil }
        XCTAssertEqual(model.filterBar.filters.nearby?.radius, .km50, "le brouillon ne porte pas le lieu : « Appliquer » le garde")
        XCTAssertEqual(shown(), [b])
    }

    func testUS4_ChangingLibraryClearsTheLocationAndStopsTheObservation() async throws {
        let first = try XCTUnwrap(model.selectedLibraryID)
        try await sameLocation(a, .km10)
        XCTAssertTrue(model.isObservingLocations)
        await model.add(folder: host.other.root)
        await host.waitUntil { self.model.libraryList.libraries.count == 2 && self.model.libraryRun.activeRun == nil }
        if model.selectedLibraryID == first {
            model.select(libraryID: try XCTUnwrap(model.libraryList.libraries.first { $0.id != first }).id)
        }
        await host.waitUntil { self.model.selectedLibraryID != first && self.model.libraryRun.activeRun == nil }
        XCTAssertNil(model.filterBar.filters.nearby)
        XCTAssertFalse(model.isObservingLocations)
        XCTAssertNil(model.locationStats)
        model.select(libraryID: first)
        await host.waitUntil { self.model.selectedLibraryID == first && self.model.libraryRun.activeRun == nil }
        XCTAssertNil(model.filterBar.filters.nearby, "jamais restauré au retour")
    }

    // MARK: - US5 et T-Combo : recherche par contenu

    private func startContentSearch(_ text: String) async throws {
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model, fixedScore: 0.5)
        model.validateContentSearch(description: text)
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
    }

    private var rankedIDs: [Int64] { model.contentSearchController?.rankedEntries.map(\.entryIdentity) ?? [] }

    func testUS5_TheContentSearchRanksTheViewFilteredByTheLocation() async throws {
        try await startContentSearch("la mer")
        let before = rankedIDs
        let vector = model.contentSearchController?.cachedQueryVector
        try await sameLocation(a, .km10)
        let kept = try ids([a, b, c])
        await host.waitUntil { Set(self.rankedIDs) == kept && self.model.displayedPhotos.count == 3 }
        XCTAssertEqual(Set(rankedIDs), kept)
        XCTAssertEqual(model.displayedPhotos.map(\.id), before.filter(kept.contains), "ordre relatif gardé")
        XCTAssertEqual(model.contentSearchController?.lastCoverage?.entriesInView, model.browseEntries.count)
        XCTAssertEqual(model.contentSearchController?.cachedQueryVector, vector)
        XCTAssertEqual(model.filterChips, [.nearby, .content])

        model.removeFilterChip(.nearby)
        await host.waitUntil { self.model.displayedPhotos.count == SelectionTestHost.paths.count }
        XCTAssertEqual(model.displayedPhotos.map(\.id), before, "lieu retiré : classement d'origine")
    }

    func testTCombo_ALocationSetBeforeTheContentSearchLimitsWhatIsRanked() async throws {
        try await sameLocation(a, .km1)
        try await startContentSearch("la mer")
        XCTAssertEqual(Set(rankedIDs), try ids([a, b]))
        XCTAssertEqual(model.contentSearchController?.lastCoverage?.entriesInView, 2)
    }

    // MARK: - US6 : pas de collection intelligente

    func testUS6_TheSmartCollectionSaveIsShownButInactiveWithItsExplanation() async throws {
        model.toggleDecisionFilter(.undecided)
        XCTAssertTrue(model.canSaveCollection)
        try await sameLocation(a, .km10)
        XCTAssertTrue(model.offersSmartCollectionSave, "bouton présent (Q5)")
        XCTAssertFalse(model.canSaveCollection, "mais inactif")
        XCTAssertNil(model.combinationToSave)
        XCTAssertEqual(model.smartCollectionSaveHelp, "Le filtre de lieu ne s'enregistre pas dans une collection intelligente.")
        model.requestSavingSmartCollection()
        model.beginSavingCollection()
        XCTAssertNil(model.collectionDraft, "aucune feuille, aucune collection")
        XCTAssertTrue(model.collectionLists.collections.isEmpty)

        model.removeFilterChip(.nearby)
        XCTAssertTrue(model.canSaveCollection, "lieu retiré : la décision s'enregistre comme avant")
        XCTAssertEqual(model.smartCollectionSaveHelp, CollectionText.createHelp)
    }

    func testUS6_ALocationAloneAlsoShowsTheInactiveButton() async throws {
        try await sameLocation(a, .km10)
        XCTAssertTrue(model.offersSmartCollectionSave)
        XCTAssertFalse(model.canSaveCollection)
    }

    func testUS6_TheContentSearchResultCanStillBeSavedAsAManualCollection() async throws {
        try await sameLocation(a, .km10)
        try await startContentSearch("la mer")
        XCTAssertTrue(model.canSaveContentSearchAsCollection, "079 : ce que la grille montre")
    }

    // MARK: - T-Observation

    func testTObservation_PositionsAreObservedOnlyWhileALocationIsSet() async throws {
        XCTAssertFalse(model.isObservingLocations, "aucune observation au départ")
        model.toggleDecisionFilter(.keep)
        await applyDate(range("2024-07-01", "2024-08-31"))
        XCTAssertFalse(model.isObservingLocations, "d'autres critères : rien")
        try await sameLocation(a, .km10)
        XCTAssertTrue(model.isObservingLocations)
        model.removeFilterChip(.nearby)
        XCTAssertFalse(model.isObservingLocations, "critère retiré : arrêt")
        XCTAssertNil(model.locationStats)
        try await sameLocation(a, .km10)
        model.clearAllFilters()
        XCTAssertFalse(model.isObservingLocations, "« Tout effacer » : arrêt")
    }

    // MARK: - Langue

    func testTheTextsFollowTheAppLanguage() throws {
        let area = NearbyArea(center: brest, radius: .km10, referenceName: "IMG_4821.jpg")
        XCTAssertEqual(NearbyFilterText.chipTitle(area), "À 10 km de IMG_4821.jpg")
        XCTAssertEqual(NearbyFilterText.menuTitle, "Photos du même lieu")
        XCTAssertEqual(NearbyFilterText.chipHelp(area, exclusion: nil), "À 10 km de IMG_4821.jpg — centre : 48,39040° N, 4,48610° O")
        AppLanguage.apply(.en)
        defer { AppLocale.useFrenchForTests() }
        XCTAssertEqual(NearbyFilterText.chipTitle(area), "Within 10 km of IMG_4821.jpg")
        XCTAssertEqual(NearbyFilterText.radius(.km50), "50 km", "le kilomètre en anglais aussi")
        XCTAssertEqual(NearbyFilterText.menuTitle, "Photos from the same place")
        XCTAssertEqual(NearbyFilterText.exclusion(unlocated: 1, unread: 0), "1 photo without a GPS location, excluded")
        XCTAssertEqual(
            NearbyFilterText.exclusion(unlocated: 1_200, unread: 3),
            "1,200 photos without a GPS location, excluded (including 3 not read yet)"
        )
        XCTAssertEqual(NearbyFilterText.smartCollectionBlocked, "The location filter can't be saved in a smart collection.")
    }
}
