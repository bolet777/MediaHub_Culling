import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Sens du résultat, préférence d'application, sélection par identifiant.
@MainActor
final class LibraryPresentationModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    private var paths: [String] { host.model.displayedPhotos.map(\.relativePath) }

    func testDescendingReversesTheWholeResultAndKeepsTheSelectedIdentifiers() async throws {
        XCTAssertEqual(paths, SelectionTestHost.paths)
        try host.select(["2024/03/a.jpg", "vrac/h.jpg"])
        let primary = try host.id("vrac/h.jpg")
        XCTAssertEqual(host.model.selectedPhotoID, primary)

        host.model.setSortDirection(.descending)
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))
        XCTAssertEqual(host.model.selection.ids, Set([try host.id("2024/03/a.jpg"), primary]))
        XCTAssertEqual(host.model.selectedPhotoID, primary, "la photo principale reste la même")
        let target = SelectionRules.target(host.model.selection, displayed: host.model.displayedPhotos.map(\.id))
        XCTAssertEqual(target, [primary, try host.id("2024/03/a.jpg")], "l'action groupée suit le nouvel ordre")

        let token = host.model.presentation.revealToken
        host.model.setSortDirection(.descending)
        XCTAssertEqual(host.model.presentation.revealToken, token, "le choix déjà actif ne réordonne rien")
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))
    }

    func testSearchAndFiltersAreReversedWithTheResult() {
        host.model.setFilterSearchText("c.jpg")
        XCTAssertEqual(paths, ["2024/03/c.jpg"])
        host.model.setSortDirection(.descending)
        host.model.setFilterSearchText("")
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))
        host.model.toggleFormatFilter(.png)
        XCTAssertTrue(paths.isEmpty, "un filtre qui n'accepte rien vide le résultat")
        host.model.toggleFormatFilter(.png)
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))
        host.model.setFilterSearchText("aucune-photo-de-ce-nom")
        XCTAssertTrue(paths.isEmpty)
        host.model.setDisplayMode(.list)
        XCTAssertTrue(paths.isEmpty, "un résultat vide le reste en liste")
    }

    func testManualCollectionPeriodSmartCollectionAndPersonUseTheSameReverse() async throws {
        let manual = try manualCollection(of: ["2024/03/a.jpg", "2024/03/c.jpg", "vrac/h.jpg"])
        host.model.selectManualCollection(id: manual)
        XCTAssertEqual(paths, ["2024/03/a.jpg", "2024/03/c.jpg", "vrac/h.jpg"])
        host.model.setSortDirection(.descending)
        XCTAssertEqual(paths, ["vrac/h.jpg", "2024/03/c.jpg", "2024/03/a.jpg"])

        host.model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(paths, ["2024/03/c.jpg", "2024/03/b.jpg", "2024/03/a.jpg"])

        host.model.leavePeriod()
        host.model.toggleFormatFilter(.jpeg)
        host.model.beginSavingCollection()
        host.model.setCollectionDraftName("Formats")
        host.model.submitCollectionDraft()
        let smart = try XCTUnwrap(host.model.collectionLists.collections.first { $0.collection.name == "Formats" })
        host.model.selectCollection(id: smart.id)
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))

        host.model.selectPerson(nameKey: "personne-absente", displayName: "Absente")
        XCTAssertTrue(paths.isEmpty)
        host.model.leavePerson()
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))
    }

    func testAPersonViewWithPhotosReversesKeepsTheSelectionAndLimitsGroupedActions() throws {
        let inside = ["2024/03/a.jpg", "2024/03/c.jpg", "vrac/h.jpg"]
        let outside = "2024/03/b.jpg"
        for path in inside { try tagPerson(path, "Camille") }
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let catalog = try XCTUnwrap(host.model.catalog)
        let camille = try XCTUnwrap(try catalog.people(inLibrary: libraryID).first { $0.displayName == "Camille" })

        host.model.selectPerson(nameKey: camille.nameKey, displayName: camille.displayName)
        XCTAssertEqual(paths, inside)
        XCTAssertFalse(paths.contains(outside))
        XCTAssertTrue(host.model.photos.contains { $0.relativePath == outside })

        try host.select([inside[0], inside[2]])
        let selected = host.model.selection.ids
        let primary = try host.id(inside[2])
        XCTAssertEqual(host.model.selectedPhotoID, primary)

        host.model.setDisplayMode(.list)
        XCTAssertEqual(host.model.presentation.displayMode, .list)
        XCTAssertEqual(paths, inside)
        XCTAssertEqual(host.model.selection.ids, selected)
        XCTAssertEqual(host.model.selectedPhotoID, primary)
        host.model.setDisplayMode(.thumbnails)
        XCTAssertEqual(host.model.presentation.displayMode, .thumbnails)
        XCTAssertEqual(host.model.selection.ids, selected)
        XCTAssertEqual(host.model.selectedPhotoID, primary)

        host.model.setSortDirection(.descending)
        XCTAssertEqual(paths, Array(inside.reversed()))
        XCTAssertEqual(host.model.selection.ids, selected)
        XCTAssertEqual(host.model.selectedPhotoID, primary)

        host.model.selectAllDisplayed()
        let shownIDs = Set(host.model.displayedPhotos.map(\.id))
        XCTAssertEqual(host.model.selection.ids, shownIDs)
        XCTAssertFalse(host.model.selection.ids.contains(try host.id(outside)))
        let target = SelectionRules.target(host.model.selection, displayed: host.model.displayedPhotos.map(\.id))
        XCTAssertEqual(target, try Array(inside.reversed()).map { try host.id($0) })

        host.model.decide(.keep)
        let written = try host.decisions()
        XCTAssertEqual(Set(written.map { $0[4] }), Set(inside))
        XCTAssertTrue(written.allSatisfy { $0[1] == "keep" })
        XCTAssertFalse(written.contains { $0[4] == outside })
    }

    func testThePreferenceIsGlobalAndSurvivesANewModelAndAnotherLibrary() async throws {
        host.model.setSortDirection(.descending)
        host.model.setDisplayMode(.list)
        let first = try XCTUnwrap(host.model.selectedLibraryID)
        await host.model.add(folder: host.other.root)
        await host.waitUntil { self.host.model.selectedLibraryID != first && self.host.model.photos.count == 2 }
        XCTAssertEqual(host.model.presentation.sortDirection, .descending)
        XCTAssertEqual(host.model.presentation.displayMode, .list)
        XCTAssertEqual(paths, ["z2.jpg", "z1.jpg"])
        host.model.select(libraryID: first)
        await host.waitUntil { self.host.model.photos.count == SelectionTestHost.paths.count }
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))

        await host.reopen()
        await host.waitUntil { self.host.model.photos.count == SelectionTestHost.paths.count }
        XCTAssertEqual(host.model.presentation.sortDirection, .descending)
        XCTAssertEqual(host.model.presentation.displayMode, .list)
        XCTAssertEqual(paths, Array(SelectionTestHost.paths.reversed()))
    }

    func testAnUnknownStoredPreferenceStaysUnreadUntilThePersonChooses() async throws {
        let fresh = try SelectionTestHost()
        let defaults = try XCTUnwrap(UserDefaults(suiteName: fresh.preferencesName))
        defaults.set("sideways", forKey: LibraryPresentationPreference.sortDefaultsKey)
        defaults.set("mosaic", forKey: LibraryPresentationPreference.displayDefaultsKey)
        await fresh.open()
        defer { fresh.close() }
        XCTAssertEqual(fresh.model.presentation.sortDirection, .ascending)
        XCTAssertEqual(fresh.model.presentation.displayMode, .thumbnails)
        XCTAssertEqual(defaults.string(forKey: LibraryPresentationPreference.sortDefaultsKey), "sideways")
        XCTAssertEqual(defaults.string(forKey: LibraryPresentationPreference.displayDefaultsKey), "mosaic")
        XCTAssertEqual(fresh.model.displayedPhotos.map(\.relativePath), SelectionTestHost.paths)
        fresh.model.setDisplayMode(.list)
        XCTAssertEqual(defaults.string(forKey: LibraryPresentationPreference.displayDefaultsKey), "list")
        XCTAssertEqual(defaults.string(forKey: LibraryPresentationPreference.sortDefaultsKey), "sideways")
    }

    /// Slice 096 (D7) : l'abandon du brouillon passe de l'ouverture du menu au choix d'une option, pour Trier comme
    /// pour Affichage. Le focus ne va pas à « Filtres », rien n'est écrit, le choix s'applique.
    func testChoosingASortOrDisplayOptionAbandonsTheFilterDraftWithoutFocusingTheFiltersButton() throws {
        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.keep)
        var token = host.model.filtersButtonFocusToken
        try XCTUnwrap(host.model.sortMenuChoices.first { $0.id == .descending }).action()
        XCTAssertFalse(host.model.isFilterPanelOpen)
        XCTAssertEqual(host.model.filtersButtonFocusToken, token)
        XCTAssertTrue(host.model.filterBar.filters.decisions.isEmpty, "le brouillon n'est pas appliqué")
        XCTAssertEqual(paths, SelectionTestHost.paths.reversed(), "le tri choisi s'applique")
        XCTAssertEqual(host.model.presentation.sortDirection, .descending)

        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.reject)
        token = host.model.filtersButtonFocusToken
        try XCTUnwrap(host.model.displayMenuChoices.first { $0.id == .list }).action()
        XCTAssertFalse(host.model.isFilterPanelOpen)
        XCTAssertEqual(host.model.filtersButtonFocusToken, token)
        XCTAssertTrue(host.model.filterBar.filters.decisions.isEmpty)
        XCTAssertEqual(host.model.presentation.displayMode, .list)
    }

    private func tagPerson(_ path: String, _ name: String) throws {
        let photo = try host.photo(path)
        let catalog = try XCTUnwrap(host.model.catalog)
        let person = RawPerson(schema: .iptc, ord: 0, value: name, isRegion: false)
        XCTAssertEqual(try catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [],
            people: PeopleExtraction(people: [person])
        ), forPhoto: photo.id), .written)
    }

    private func manualCollection(of names: [String]) throws -> Int64 {
        host.model.selectedPhotoID = nil
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName("Lot")
        host.model.submitCollectionDraft()
        let id = try XCTUnwrap(host.model.collectionLists.manualCollections.last?.id)
        for name in names {
            host.model.selectedPhotoID = try host.id(name)
            host.model.addSelectedPhoto(toCollection: id)
        }
        return id
    }
}
