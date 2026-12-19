import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import Darwin
@testable import MediaHubCulling
import XCTest

/// Slice 008, correction après la livraison 2, vue du **modèle réel** sur dossier, catalogue et préférences
/// temporaires : (1) « Oublier » (005) ne retire jamais l'appartenance d'une photo mise à part, même quand un
/// écran de confirmation de rapprochement est déjà ouvert ; (2) chaque liste (historique, mises à part,
/// propositions, candidats, recherche) dit combien d'entrées elle montre sur combien, et « Afficher davantage »
/// atteint toutes les autres. Les tailles de page sont réduites à 2 ici pour franchir les limites avec peu de
/// fichiers ; les tailles réelles sont franchies dans `RelocationLimitsCatalogTests`. Aucune touche système.
private struct KnownVolumeFolderAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant {
        let path = PathNormalization.canonicalPath(of: url)
        let volume = try? url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
        return BookmarkGrant(bookmark: Data(path.utf8), volumeUUID: volume, canonicalPath: path, name: url.lastPathComponent)
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }
}

@MainActor
final class RelocationLimitsModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var relocation: RelocationModel { model.relocationModel! }

    private var catalogFile: URL { support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName) }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-limits-model-\(UUID().uuidString)")
        preferencesName = "culling-test-limits-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-limits-model")
        for index in 0 ..< 12 {
            try library.addImage("p/img\(String(format: "%02d", index)).jpg", shade: Double(index) / 20)
        }
    }

    override func tearDown() async throws {
        model?.shutDown()
        model = nil
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Aides

    /// Attente **bornée** : si la condition n'est pas vraie au bout du délai, le test **échoue explicitement**
    /// (au lieu de continuer et d'échouer plus loin, sans cause lisible).
    @discardableResult
    private func waitUntil(
        _ condition: @MainActor () -> Bool, timeout: TimeInterval = 15,
        file: StaticString = #filePath, line: UInt = #line
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        guard condition() else {
            XCTFail("Délai de \(Int(timeout)) s dépassé : la condition attendue n'est jamais devenue vraie", file: file, line: line)
            return false
        }
        return true
    }

    private func ready(requireApfs: Bool = true) async throws -> AppModel {
        let made = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: KnownVolumeFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { KeywordIndexer(catalog: $0) }, chooseFolder: { nil }
        )
        model = made
        await made.start()?.value
        await made.add(folder: library.root)
        await waitUntil { made.photos.count == 12 && made.libraryRun.activeRun == nil }
        await waitUntil { made.libraryRun.keywordIndexing == .idle && made.libraryRun.discovery == .idle }
        if requireApfs {
            try XCTSkipUnless(
                made.libraryList.libraries.first?.volumeUUID != nil && SystemFileObserver().rootIdentity(of: library.root).fsKind == .apfs,
                "volume non identifié ou hors APFS sur cette machine : rapprochement non pris en charge ici"
            )
        }
        return made
    }

    private func refreshAndWait(_ model: AppModel) async {
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
    }

    private func photoID(_ path: String) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    @discardableResult
    private func decide(_ path: String, _ decision: PhotoDecision) async throws -> Int64 {
        let id = try photoID(path)
        model.selectedPhotoID = id
        switch decision {
        case .keep: model.decide(.keep)
        case .maybe: model.decide(.maybe)
        case .reject: model.decide(.reject)
        }
        await waitUntil { self.model.decisionState.decisions[id] == decision }
        return id
    }

    private func copyKeepingDate(_ from: String, to: String) throws {
        try FileManager.default.createDirectory(at: library.url(to).deletingLastPathComponent(), withIntermediateDirectories: true)
        guard copyfile(library.url(from).path, library.url(to).path, nil, copyfile_flags_t(COPYFILE_ALL)) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    private func createManual(_ name: String) -> Int64? {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName(name)
        model.submitCollectionDraft()
        return model.collectionLists.manualCollections.first { $0.collection.name == name }?.id
    }

    private func summary(_ id: Int64) -> ManualCollectionSummary? { model.collectionLists.manualCollections.first { $0.id == id } }

    private func memberRows() throws -> [[String]] {
        try TestCatalog.rawQuery("SELECT * FROM cull_member ORDER BY 1, 2", at: catalogFile)
    }

    private func smallPages(_ size: Int = 2) {
        relocation.relocationPageSizes = RelocationPageSizes(
            entries: size, setAside: size, proposalGroups: size, candidates: size, search: size
        )
    }

    // MARK: - « Oublier » et les photos en attente de rapprochement

    func testForgettingIsUnavailableForAPhotoSetAsideAndNothingIsRemovedSilently() async throws {
        let model = try await ready(requireApfs: false)
        let collection = try XCTUnwrap(createManual("À imprimer"))
        let id = try await decide("p/img03.jpg", .keep)
        model.selectedPhotoID = id
        model.addSelectedPhoto(toCollection: collection)
        await waitUntil { self.summary(collection)?.presentCount == 1 }
        try FileManager.default.removeItem(at: library.url("p/img03.jpg"))
        await refreshAndWait(model)
        await waitUntil { self.summary(collection)?.awaitingRelocationCount == 1 }

        let held = try XCTUnwrap(summary(collection))
        XCTAssertEqual(held.missingCount, 1)
        XCTAssertEqual(held.awaitingRelocationCount, 1)
        XCTAssertEqual(held.forgettableCount, 0)
        XCTAssertEqual(relocation.relocationOverview.setAside.first?.membershipCount, 1, "la collection est à restituer")

        model.selectManualCollection(id: collection)
        let before = try memberRows()
        model.requestForgetMissingMembers()
        XCTAssertNil(model.pendingMissingForgetID, "aucune confirmation d'oubli ne s'ouvre")
        model.confirmForgetMissingMembers()
        XCTAssertEqual(try memberRows(), before, "l'appartenance n'est pas retirée")
        XCTAssertEqual(summary(collection)?.awaitingRelocationCount, 1)

        // L'explication dit pourquoi, et où aller.
        let reason = try XCTUnwrap(ManualCollectionText.awaitingRelocationNotice(awaiting: 1, forgettable: 0))
        XCTAssertTrue(reason.contains("« Oublier » est indisponible"))
        XCTAssertTrue(reason.contains("Rapprochements"))
        XCTAssertTrue(reason.contains("attend un rapprochement"))
        XCTAssertNil(ManualCollectionText.awaitingRelocationNotice(awaiting: 0, forgettable: 3), "rien à expliquer sans photo en attente")
        let partial = try XCTUnwrap(ManualCollectionText.awaitingRelocationNotice(awaiting: 2, forgettable: 1))
        XCTAssertTrue(partial.contains("ne retire que l'autre"))
        XCTAssertTrue(ManualCollectionText.forgetMessage(awaitingRelocation: 2).contains("2 photos en attente de rapprochement ne sont pas concernées"))
        XCTAssertEqual(ManualCollectionText.forgetMessage(awaitingRelocation: 0), ManualCollectionText.forgetMessage)
    }

    func testForgettingStaysAvailableForOldMissingMembersAndSparesTheOnesWaitingEvenWithAConfirmationOpen() async throws {
        let model = try await ready()
        let collection = try XCTUnwrap(createManual("À imprimer"))
        let id = try await decide("p/img03.jpg", .keep)
        model.selectedPhotoID = id
        model.addSelectedPhoto(toCollection: collection)
        await waitUntil { self.summary(collection)?.presentCount == 1 }
        // Un ancien introuvable, sans départ (antérieur à la 008).
        try TestCatalog.rawExecute("""
            INSERT INTO cull_member (collection_id, asset_id, added_at, rel_path)
            VALUES (\(collection), 900001, 1, 'Lieux/ancien.jpg')
            """, at: catalogFile)
        model.select(libraryID: try XCTUnwrap(model.selectedLibraryID), restart: true)
        await waitUntil { self.summary(collection)?.missingCount == 1 && self.model.libraryRun.activeRun == nil }

        try copyKeepingDate("p/img03.jpg", to: "p/copy03.jpg")
        try FileManager.default.removeItem(at: library.url("p/img03.jpg"))
        await refreshAndWait(model)
        await waitUntil { !self.relocation.relocationProposals.isEmpty && self.summary(collection)?.missingCount == 2 }
        let mixed = try XCTUnwrap(summary(collection))
        XCTAssertEqual(mixed.awaitingRelocationCount, 1)
        XCTAssertEqual(mixed.forgettableCount, 1)

        // Un écran de confirmation de rapprochement est ouvert.
        relocation.showRelocations()
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let candidate = try XCTUnwrap(group.proposals.first).candidate.photoID
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: candidate)
        let draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertEqual(draft.preview.mergedCollectionNames, ["À imprimer"])

        // « Oublier » ne porte que sur l'ancien introuvable ; la confirmation ouverte n'en est pas affectée.
        model.selectManualCollection(id: collection)
        model.requestForgetMissingMembers()
        XCTAssertEqual(model.pendingMissingForgetID, collection, "l'ancien introuvable reste oubliable")
        model.confirmForgetMissingMembers()
        await waitUntil { self.summary(collection)?.missingCount == 1 }
        XCTAssertEqual(summary(collection)?.missing.map(\.assetID), [id], "la photo en attente garde son appartenance")
        XCTAssertEqual(relocation.relocationDraft, draft, "l'écran de confirmation ouvert n'a pas changé")
        XCTAssertNil(relocation.relocationDraft?.refusal)

        // La confirmation restitue la collection au fichier retrouvé.
        relocation.confirmRelocationDraft()
        XCTAssertNil(relocation.relocationDraft, "rattaché")
        await waitUntil { self.summary(collection)?.presentCount == 1 && self.summary(collection)?.missingCount == 0 }
        XCTAssertEqual(summary(collection)?.presentCount, 1)
        XCTAssertEqual(summary(collection)?.missingCount, 0)
        XCTAssertEqual(relocation.relocationOverview.entries.count, 1)
    }

    // MARK: - Listes tronquées

    func testEveryListSaysHowManyAreShownAndMoreButtonsReachAllTheOthers() async throws {
        let model = try await ready()
        var departed: [String: Int64] = [:]
        for index in 0 ..< 10 {
            let path = "p/img\(String(format: "%02d", index)).jpg"
            departed[path] = try await decide(path, .keep)
        }
        // 5 photos supprimées sans rien d'autre ; 5 copiées (même date) puis supprimées : 5 propositions.
        for index in 0 ..< 5 { try FileManager.default.removeItem(at: library.url("p/img\(String(format: "%02d", index)).jpg")) }
        for index in 5 ..< 10 {
            let path = "p/img\(String(format: "%02d", index)).jpg"
            try copyKeepingDate(path, to: "p/copy\(String(format: "%02d", index)).jpg")
            try FileManager.default.removeItem(at: library.url(path))
        }
        await refreshAndWait(model)
        smallPages(2)
        relocation.showRelocations()
        await waitUntil { self.relocation.relocationProposalTotal == 5 && self.relocation.relocationOverview.setAsideTotal == 10 }
        XCTAssertEqual(relocation.relocationProposalTotal, 5)
        XCTAssertEqual(relocation.relocationOverview.setAsideTotal, 10)

        // Page 1 : deux propositions sur cinq, jamais un total plafonné.
        await waitUntil { self.relocation.relocationProposals.count == 2 && self.relocation.relocationProposedIDs.count == 5 }
        XCTAssertEqual(relocation.relocationProposals.count, 2)
        XCTAssertEqual(relocation.relocationProposedIDs.count, 5, "les cinq sont connues, même si deux seulement sont chargées")
        XCTAssertEqual(RelocationText.proposalNotice(count: relocation.relocationProposalTotal), RelocationText.proposalNotice(count: 5))
        XCTAssertEqual(RelocationText.sidebarCount(relocation.relocationOverview), "10", "exact, pas la taille de la page")
        XCTAssertTrue(RelocationText.sidebarLabel(relocation.relocationOverview).contains("10 mises à part"))
        XCTAssertEqual(
            RelocationText.partialLine(shown: 2, total: 5, page: .proposals),
            "2 photos à rapprocher affichées sur 5."
        )
        // Une photo qui a une proposition non chargée n'est JAMAIS présentée comme « sans proposition ».
        XCTAssertTrue(Set(relocation.relocationOthers.map(\.id)).isDisjoint(with: relocation.relocationProposedIDs))
        XCTAssertEqual(relocation.relocationOthersTotal, 5)
        XCTAssertGreaterThanOrEqual(relocation.relocationOthers.count, 2)

        // « Afficher davantage » (propositions) jusqu'au bout : toutes sont atteintes.
        var guardCount = 0
        while relocation.relocationProposals.count < relocation.relocationProposalTotal, guardCount < 10 {
            let before = relocation.relocationProposals.count
            relocation.showMoreRelocationProposals()
            guard await waitUntil({ self.relocation.relocationProposals.count > before }, timeout: 5) else { break }
            guardCount += 1
        }
        XCTAssertEqual(relocation.relocationProposals.count, 5)
        XCTAssertEqual(Set(relocation.relocationProposals.map(\.departure.id)), relocation.relocationProposedIDs)

        // « Afficher davantage » (mises à part sans proposition) jusqu'au bout.
        guardCount = 0
        while relocation.relocationOthers.count < relocation.relocationOthersTotal, guardCount < 10 {
            let before = relocation.relocationOthers.count
            relocation.showMoreRelocationSetAside()
            guard await waitUntil({ self.relocation.relocationOthers.count > before }, timeout: 5) else { break }
            guardCount += 1
        }
        let plain = (0 ..< 5).compactMap { departed["p/img\(String(format: "%02d", $0)).jpg"] }
        XCTAssertEqual(Set(relocation.relocationOthers.map(\.photoID)), Set(plain), "aucune photo n'est restée inaccessible")
        XCTAssertEqual(relocation.relocationOthers.count, 5)
        relocation.showMoreRelocationSetAside()
        XCTAssertEqual(relocation.relocationOthers.count, 5, "rien à charger de plus")

        // Historique : trois rapprochements confirmés, deux affichés, le compteur dit trois.
        for group in Array(relocation.relocationProposals.prefix(3)) {
            let candidate = try XCTUnwrap(group.proposals.first).candidate.photoID
            relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: candidate)
            relocation.confirmRelocationDraft()
            await waitUntil { self.relocation.relocationDraft == nil }
        }
        await waitUntil { self.relocation.relocationOverview.historyTotal == 3 && self.relocation.relocationOverview.entries.count == 2 }
        let overview = relocation.relocationOverview
        XCTAssertEqual(overview.entries.count, 2)
        XCTAssertEqual(overview.historyTotal, 3)
        XCTAssertEqual(overview.appliedCount, 3, "le compteur des retrouvées est le total, pas la page")
        XCTAssertTrue(overview.hasMoreEntries)
        XCTAssertEqual(RelocationText.sidebarCount(overview), "10", "3 retrouvées + 7 mises à part")
        relocation.showMoreRelocationEntries()
        await waitUntil { self.relocation.relocationOverview.entries.count == 3 }
        XCTAssertEqual(relocation.relocationOverview.entries.count, 3)
        XCTAssertFalse(relocation.relocationOverview.hasMoreEntries)

        // Rouvrir la feuille repart de la première page.
        relocation.closeRelocations()
        relocation.showRelocations()
        XCTAssertEqual(
            [relocation.relocationShownEntries, relocation.relocationShownOthers, relocation.relocationShownProposals],
            [2, 2, 2]
        )
    }

    func testTheCandidatesOfOnePhotoAreShownByPageAndAllReachable() async throws {
        let model = try await ready()
        try await decide("p/img03.jpg", .keep)
        for name in ["a", "b", "c"] { try copyKeepingDate("p/img03.jpg", to: "p/copy03\(name).jpg") }
        try FileManager.default.removeItem(at: library.url("p/img03.jpg"))
        await refreshAndWait(model)
        smallPages(2)
        relocation.showRelocations()
        await waitUntil { self.relocation.relocationProposals.first?.proposals.count == 2 }
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        XCTAssertEqual(group.proposals.count, 2)
        XCTAssertEqual(group.hiddenProposals, 1)
        XCTAssertTrue(RelocationText.hiddenProposals(1).contains("n'est pas montré"))

        relocation.showMoreRelocationCandidates(departureID: group.departure.id)
        await waitUntil { self.relocation.relocationProposals.first?.proposals.count == 3 }
        let all = try XCTUnwrap(relocation.relocationProposals.first)
        XCTAssertEqual(all.hiddenProposals, 0)
        XCTAssertEqual(Set(all.proposals.map(\.candidate.path)), ["p/copy03a.jpg", "p/copy03b.jpg", "p/copy03c.jpg"])
    }

    func testTheSearchShowsAPageSaysTheTotalAndShowsMoreOfTheSameQuery() async throws {
        let model = try await ready(requireApfs: false)
        try await decide("p/img03.jpg", .keep)
        try FileManager.default.removeItem(at: library.url("p/img03.jpg"))
        await refreshAndWait(model)
        smallPages(5)
        relocation.showRelocations()
        await waitUntil { self.relocation.relocationOverview.setAsideTotal == 1 }
        let departure = try XCTUnwrap(relocation.relocationOverview.setAside.first)
        relocation.beginRelocationSearch(departureID: departure.id)
        XCTAssertEqual(relocation.relocationSearch?.departurePath, "p/img03.jpg")

        relocation.updateRelocationSearch("img")
        var search = try XCTUnwrap(relocation.relocationSearch)
        XCTAssertEqual(search.total, 11, "12 photos moins celle qui est partie")
        XCTAssertEqual(search.results.count, 5)
        XCTAssertEqual(
            RelocationText.partialLine(shown: 5, total: 11, page: .search), "5 photos affichées sur 11."
        )
        relocation.showMoreRelocationSearchResults()
        XCTAssertEqual(relocation.relocationSearch?.results.count, 10)
        relocation.showMoreRelocationSearchResults()
        search = try XCTUnwrap(relocation.relocationSearch)
        XCTAssertEqual(search.results.count, 11, "toutes les correspondances sont atteintes")
        XCTAssertEqual(Set(search.results.map(\.path)).count, 11)
        relocation.showMoreRelocationSearchResults()
        XCTAssertEqual(relocation.relocationSearch?.results.count, 11, "rien à charger de plus")
        XCTAssertEqual(search.departurePath, "p/img03.jpg", "le chemin de la photo reste affiché")

        // Une nouvelle requête repart de la première page.
        relocation.updateRelocationSearch("img0")
        search = try XCTUnwrap(relocation.relocationSearch)
        XCTAssertEqual(search.total, 9)
        XCTAssertEqual(search.results.count, 5)

        // Un résultat choisi ouvre l'écran de confirmation, comme avant.
        relocation.beginRelocationAttach(departureID: departure.id, candidatePhotoID: try XCTUnwrap(search.results.first).photoID)
        XCTAssertNotNil(relocation.relocationDraft)
        XCTAssertNil(relocation.relocationSearch)
    }
}
