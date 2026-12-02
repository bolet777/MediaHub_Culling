import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 008 (livraison 1) : ce que la VRAIE découverte fait des photos dont le fichier a été renommé, déplacé,
/// remplacé, lié en dur ou modifié, sur des dossiers et des catalogues **temporaires** (volume APFS du dossier
/// temporaire du système). Aucune bibliothèque réelle, aucune image réelle.
///
/// Les tests ne s'exécutent que si le dossier temporaire est sur APFS avec une identité de volume connue : sinon
/// ils sont **ignorés** (et le comportement sans identifiant est couvert par `DecisionDiscoveryTests`).
final class RelocationDiscoveryTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var extraFolders: [TemporaryLibrary] = []

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-relocation")
        store = try TestCatalog()
        let identity = SystemFileObserver().rootIdentity(of: folder.root)
        try XCTSkipUnless(
            identity.fsKind == .apfs && identity.volumeUUID != nil,
            "le dossier temporaire n'est pas sur APFS avec un volume identifié : rapprochement non pris en charge ici"
        )
        try folder.addImage("a/one.jpg", shade: 0.2)
        try folder.addImage("a/two.jpg", shade: 0.4)
        try folder.addImage("b/three.png", format: .png, shade: 0.6)
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder?.remove()
        store?.remove()
        extraFolders.forEach { $0.remove() }
        extraFolders = []
    }

    // MARK: - Aides

    @discardableResult
    private func discover(
        observer: any FileObserving = SystemFileObserver(), bypass: Bool = false, batchSize: Int = 20
    ) async -> DiscoveryReport {
        let current = (try? store.catalog.library(id: library.id)) ?? library!
        return await LibraryDiscovery(
            catalog: store.catalog, batchSize: batchSize, observer: observer, bypassesSuspectFolderGuard: bypass
        ).runReporting(library: current, root: folder.root) { _ in }
    }

    private func photo(_ path: String) throws -> Photo? {
        try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == path }
    }

    private func paths() throws -> Set<String> {
        Set(try store.catalog.photos(inLibrary: library.id).map(\.relativePath))
    }

    private func rename(_ from: String, _ to: String) throws {
        try FileManager.default.createDirectory(
            at: folder.url(to).deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(at: folder.url(from), to: folder.url(to))
    }

    private func observation(_ path: String) throws -> Observation {
        let observer = SystemFileObserver()
        return try XCTUnwrap(
            observer.observe(fileAt: folder.url(path), root: observer.rootIdentity(of: folder.root), at: Date()), path
        )
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2") }
        return result
    }

    private func append(_ bytes: [UInt8], to path: String) throws {
        let handle = try FileHandle(forWritingTo: folder.url(path))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(bytes))
    }

    private func decide(_ path: String, _ decision: PhotoDecision) throws -> Photo {
        let target = try XCTUnwrap(photo(path), path)
        try store.catalog.setDecision(decision, forPhoto: target.id)
        return target
    }

    private func overview() throws -> RelocationOverview { try store.catalog.relocationOverview(inLibrary: library.id) }

    // MARK: - Ce que le système de fichiers garantit ici (hypothèses du contrat, section 0)

    func testFileIdentifiersOnTheTemporaryVolumeBehaveAsTheContractAssumes() async throws {
        await discover()
        let original = try observation("a/one.jpg")
        XCTAssertNotNil(original.fileNo, "un fichier régulier, un seul lien, APFS : identifiant utilisable")
        XCTAssertEqual(original.linkCount, 1)

        // Renommer et déplacer conservent l'identifiant, la taille et la date.
        try rename("a/one.jpg", "a/renamed.jpg")
        try rename("a/renamed.jpg", "c/moved.jpg")
        let moved = try observation("c/moved.jpg")
        XCTAssertEqual(moved.fileNo, original.fileNo)
        XCTAssertEqual(moved.size, original.size)
        XCTAssertEqual(moved.mtimeNs, original.mtimeNs)

        // Une copie est un AUTRE fichier ; la date peut être conservée, l'identifiant jamais.
        try FileManager.default.copyItem(at: folder.url("c/moved.jpg"), to: folder.url("c/copy.jpg"))
        XCTAssertNotEqual(try observation("c/copy.jpg").fileNo, moved.fileNo)

        // Un lien dur partage l'identifiant : aucun des deux n'en a plus d'utilisable.
        try FileManager.default.linkItem(at: folder.url("c/moved.jpg"), to: folder.url("c/linked.jpg"))
        for path in ["c/moved.jpg", "c/linked.jpg"] {
            let linked = try observation(path)
            XCTAssertEqual(linked.linkCount, 2)
            XCTAssertNil(linked.fileNo, "lien dur : l'identifiant n'est pas utilisable")
        }

        // Réécriture sur place : même identifiant (limite : un autre contenu n'est pas détecté).
        let two = try observation("a/two.jpg")
        try append([0, 1, 2], to: "a/two.jpg")
        XCTAssertEqual(try observation("a/two.jpg").fileNo, two.fileNo)

        // Écriture atomique (enregistrement sûr d'un éditeur) : NOUVEL identifiant.
        let three = try observation("b/three.png")
        try (Data(contentsOf: folder.url("b/three.png")) + Data([9])).write(to: folder.url("b/three.png"), options: .atomic)
        XCTAssertNotEqual(try observation("b/three.png").fileNo, three.fileNo)
    }

    // MARK: - Renommer, déplacer

    func testARenamedPhotoKeepsItsDecisionAndMembershipWithoutAnyFileBeingTouched() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let collection = try store.catalog.createManualCollection(libraryID: library.id, name: "Sélection", addingPhotoID: one.id)
        let decisionBefore = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })

        try rename("a/one.jpg", "a/one-renamed.jpg")
        let snapshot = try folder.snapshot()
        let report = await discover()

        XCTAssertEqual(report.outcome, .completed(found: 3, removed: 0))
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("a/one-renamed.jpg")?.id, one.id, "la même photo, à son nouvel emplacement")
        XCTAssertNil(try photo("a/one.jpg"))
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        let after = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        XCTAssertEqual(after.flag, decisionBefore.flag)
        XCTAssertEqual(after.updatedAt, decisionBefore.updatedAt, "la date de la décision n'est pas modifiée")
        XCTAssertEqual(after.libraryId, decisionBefore.libraryId)
        XCTAssertEqual(after.relativePath, "a/one-renamed.jpg", "seule la copie de contexte suit")
        XCTAssertEqual(try store.catalog.collectionIDs(containingPhoto: one.id, inLibrary: library.id), [collection.id])
        XCTAssertEqual(try folder.snapshot(), snapshot, "la découverte n'écrit rien dans le dossier")

        let entry = try XCTUnwrap(overview().entries.first)
        XCTAssertEqual(try overview().entries.count, 1)
        XCTAssertEqual(entry.state, .applied)
        XCTAssertEqual(entry.fromPath, "a/one.jpg")
        XCTAssertEqual(entry.toPath, "a/one-renamed.jpg")
        XCTAssertTrue(entry.isLatestForPhoto)
        guard case let .evidence(evidence) = RelocationEvidence.read(entry.evidenceJSON) else { return XCTFail(entry.evidenceJSON) }
        XCTAssertEqual(evidence.rule, "R1")
        XCTAssertEqual(evidence.basis, "observed")
        XCTAssertEqual(try overview().setAside, [])

        // Une découverte de plus ne change plus rien, nulle part.
        let tables = ["src_asset", "cull_decision", "cull_member", "cull_relocation", "src_file_obs"]
        let before = try dump(tables)
        let again = await discover()
        XCTAssertEqual(again.relocation, .none)
        XCTAssertEqual(try dump(tables), before)
    }

    func testSwappedNamesEachDecisionFollowsItsFileNotItsName() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let two = try decide("a/two.jpg", .reject)
        let oneObservation = try observation("a/one.jpg")
        try rename("a/one.jpg", "a/tmp.jpg")
        try rename("a/two.jpg", "a/one.jpg")
        try rename("a/tmp.jpg", "a/two.jpg")

        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 2))
        XCTAssertEqual(try photo("a/two.jpg")?.id, one.id, "le fichier qui était one.jpg est maintenant two.jpg")
        XCTAssertEqual(try photo("a/one.jpg")?.id, two.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        XCTAssertEqual(try store.catalog.decision(forPhoto: two.id), .reject)
        XCTAssertEqual(try observation("a/two.jpg").fileNo, oneObservation.fileNo)
        XCTAssertEqual(try overview().setAside, [])
    }

    func testAChainOfRenamesBetweenTwoDiscoveriesIsFollowed() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        try rename("a/one.jpg", "a/step-one.jpg")
        try rename("a/step-one.jpg", "d/e/step-two.jpg")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("d/e/step-two.jpg")?.id, one.id)
        XCTAssertEqual(try overview().entries.first?.fromPath, "a/one.jpg")
        XCTAssertEqual(try overview().entries.first?.toPath, "d/e/step-two.jpg")
    }

    func testAFileMovedOverAnotherPhotosPathGivesItsDecisionToTheMovedFileOnlyAndSetsTheOverwrittenOneAside() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let two = try decide("a/two.jpg", .reject)
        _ = try FileManager.default.replaceItemAt(folder.url("a/two.jpg"), withItemAt: folder.url("a/one.jpg"))

        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 1, setAside: 1, replaced: 1))
        XCTAssertEqual(try photo("a/two.jpg")?.id, one.id, "la décision suit le fichier qui est arrivé")
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        XCTAssertNil(try store.catalog.decision(forPhoto: two.id), "la photo écrasée n'a plus de fichier : sa décision est à part")
        XCTAssertEqual(try store.rawDecisionRows().first { $0.photoId == two.id }?.flag, "reject")
        XCTAssertEqual(try overview().setAside.map(\.photoID), [two.id])
    }

    func testAMovedPhotoToAnotherFolderIsFoundToo() async throws {
        await discover()
        let three = try decide("b/three.png", .maybe)
        try rename("b/three.png", "c/deep/three.png")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("c/deep/three.png")?.id, three.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: three.id), .maybe)
    }

    func testARenamedPhotoWithNothingToKeepIsNotJournaledAndStaysTheOldBehavior() async throws {
        await discover()
        let two = try XCTUnwrap(photo("a/two.jpg"))
        try rename("a/two.jpg", "a/two-renamed.jpg")
        let report = await discover()
        XCTAssertEqual(report.outcome, .completed(found: 3, removed: 1))
        XCTAssertEqual(report.relocation, .none)
        XCTAssertNotEqual(try photo("a/two-renamed.jpg")?.id, two.id, "sans décision ni collection : une nouvelle photo")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_relocation"), [["0"]])
    }

    // MARK: - Remplacement au même chemin (R13)

    func testAFileReplacedAtTheSamePathSetsDecisionsAsideAndIsNeverGivenThem() async throws {
        await discover()
        let two = try decide("a/two.jpg", .maybe)
        let collection = try store.catalog.createManualCollection(libraryID: library.id, name: "Choix", addingPhotoID: two.id)
        let decisionRow = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == two.id })

        try FileManager.default.removeItem(at: folder.url("a/two.jpg"))
        try folder.addImage("a/two.jpg", width: 120, height: 90, shade: 0.9)   // un AUTRE fichier au même chemin
        let report = await discover()

        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 0, setAside: 1, replaced: 1))
        let replacement = try XCTUnwrap(photo("a/two.jpg"))
        XCTAssertGreaterThan(replacement.id, two.id, "nouvelle photo, identifiant jamais réutilisé")
        XCTAssertNil(try store.catalog.decision(forPhoto: replacement.id), "aucune décision appliquée à l'autre fichier")
        XCTAssertEqual(try store.catalog.collectionIDs(containingPhoto: replacement.id, inLibrary: library.id), [])
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id), [:])
        let kept = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == two.id })
        XCTAssertEqual(kept, decisionRow, "la décision reste enregistrée à part, à l'octet près")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_member WHERE asset_id = \(two.id)"), [["1"]])

        let aside = try XCTUnwrap(overview().setAside.first)
        XCTAssertEqual(aside.cause, .replaced)
        XCTAssertEqual(aside.path, "a/two.jpg")
        XCTAssertTrue(aside.hasDecision)
        XCTAssertEqual(aside.membershipCount, 1)
        XCTAssertEqual(try store.catalog.photoIDs(inCollection: collection.id), [])

        // Les découvertes suivantes ne rattachent rien.
        let again = await discover()
        XCTAssertEqual(again.relocation, .none)
        XCTAssertNil(try store.catalog.decision(forPhoto: try XCTUnwrap(photo("a/two.jpg")).id))
        XCTAssertEqual(try overview().setAside.count, 1)
    }

    func testAnAtomicSafeSaveIsIndistinguishableFromAReplacementAndIsSetAside() async throws {
        // Limite déclarée : un éditeur qui enregistre en écrivant un fichier neuf puis en le renommant sur
        // l'original change l'identifiant du fichier. L'application ne peut pas le distinguer d'un remplacement ;
        // la décision est conservée à part, jamais perdue ni appliquée.
        await discover()
        let one = try decide("a/one.jpg", .keep)
        try (Data(contentsOf: folder.url("a/one.jpg")) + Data([7])).write(to: folder.url("a/one.jpg"), options: .atomic)
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(setAside: 1, replaced: 1))
        XCTAssertNil(try store.catalog.decision(forPhoto: try XCTUnwrap(photo("a/one.jpg")).id))
        XCTAssertEqual(try store.rawDecisionRows().first { $0.photoId == one.id }?.flag, "keep")
    }

    // MARK: - Même identifiant, contenu modifié (limite)

    func testAFileModifiedInPlaceKeepsItsIdentifierSoItsDecisionStaysAndNothingIsClaimed() async throws {
        await discover()
        let two = try decide("a/two.jpg", .maybe)
        try append(Array(repeating: 1, count: 40), to: "a/two.jpg")   // même fichier, autre contenu
        let report = await discover()

        XCTAssertEqual(report.relocation, .none, "aucun signal : même identifiant, même chemin")
        XCTAssertEqual(try photo("a/two.jpg")?.id, two.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: two.id), .maybe)
        XCTAssertEqual(try overview().setAside, [])
        let observed = try XCTUnwrap(store.catalog.observation(forPhoto: two.id))
        XCTAssertEqual(observed.size, try observation("a/two.jpg").size, "l'observation suit le fichier")
    }

    func testAnInPlaceModificationResetsTheObservationSoALaterRenameIsNotMatched() async throws {
        // R12 : après une modification sur place, la décision est antérieure à la dernière observation fiable ;
        // un renommage ultérieur n'est pas rapproché tout seul (prudence, jamais de certification rétroactive).
        await discover()
        let two = try decide("a/two.jpg", .maybe)
        try append([5, 5, 5], to: "a/two.jpg")
        await discover()
        try rename("a/two.jpg", "a/two-renamed.jpg")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 0, setAside: 1, replaced: 0))
        XCTAssertNil(try store.catalog.decision(forPhoto: try XCTUnwrap(photo("a/two-renamed.jpg")).id))
        XCTAssertEqual(try store.rawDecisionRows().first { $0.photoId == two.id }?.flag, "maybe")
    }

    // MARK: - Liens durs

    func testPhotosThatAreHardLinkedInTheLibraryAreNeverMatched() async throws {
        try FileManager.default.linkItem(at: folder.url("a/one.jpg"), to: folder.url("a/one-link.jpg"))
        await discover()
        XCTAssertEqual(try store.catalog.observation(forPhoto: try XCTUnwrap(photo("a/one.jpg")).id)?.fileNo, nil)
        let one = try decide("a/one.jpg", .keep)
        try rename("a/one.jpg", "a/one-renamed.jpg")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(setAside: 1), "pas d'identifiant utilisable : rien n'est rapproché")
        XCTAssertNotEqual(try photo("a/one-renamed.jpg")?.id, one.id)
    }

    func testALinkCreatedOutsideTheLibraryAfterTheObservationStopsTheMatch() async throws {
        // Un seul chemin découvert ne prouve pas l'absence d'un autre lien : c'est `st_nlink` qui le dit.
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let outside = try TemporaryLibrary(prefix: "culling-relocation-outside")
        extraFolders.append(outside)
        try FileManager.default.linkItem(at: folder.url("a/one.jpg"), to: outside.url("link.jpg"))
        try rename("a/one.jpg", "a/one-renamed.jpg")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(setAside: 1))
        XCTAssertNotEqual(try photo("a/one-renamed.jpg")?.id, one.id)
        XCTAssertEqual(try store.catalog.observation(forPhoto: try XCTUnwrap(photo("a/one-renamed.jpg")).id)?.linkCount, 2)
        XCTAssertEqual(try store.rawDecisionRows().first { $0.photoId == one.id }?.flag, "keep")
    }

    // MARK: - Données héritées, sans certification rétroactive (R12)

    func testALegacyCatalogueGetsABaselineAndDecisionsOlderThanItAreNeverMatched() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        // Catalogue d'avant la 008 : aucune observation.
        try store.rawExecute("DELETE FROM src_file_obs")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_file_obs"), [["0"]])

        let first = await discover()
        XCTAssertEqual(first.relocation, .none)
        let baseline = try XCTUnwrap(store.catalog.observation(forPhoto: one.id))
        XCTAssertEqual(baseline.basis, .baseline, "première observation d'une photo déjà connue")

        // La décision (avant la référence) n'est pas rapprochée : on ne certifie pas le passé.
        try rename("a/one.jpg", "a/one-renamed.jpg")
        let second = await discover()
        XCTAssertEqual(second.relocation, RelocationSummary(setAside: 1))
        XCTAssertEqual(try overview().setAside.first?.cause, .disappeared)

        // Une décision prise APRÈS la référence est rapprochée, et la preuve dit sur quoi elle repose.
        let two = try decide("a/two.jpg", .maybe)
        try rename("a/two.jpg", "a/two-renamed.jpg")
        let third = await discover()
        XCTAssertEqual(third.relocation, RelocationSummary(relocated: 1, setAside: 0))
        XCTAssertEqual(try photo("a/two-renamed.jpg")?.id, two.id)
        let entry = try XCTUnwrap(overview().entries.first)
        guard case let .evidence(evidence) = RelocationEvidence.read(entry.evidenceJSON) else { return XCTFail() }
        XCTAssertEqual(evidence.basis, "baseline")
    }

    func testAPhotoWithNoObservationAtDepartureIsNeverMatched() async throws {
        await discover()
        let three = try decide("b/three.png", .reject)
        try store.rawExecute("DELETE FROM src_file_obs")
        try rename("b/three.png", "b/three-renamed.png")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(setAside: 1))
        XCTAssertNotEqual(try photo("b/three-renamed.png")?.id, three.id)
    }

    // MARK: - Interruption et découverte incomplète (R6)

    func testACancelledDiscoveryChangesNothingAndTheNextCompleteOneFindsThePhoto() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        try rename("a/one.jpg", "a/one-renamed.jpg")
        let before = try dump(["src_asset", "cull_decision", "cull_member", "cull_relocation", "src_file_obs"])

        let hook = HookedFileObserver { count in
            if count == 2 { withUnsafeCurrentTask { $0?.cancel() } }
        }
        let cancelled = await Task.detached { [self] in await discover(observer: hook) }.value
        guard case .cancelled = cancelled.outcome else { return XCTFail("\(cancelled.outcome)") }
        XCTAssertEqual(cancelled.relocation, .none)
        XCTAssertEqual(try dump(["src_asset", "cull_decision", "cull_member", "cull_relocation", "src_file_obs"]), before,
                       "rien n'est retiré, rapproché ni mis à part")
        XCTAssertEqual(try photo("a/one.jpg")?.id, one.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)

        let complete = await discover()
        XCTAssertEqual(complete.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("a/one-renamed.jpg")?.id, one.id)
    }

    func testAnUnreadableSubfolderMakesTheDiscoveryIncompleteSoNothingIsRemovedOrMatched() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let three = try decide("b/three.png", .maybe)
        try rename("a/one.jpg", "a/one-renamed.jpg")
        let lockedURL = folder.url("b").path
        chmod(lockedURL, 0o000)
        defer { chmod(lockedURL, 0o755) }

        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(skipped: .unreadableFolders))
        XCTAssertEqual(report.outcome, .completed(found: 2, removed: 0))
        XCTAssertEqual(try photo("a/one.jpg")?.id, one.id, "la photo d'origine n'est pas retirée")
        XCTAssertEqual(try photo("b/three.png")?.id, three.id, "les photos du dossier illisible ne sont pas retirées")
        XCTAssertEqual(try store.catalog.decision(forPhoto: three.id), .maybe)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_relocation"), [["0"]])

        chmod(lockedURL, 0o755)
        let complete = await discover()
        XCTAssertEqual(complete.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("a/one-renamed.jpg")?.id, one.id)
        XCTAssertEqual(try paths(), ["a/one-renamed.jpg", "a/two.jpg", "b/three.png"])
    }

    func testAMissingOrInaccessibleFolderChangesNothing() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let moved = folder.root.deletingLastPathComponent().appendingPathComponent("moved-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: folder.root, to: moved)
        defer { try? FileManager.default.moveItem(at: moved, to: folder.root) }
        let report = await discover()
        XCTAssertEqual(report.outcome, .unavailable(.missing))
        XCTAssertEqual(report.relocation, .none)
        XCTAssertEqual(try photo("a/one.jpg")?.id, one.id)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_relocation"), [["0"]])
    }

    // MARK: - Dossier suspect : une heuristique, pas une garantie

    private func populateThirty() async throws -> [Photo] {
        for index in 0 ..< 27 { try folder.addImage("m/f\(String(format: "%02d", index)).jpg", shade: Double(index) / 40) }
        await discover()
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), 30)
        return try store.catalog.photos(inLibrary: library.id)
    }

    func testASuspiciouslyEmptiedFolderKeepsEverythingAndCanBeResumedByAnExplicitGesture() async throws {
        let photos = try await populateThirty()
        let decided = photos.filter { $0.relativePath.hasPrefix("m/f0") || $0.relativePath.hasPrefix("m/f1") }
        XCTAssertEqual(decided.count, 20)
        for item in decided { try store.catalog.setDecision(.reject, forPhoto: item.id) }
        for item in decided { try FileManager.default.removeItem(at: folder.url(item.relativePath)) }
        let before = try dump(["src_asset", "cull_decision", "cull_relocation"])

        let first = await discover()
        XCTAssertEqual(first.relocation, RelocationSummary(skipped: .suspectFolder(seen: 10, known: 30)))
        XCTAssertEqual(first.outcome, .completed(found: 10, removed: 0))
        XCTAssertEqual(try dump(["src_asset", "cull_decision", "cull_relocation"]), before, "rien n'est retiré ni mis à part")
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id).count, 20, "décisions toujours lisibles")

        // L'avertissement ne se fige pas : tant que le dossier reste ainsi, il revient.
        let second = await discover()
        XCTAssertEqual(second.relocation, RelocationSummary(skipped: .suspectFolder(seen: 10, known: 30)))

        // Geste explicite (« Retirer quand même ») : découverte refaite en entier, contrôles de volume,
        // d'annulation et de lecture complète toujours appliqués ; les photos décidées sont conservées à part.
        let bypassed = await discover(bypass: true)
        XCTAssertEqual(bypassed.outcome, .completed(found: 10, removed: 20))
        XCTAssertEqual(bypassed.relocation, RelocationSummary(setAside: 20))
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), 10)
        XCTAssertEqual(try store.rawDecisionRows().count, 20, "aucune décision supprimée")
        XCTAssertEqual(try overview().setAside.count, 20)
    }

    func testTheSuspectFolderGuardNeverBypassesAnIncompleteDiscovery() async throws {
        _ = try await populateThirty()
        for index in 0 ..< 20 { try FileManager.default.removeItem(at: folder.url("m/f\(String(format: "%02d", index)).jpg")) }
        let lockedURL = folder.url("b").path
        chmod(lockedURL, 0o000)
        defer { chmod(lockedURL, 0o755) }
        let report = await discover(bypass: true)
        XCTAssertEqual(report.relocation, RelocationSummary(skipped: .unreadableFolders))
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), 30, "le geste ne remplace pas les autres contrôles")
    }

    func testAnEmptiedFolderIsSuspectAndAMassiveReorganizationIsNot() async throws {
        let photos = try await populateThirty()
        let decided = photos.filter { $0.relativePath.hasPrefix("m/") }.prefix(20)
        for item in decided { try store.catalog.setDecision(.keep, forPhoto: item.id) }

        // Réorganisation de masse : 27 fichiers déplacés dans un autre dossier ; chacun est revu.
        try FileManager.default.moveItem(at: folder.url("m"), to: folder.url("n"))
        let moved = await discover()
        XCTAssertNil(moved.relocation.skipped, "toutes les photos sont revues : le dossier n'est pas suspect")
        XCTAssertEqual(moved.relocation, RelocationSummary(relocated: 20))
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id).count, 20, "toutes les décisions ont suivi")
        XCTAssertEqual(Set(decided.map(\.id)).isSubset(of: Set(try store.catalog.decisions(inLibrary: library.id).keys)), true)

        // Dossier vidé : aucune photo revue alors que 30 sont connues.
        for item in try store.catalog.photos(inLibrary: library.id) {
            try FileManager.default.removeItem(at: folder.url(item.relativePath))
        }
        let emptied = await discover()
        XCTAssertEqual(emptied.relocation, RelocationSummary(skipped: .suspectFolder(seen: 0, known: 30)))
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), 30)
    }

    // MARK: - Volume

    func testAnotherVolumeAtTheSamePathIsNotReadAsAMassReplacementAndNeedsAnExplicitGesture() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let two = try decide("a/two.jpg", .maybe)
        let other = VolumeOverrideFileObserver(volumeUUID: "AUTRE-VOLUME")
        try rename("a/one.jpg", "a/one-renamed.jpg")

        let skipped = await discover(observer: other)
        XCTAssertEqual(skipped.relocation, RelocationSummary(skipped: .volumeChanged(current: "AUTRE-VOLUME")))
        XCTAssertEqual(try photo("a/one.jpg")?.id, one.id, "rien n'est retiré")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_relocation"), [["0"]])

        // Geste explicite « Utiliser ce volume » : l'identité enregistrée est remplacée, puis la découverte reprend.
        try store.catalog.updateVolumeUUID("AUTRE-VOLUME", forLibrary: library.id)
        let resumed = await discover(observer: other)
        XCTAssertEqual(resumed.relocation, RelocationSummary(setAside: 1), "le renommage d'avant le changement n'est pas rapproché")
        XCTAssertEqual(resumed.relocation.replaced, 0, "aucun remplacement de masse")
        XCTAssertEqual(try photo("a/two.jpg")?.id, two.id, "les autres photos gardent leur décision")
        XCTAssertEqual(try store.catalog.decision(forPhoto: two.id), .maybe)
    }

    // MARK: - Défaire

    private func relocateOne() async throws -> (photo: Photo, entry: RelocationEntry, collection: PhotoCollection) {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let collection = try store.catalog.createManualCollection(libraryID: library.id, name: "Sélection", addingPhotoID: one.id)
        try rename("a/one.jpg", "a/one-renamed.jpg")
        let report = await discover()
        XCTAssertEqual(report.relocation, RelocationSummary(relocated: 1))
        return (one, try XCTUnwrap(overview().entries.first), collection)
    }

    private let allTables = ["src_asset", "cull_decision", "cull_member", "cull_relocation", "cull_relocation_veto", "src_file_obs"]

    func testUndoRestoresDecisionsToTheOriginalPhotoWithoutMovingFilesAndIsNotProposedAgain() async throws {
        let (one, entry, collection) = try await relocateOne()
        let decisionRow = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        let snapshot = try folder.snapshot()

        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .undone)
        XCTAssertEqual(try folder.snapshot(), snapshot, "défaire ne touche aucun fichier")
        let fileAfter = try XCTUnwrap(photo("a/one-renamed.jpg"))
        XCTAssertNotEqual(fileAfter.id, one.id, "le fichier redevient une photo sans donnée")
        XCTAssertNil(try store.catalog.decision(forPhoto: fileAfter.id))
        XCTAssertEqual(try store.catalog.collectionIDs(containingPhoto: fileAfter.id, inLibrary: library.id), [])
        let restored = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        XCTAssertEqual(restored.flag, decisionRow.flag)
        XCTAssertEqual(restored.updatedAt, decisionRow.updatedAt)
        XCTAssertEqual(restored.relativePath, "a/one.jpg", "le contexte reprend l'ancien emplacement")
        XCTAssertEqual(try store.rawQuery("SELECT rel_path FROM cull_member WHERE asset_id = \(one.id)"), [["a/one.jpg"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_member WHERE collection_id = \(collection.id)"), [["1"]])
        XCTAssertEqual(try overview().entries.first?.state, .undone)
        XCTAssertEqual(try overview().setAside.map(\.path), ["a/one.jpg"])

        // Défaire deux fois : refusé, et rien ne change.
        let after = try dump(allTables)
        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .refused(.notApplied))
        XCTAssertEqual(try dump(allTables), after)

        // La paire refusée n'est pas reproposée.
        let again = await discover()
        XCTAssertEqual(again.relocation, .none)
        XCTAssertEqual(try overview().setAside.count, 1)
        XCTAssertNil(try store.catalog.decision(forPhoto: try XCTUnwrap(photo("a/one-renamed.jpg")).id))
    }

    func testUndoIsRefusedAndExplainedWhenTheDecisionWasChangedSinceWithoutWritingAnything() async throws {
        let (one, entry, _) = try await relocateOne()
        try store.catalog.setDecision(.reject, forPhoto: one.id, at: Date().addingTimeInterval(5))
        let before = try dump(allTables)
        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .refused(.decisionChangedSince))
        XCTAssertEqual(try dump(allTables), before, "refus : aucune écriture")
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .reject, "le changement de l'utilisateur est préservé")
    }

    func testUndoIsRefusedWhenAMembershipWasAddedSince() async throws {
        let (one, entry, _) = try await relocateOne()
        let other = try store.catalog.createManualCollection(libraryID: library.id, name: "Autre")
        _ = try store.catalog.addPhoto(one.id, toCollection: other.id, at: Date().addingTimeInterval(5))
        let before = try dump(allTables)
        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .refused(.membershipAddedSince))
        XCTAssertEqual(try dump(allTables), before)
    }

    func testUndoIsRefusedWhenAMoreRecentRelocationExistsOrTheFileChangedOrTheDeparturePersists() async throws {
        // 1. Un rapprochement plus récent pour la même photo.
        let (one, first, _) = try await relocateOne()
        try rename("a/one-renamed.jpg", "a/one-again.jpg")
        let second = await discover()
        XCTAssertEqual(second.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("a/one-again.jpg")?.id, one.id)
        let before = try dump(allTables)
        XCTAssertEqual(try store.catalog.undoRelocation(id: first.id), .refused(.notLatest))
        XCTAssertEqual(try dump(allTables), before)
        let latest = try XCTUnwrap(overview().entries.first { $0.isLatestForPhoto })

        // 2. Le fichier a changé depuis (taille et date).
        try append([1, 2, 3], to: "a/one-again.jpg")
        await discover()
        XCTAssertEqual(try store.catalog.undoRelocation(id: latest.id), .refused(.fileChangedSince))

        // 3. Le fichier a disparu : la photo est mise à part, rien à défaire.
        try FileManager.default.removeItem(at: folder.url("a/one-again.jpg"))
        let gone = await discover()
        XCTAssertEqual(gone.relocation, RelocationSummary(setAside: 1))
        XCTAssertEqual(try store.catalog.undoRelocation(id: latest.id), .refused(.alreadySetAside))
    }

    func testUndoIsRefusedWhenThePhotoIsNoLongerAtTheLocationRecorded() async throws {
        // L'utilisateur a retiré toutes les données de la photo, puis le fichier a disparu : la ligne est retirée.
        let (one, entry, collection) = try await relocateOne()
        try store.catalog.setDecision(nil, forPhoto: one.id)
        _ = try store.catalog.removePhoto(one.id, fromCollection: collection.id)
        try FileManager.default.removeItem(at: folder.url("a/one-renamed.jpg"))
        await discover()
        XCTAssertNil(try photo("a/one-renamed.jpg"))
        let before = try dump(allTables)
        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .refused(.photoMovedSince))
        XCTAssertEqual(try dump(allTables), before)
    }

    func testUndoIsRefusedWhenThePhotoIsAlreadySetAside() async throws {
        let (one, entry, _) = try await relocateOne()
        try FileManager.default.removeItem(at: folder.url("a/one-renamed.jpg"))
        let gone = await discover()
        XCTAssertEqual(gone.relocation, RelocationSummary(setAside: 1))
        XCTAssertNil(try photo("a/one-renamed.jpg"))
        let before = try dump(allTables)
        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .refused(.alreadySetAside))
        XCTAssertEqual(try dump(allTables), before)
        XCTAssertEqual(try store.rawDecisionRows().first { $0.photoId == one.id }?.flag, "keep")
    }

    // MARK: - Tout ou rien (R7)

    func testAFailureDuringReconciliationLeavesNoPartialStateAndTheNextRunSucceeds() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        try rename("a/one.jpg", "a/one-renamed.jpg")
        try store.rawExecute("""
            CREATE TRIGGER fail_relocation BEFORE UPDATE OF state ON cull_relocation
            WHEN NEW.state = 'applied' BEGIN SELECT RAISE(ABORT, 'échec simulé'); END;
            """)
        let decisionBefore = try dump(["cull_decision", "cull_member"])

        let failed = await discover()
        guard case .failed = failed.outcome else { return XCTFail("\(failed.outcome)") }
        XCTAssertEqual(try dump(["cull_decision", "cull_member"]), decisionBefore, "aucune décision touchée")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_relocation"), [["0"]], "aucun départ à moitié écrit")
        XCTAssertEqual(try photo("a/one.jpg")?.id, one.id, "la photo d'origine est intacte")

        try store.rawExecute("DROP TRIGGER fail_relocation")
        let again = await discover()
        XCTAssertEqual(again.relocation, RelocationSummary(relocated: 1))
        XCTAssertEqual(try photo("a/one-renamed.jpg")?.id, one.id)
    }
}
