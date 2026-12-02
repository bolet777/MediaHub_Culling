import CullingCore
@testable import CullingMedia
import CullingTestSupport
import Darwin
import XCTest

/// Slice 008 (livraison 2) : propositions, confirmation, refus mémorisé et rattachement à la main, sur la VRAIE
/// découverte, des dossiers et des catalogues **temporaires** (APFS). Le scénario de référence est la copie
/// suivie de la suppression de l'original : même taille, même date, autre identifiant de fichier, donc aucun
/// rapprochement automatique, mais une proposition. Aucune bibliothèque réelle, aucune image réelle.
final class RelocationProposalDiscoveryTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var extraFolders: [TemporaryLibrary] = []

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-proposal")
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
    private func discover() async -> DiscoveryReport {
        let current = (try? store.catalog.library(id: library.id)) ?? library!
        return await LibraryDiscovery(catalog: store.catalog, batchSize: 20, observer: SystemFileObserver())
            .runReporting(library: current, root: folder.root) { _ in }
    }

    private func photo(_ path: String) throws -> Photo? {
        try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == path }
    }

    /// Copie un fichier **en conservant sa date de modification** (autre fichier, autre identifiant), puis
    /// éventuellement supprime l'original : c'est l'import ou la sauvegarde que l'on rencontre vraiment.
    private func copy(_ from: String, to: String, deleteOriginal: Bool = false) throws {
        try FileManager.default.createDirectory(
            at: folder.url(to).deletingLastPathComponent(), withIntermediateDirectories: true
        )
        guard copyfile(folder.url(from).path, folder.url(to).path, nil, copyfile_flags_t(COPYFILE_ALL)) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        if deleteOriginal { try FileManager.default.removeItem(at: folder.url(from)) }
    }

    private func decide(_ path: String, _ decision: PhotoDecision) throws -> Photo {
        let target = try XCTUnwrap(photo(path), path)
        try store.catalog.setDecision(decision, forPhoto: target.id)
        return target
    }

    /// Décision d'une photo **mise à part** (sa ligne de photo n'existe plus : seule la table brute la montre).
    private func storedFlag(_ photoID: Int64) throws -> String? {
        try store.rawDecisionRows().first { $0.photoId == photoID }?.flag
    }

    private func overview() throws -> RelocationOverview { try store.catalog.relocationOverview(inLibrary: library.id) }

    private func proposals() throws -> [RelocationProposalGroup] { try store.catalog.relocationProposals(inLibrary: library.id) }

    private func members(_ photoID: Int64) throws -> [Int64] {
        try store.catalog.collectionIDs(containingPhoto: photoID, inLibrary: library.id).sorted()
    }

    private let allTables = ["src_asset", "cull_decision", "cull_member", "cull_relocation", "cull_relocation_veto", "src_file_obs", "cull_collection"]

    private func dump() throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in allTables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2") }
        return result
    }

    /// `one.jpg` décidée « Conserver » et mise en collection, copiée en `c/copy.jpg`, original supprimé :
    /// la photo est mise à part, la copie est une nouvelle photo.
    private func copiedAndDeleted(
        decision: PhotoDecision? = .keep, collections: [String] = ["Sélection"]
    ) async throws -> (departure: Photo, collectionIDs: [Int64], group: RelocationProposalGroup, candidate: RelocationProposal) {
        await discover()
        let one = try XCTUnwrap(photo("a/one.jpg"))
        if let decision { try store.catalog.setDecision(decision, forPhoto: one.id) }
        var ids: [Int64] = []
        for name in collections {
            ids.append(try store.catalog.createManualCollection(libraryID: library.id, name: name, addingPhotoID: one.id).id)
        }
        try copy("a/one.jpg", to: "c/copy.jpg", deleteOriginal: true)
        let report = await discover()
        XCTAssertEqual(report.relocation.relocated, 0, "une copie n'est pas le même fichier : jamais automatique")
        let group = try XCTUnwrap(proposals().first { $0.departure.photoID == one.id })
        return (one, ids, group, try XCTUnwrap(group.proposals.first))
    }

    // MARK: - Une copie suivie de la suppression : proposée, jamais appliquée

    func testACopyThenDeleteIsProposedButNeverAppliedAndReadingChangesNothing() async throws {
        let (one, _, group, proposal) = try await copiedAndDeleted()
        XCTAssertEqual(try overview().entries, [], "rien n'est appliqué sans confirmation")
        XCTAssertEqual(try overview().setAside.map(\.photoID), [one.id])
        XCTAssertEqual(group.departure.path, "a/one.jpg")
        XCTAssertEqual(group.proposals.count, 1)
        XCTAssertEqual(proposal.candidate.path, "c/copy.jpg")
        XCTAssertEqual(proposal.reasons, [.sameSizeAndDate(.different)], "même taille et même date, autre fichier")
        XCTAssertEqual(group.departureDecision, .keep)
        XCTAssertEqual(group.departureCollectionNames, ["Sélection"])
        XCTAssertEqual(proposal.competingDepartures, 0)

        let snapshot = try folder.snapshot()
        let before = try dump()
        _ = try proposals()
        _ = try proposals()
        XCTAssertEqual(try dump(), before, "calculer les propositions n'écrit rien")
        XCTAssertEqual(try folder.snapshot(), snapshot)
        let again = await discover()
        XCTAssertEqual(again.relocation, .none)
        XCTAssertEqual(try proposals().count, 1, "la même proposition, rien d'autre")
    }

    func testNothingIsProposedFromANameOrADateAlone() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        // Même nom, autre contenu, autre date : rien à proposer.
        try FileManager.default.removeItem(at: folder.url("a/one.jpg"))
        try folder.addImage("z/one.jpg", shade: 0.9)
        await discover()
        XCTAssertEqual(try overview().setAside.map(\.photoID), [one.id])
        XCTAssertEqual(try proposals(), [], "un nom identique ne suffit jamais")
    }

    // MARK: - Confirmer

    func testConfirmingMovesTheDecisionAndTheCollectionsToTheDepartedPhotoAndTouchesNoFile() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted()
        let copyID = proposal.candidate.photoID
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertFalse(preview.needsDecisionChoice)
        XCTAssertEqual(preview.departureDecision, .keep)
        XCTAssertEqual(preview.mergedCollectionNames, ["Sélection"])
        let decisionBefore = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        let snapshot = try folder.snapshot()

        let result = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint
        )
        XCTAssertEqual(result, .applied(relocationID: proposal.departureID))
        XCTAssertEqual(try folder.snapshot(), snapshot, "aucun fichier n'est déplacé ni modifié")
        XCTAssertEqual(try photo("c/copy.jpg")?.id, one.id, "la photo d'origine reprend l'emplacement avec son identifiant")
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        let after = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        XCTAssertEqual(after.flag, decisionBefore.flag)
        XCTAssertEqual(after.updatedAt, decisionBefore.updatedAt, "la date de la décision n'est pas réécrite")
        XCTAssertEqual(try members(one.id), collections)
        XCTAssertEqual(try store.catalog.photos(inLibrary: library.id).count, 3, "la copie n'est plus une photo à part")
        XCTAssertEqual(try overview().setAside, [])
        let entry = try XCTUnwrap(overview().entries.first)
        XCTAssertEqual(entry.state, .applied)
        XCTAssertEqual(entry.fromPath, "a/one.jpg")
        XCTAssertEqual(entry.toPath, "c/copy.jpg")
        guard case let .evidence(evidence) = RelocationEvidence.read(entry.evidenceJSON) else { return XCTFail(entry.evidenceJSON) }
        XCTAssertEqual(evidence.mode, "confirmed")
        XCTAssertEqual(evidence.rule, "R5a")
        XCTAssertFalse(evidence.signals.fileID, "l'identifiant de fichier n'était pas le même : cela reste visible")
        XCTAssertTrue(evidence.signals.size)
        XCTAssertTrue(evidence.signals.mtime)
        XCTAssertNil(evidence.carry, "le fichier retrouvé ne portait aucune donnée : rien à restituer")

        // Une nouvelle découverte ne reproduit rien : ni proposition, ni rapprochement, ni écriture.
        let tables = try dump()
        let again = await discover()
        XCTAssertEqual(again.relocation, .none)
        XCTAssertEqual(try dump(), tables)
        XCTAssertEqual(try proposals(), [])
    }

    func testAConfirmationIsRefusedWithoutWritingWhenTheDepartureIsNoLongerOpen() async throws {
        let (_, _, _, proposal) = try await copiedAndDeleted()
        let copyID = proposal.candidate.photoID
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint),
            .applied(relocationID: proposal.departureID)
        )
        let before = try dump()
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint),
            .refused(.departureNotOpen)
        )
        XCTAssertNil(try store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertEqual(try dump(), before)
    }

    func testWhatWasShownMustStillBeTrueOtherwiseNothingIsWritten() async throws {
        let (_, _, _, proposal) = try await copiedAndDeleted()
        let copyID = proposal.candidate.photoID
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        // Entre l'affichage et le geste, l'utilisateur décide la copie autrement.
        try store.catalog.setDecision(.reject, forPhoto: copyID)
        let before = try dump()
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: .departure, expecting: preview.fingerprint),
            .refused(.changedSinceShown)
        )
        XCTAssertEqual(try dump(), before, "refus : aucune écriture")
        // Relu, l'écran montre la nouvelle situation et exige maintenant un choix.
        let fresh = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertTrue(fresh.needsDecisionChoice)
        XCTAssertNotEqual(fresh.fingerprint, preview.fingerprint)
    }

    func testAnotherLibrariesPhotoIsRefusedAndNothingIsWritten() async throws {
        let (_, _, _, proposal) = try await copiedAndDeleted()
        let other = try TemporaryLibrary(prefix: "culling-proposal-other")
        extraFolders.append(other)
        try other.addImage("x/foreign.jpg", shade: 0.5)
        let otherLibrary = try LibraryAccess(catalog: store.catalog).add(folder: other.root)
        _ = await LibraryDiscovery(catalog: store.catalog, batchSize: 20, observer: SystemFileObserver())
            .runReporting(library: otherLibrary, root: other.root) { _ in }
        let foreign = try XCTUnwrap(store.catalog.photos(inLibrary: otherLibrary.id).first)
        let before = try dump()
        XCTAssertNil(try store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: foreign.id))
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: foreign.id, keeping: nil, expecting: "x"),
            .refused(.otherLibrary)
        )
        XCTAssertEqual(try dump(), before)
        XCTAssertEqual(try store.catalog.relocationAttachCandidates(inLibrary: library.id, matching: "foreign"), [], "la recherche reste dans la bibliothèque")
    }

    // MARK: - Refuser

    func testRefusingIsRememberedAndTheSamePairIsNotProposedAgainAfterANewDiscovery() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted()
        let snapshot = try folder.snapshot()
        XCTAssertTrue(try store.catalog.refuseRelocationProposal(departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID))
        XCTAssertEqual(try proposals(), [])
        XCTAssertEqual(try overview().setAside.map(\.photoID), [one.id], "la photo reste mise à part, intacte")
        XCTAssertEqual(try storedFlag(one.id), PhotoDecision.keep.rawValue)
        XCTAssertEqual(try members(one.id), collections)
        XCTAssertEqual(try folder.snapshot(), snapshot)
        let veto = try store.rawQuery("SELECT * FROM cull_relocation_veto")
        XCTAssertEqual(veto.count, 1)

        await discover()
        await discover()
        XCTAssertEqual(try proposals(), [], "le refus est mémorisé : pas de proposition répétée")
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_relocation_veto"), veto, "un seul refus, pas de doublon")

        // Refuser deux fois ne duplique rien et ne casse rien.
        XCTAssertTrue(try store.catalog.refuseRelocationProposal(departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID))
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_relocation_veto"), veto)
    }

    func testARefusalDoesNotApplyAnymoreWhenTheFileChanges() async throws {
        let (_, _, _, proposal) = try await copiedAndDeleted()
        try store.catalog.refuseRelocationProposal(departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID)
        XCTAssertEqual(try proposals(), [])
        // La copie est déplacée : c'est un autre chemin, donc un autre candidat « tel qu'il est ».
        try FileManager.default.createDirectory(at: folder.url("d"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.url("c/copy.jpg"), to: folder.url("d/copy.jpg"))
        await discover()
        let group = try XCTUnwrap(proposals().first)
        XCTAssertEqual(group.proposals.first?.candidate.path, "d/copy.jpg", "le refus ne vaut que pour le fichier refusé")
    }

    func testRefusingIsPossibleOnlyWhileTheDepartureIsOpenAndNothingIsWrittenOtherwise() async throws {
        let (_, _, _, proposal) = try await copiedAndDeleted()
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID))
        _ = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID, keeping: nil, expecting: preview.fingerprint
        )
        let before = try dump()
        XCTAssertFalse(try store.catalog.refuseRelocationProposal(departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID))
        XCTAssertEqual(try dump(), before)
    }

    // MARK: - Défaire une confirmation

    func testUndoingAConfirmationRestoresTheTwoPhotosAndDoesNotProposeThePairAgain() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted()
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID))
        _ = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: proposal.candidate.photoID, keeping: nil, expecting: preview.fingerprint
        )
        let snapshot = try folder.snapshot()
        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .undone)
        XCTAssertEqual(try folder.snapshot(), snapshot, "défaire ne touche aucun fichier")
        let file = try XCTUnwrap(photo("c/copy.jpg"))
        XCTAssertNotEqual(file.id, one.id, "le fichier redevient une photo sans donnée")
        XCTAssertNil(try store.catalog.decision(forPhoto: file.id))
        XCTAssertEqual(try members(file.id), [])
        XCTAssertEqual(try storedFlag(one.id), PhotoDecision.keep.rawValue, "les données restent avec la photo d'origine")
        XCTAssertEqual(try members(one.id), collections)
        XCTAssertEqual(try overview().setAside.map(\.photoID), [one.id])
        XCTAssertEqual(try proposals(), [], "défaire mémorise un refus : la paire n'est pas reproposée")
    }

    // MARK: - Conflits : jamais d'écrasement silencieux

    func testTwoDifferentDecisionsRequireAnExplicitChoiceAndNothingIsPreselected() async throws {
        let (one, _, _, proposal) = try await copiedAndDeleted(decision: .keep, collections: [])
        let copyID = proposal.candidate.photoID
        try store.catalog.setDecision(.reject, forPhoto: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertTrue(preview.needsDecisionChoice)
        XCTAssertEqual(preview.departureDecision, .keep)
        XCTAssertEqual(preview.candidate.decision, .reject)
        let before = try dump()
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint),
            .refused(.choiceRequired)
        )
        XCTAssertEqual(try dump(), before, "sans choix, rien n'est écrit")
        XCTAssertEqual(try storedFlag(one.id), PhotoDecision.keep.rawValue)
        XCTAssertEqual(try store.catalog.decision(forPhoto: copyID), .reject)
    }

    func testKeepingTheDepartedPhotosDecisionSetsTheOtherAsideAndUndoRestoresBoth() async throws {
        let (one, _, _, proposal) = try await copiedAndDeleted(decision: .keep, collections: [])
        let copyID = proposal.candidate.photoID
        try store.catalog.setDecision(.reject, forPhoto: copyID)
        let rejectRow = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == copyID })
        let keepRow = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: .departure, expecting: preview.fingerprint),
            .applied(relocationID: proposal.departureID)
        )
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        XCTAssertEqual(try store.rawDecisionRows().map(\.photoId), [one.id], "une seule décision reste")
        let entry = try XCTUnwrap(overview().entries.first)
        guard case let .evidence(evidence) = RelocationEvidence.read(entry.evidenceJSON) else { return XCTFail() }
        XCTAssertEqual(evidence.carry?.choice, "departure")
        XCTAssertEqual(evidence.carry?.displacedFromCandidate?.flag, rejectRow.flag, "la décision écartée est enregistrée, pas perdue")

        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .undone)
        let file = try XCTUnwrap(photo("c/copy.jpg"))
        XCTAssertEqual(try store.catalog.decision(forPhoto: file.id), .reject, "la décision écartée est restituée au fichier")
        let restored = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == file.id })
        XCTAssertEqual(restored.updatedAt, rejectRow.updatedAt, "avec sa date d'origine")
        XCTAssertEqual(try storedFlag(one.id), PhotoDecision.keep.rawValue)
        let keepAfter = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        XCTAssertEqual(keepAfter.updatedAt, keepRow.updatedAt)
    }

    func testKeepingTheFilesDecisionMovesItToTheDepartedPhotoAndUndoGivesItBack() async throws {
        let (one, _, _, proposal) = try await copiedAndDeleted(decision: .keep, collections: [])
        let copyID = proposal.candidate.photoID
        try store.catalog.setDecision(.reject, forPhoto: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: .candidate, expecting: preview.fingerprint),
            .applied(relocationID: proposal.departureID)
        )
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .reject)
        XCTAssertEqual(try store.rawDecisionRows().map(\.photoId), [one.id])

        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .undone)
        let file = try XCTUnwrap(photo("c/copy.jpg"))
        XCTAssertEqual(try store.catalog.decision(forPhoto: file.id), .reject, "la décision du fichier lui est rendue")
        XCTAssertEqual(try storedFlag(one.id), PhotoDecision.keep.rawValue, "celle de la photo d'origine aussi")
    }

    func testTheSameDecisionOnBothSidesIsKeptWithoutAnyChoice() async throws {
        let (one, _, _, proposal) = try await copiedAndDeleted(decision: .keep, collections: [])
        let copyID = proposal.candidate.photoID
        try store.catalog.setDecision(.keep, forPhoto: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertFalse(preview.needsDecisionChoice)
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint),
            .applied(relocationID: proposal.departureID)
        )
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        XCTAssertEqual(try store.rawDecisionRows().count, 1)
    }

    func testMembershipsAreUnitedWithoutDuplicatesAndUndoGivesEachSideItsOwnBack() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted(decision: nil, collections: ["A", "B"])
        let copyID = proposal.candidate.photoID
        // Le fichier retrouvé est déjà dans A (commune) et dans C (propre).
        let c = try store.catalog.createManualCollection(libraryID: library.id, name: "C", addingPhotoID: copyID)
        try store.catalog.addPhoto(copyID, toCollection: collections[0])
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        XCTAssertEqual(Set(preview.mergedCollectionNames), ["A", "B", "C"])
        XCTAssertEqual(preview.mergedCollectionNames.count, 3, "sans doublon")
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint),
            .applied(relocationID: proposal.departureID)
        )
        XCTAssertEqual(try members(one.id), (collections + [c.id]).sorted())
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_member WHERE asset_id = \(copyID)"), [], "plus aucune ligne pour l'ancienne photo")

        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .undone)
        let file = try XCTUnwrap(photo("c/copy.jpg"))
        XCTAssertEqual(try members(file.id), [collections[0], c.id].sorted(), "le fichier retrouve ses collections")
        XCTAssertEqual(try members(one.id), collections.sorted(), "la photo d'origine retrouve les siennes")
    }

    func testUndoIsRefusedWithoutWritingWhenTheUserChangedTheMergedDecisionSince() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted(decision: .keep, collections: ["A"])
        let copyID = proposal.candidate.photoID
        try store.catalog.setDecision(.reject, forPhoto: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        _ = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: copyID, keeping: .departure, expecting: preview.fingerprint
        )
        // L'utilisateur modifie ensuite la décision réunie.
        try store.catalog.setDecision(.maybe, forPhoto: one.id)
        var before = try dump()
        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .refused(.decisionChangedSince))
        XCTAssertEqual(try dump(), before, "refus : aucune écriture")
        // Remettre la même valeur ne suffit pas : la date de la décision a changé, ce n'est plus l'état confirmé.
        try store.catalog.setDecision(.keep, forPhoto: one.id)
        before = try dump()
        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .refused(.decisionChangedSince))
        XCTAssertEqual(try dump(), before)
        _ = collections
    }

    func testUndoIsRefusedWhenACollectionWasRemovedSince() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted(decision: nil, collections: ["A"])
        let copyID = proposal.candidate.photoID
        let b = try store.catalog.createManualCollection(libraryID: library.id, name: "B", addingPhotoID: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        _ = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint
        )
        _ = try store.catalog.removePhoto(one.id, fromCollection: b.id)
        let before = try dump()
        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .refused(.dataChangedSince))
        XCTAssertEqual(try dump(), before)
        _ = collections
    }

    func testUndoIsRefusedWhenTheMergedDecisionWasClearedSince() async throws {
        let (one, _, _, proposal) = try await copiedAndDeleted(decision: .keep, collections: [])
        let copyID = proposal.candidate.photoID
        try store.catalog.setDecision(.reject, forPhoto: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        _ = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: copyID, keeping: .departure, expecting: preview.fingerprint
        )
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        // L'utilisateur retire la décision : aucune ligne ne porte de date plus récente, mais l'état a changé.
        try store.catalog.setDecision(nil, forPhoto: one.id)
        let before = try dump()
        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .refused(.dataChangedSince))
        XCTAssertEqual(try dump(), before, "refus : aucune écriture")
    }

    func testUndoIsRefusedWhenACollectionOfTheMergedPhotoWasAddedOrRemovedWithoutADateChange() async throws {
        let (one, collections, _, proposal) = try await copiedAndDeleted(decision: nil, collections: ["A"])
        let copyID = proposal.candidate.photoID
        _ = try store.catalog.createManualCollection(libraryID: library.id, name: "B", addingPhotoID: copyID)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: proposal.departureID, candidatePhotoID: copyID))
        _ = try store.catalog.confirmRelocation(
            departureID: proposal.departureID, candidatePhotoID: copyID, keeping: nil, expecting: preview.fingerprint
        )
        // Retirer une collection que la photo portait déjà avant : état différent de celui de la confirmation.
        _ = try store.catalog.removePhoto(one.id, fromCollection: collections[0])
        let before = try dump()
        XCTAssertEqual(try store.catalog.undoRelocation(id: proposal.departureID), .refused(.dataChangedSince))
        XCTAssertEqual(try dump(), before)
    }

    // MARK: - Volume sans identifiant fiable (HFS+, exFAT, réseau simulés par un observateur de test)

    func testWithoutAnyUsableFileIdentifierARenameIsProposedNeverAppliedAndSaysSo() async throws {
        let observer = NoIdentifierFileObserver()
        func run() async {
            let current = (try? store.catalog.library(id: library.id)) ?? library!
            _ = await LibraryDiscovery(catalog: store.catalog, batchSize: 20, observer: observer)
                .runReporting(library: current, root: folder.root) { _ in }
        }
        await run()
        let one = try decide("a/one.jpg", .keep)
        try FileManager.default.createDirectory(at: folder.url("moved"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.url("a/one.jpg"), to: folder.url("moved/one-renamed.jpg"))
        await run()
        XCTAssertEqual(try overview().entries, [], "sans identifiant utilisable : aucun rapprochement automatique")
        let group = try XCTUnwrap(proposals().first { $0.departure.photoID == one.id })
        XCTAssertEqual(group.proposals.map(\.candidate.path), ["moved/one-renamed.jpg"])
        XCTAssertEqual(group.proposals.first?.reasons, [.sameSizeAndDate(.unavailable)], "l'identifiant est dit indisponible, jamais égal")
        let candidate = try XCTUnwrap(group.proposals.first).candidate.photoID
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: group.departure.id, candidatePhotoID: candidate))
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: group.departure.id, candidatePhotoID: candidate, keeping: nil, expecting: preview.fingerprint),
            .applied(relocationID: group.departure.id)
        )
        XCTAssertEqual(try photo("moved/one-renamed.jpg")?.id, one.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
    }

    // MARK: - Ambiguïtés

    func testSeveralIdenticalCopiesAreAllProposedAndNoneIsChosenForTheUser() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        try copy("a/one.jpg", to: "c/copy-1.jpg")
        try copy("a/one.jpg", to: "c/copy-2.jpg", deleteOriginal: true)
        await discover()
        let group = try XCTUnwrap(proposals().first { $0.departure.photoID == one.id })
        XCTAssertEqual(group.proposals.map(\.candidate.path), ["c/copy-1.jpg", "c/copy-2.jpg"])
        XCTAssertEqual(try overview().entries, [], "aucun n'est choisi à la place de l'utilisateur")
        // Il en confirme un : l'autre reste une photo comme une autre.
        let chosen = group.proposals[1]
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: group.departure.id, candidatePhotoID: chosen.candidate.photoID))
        _ = try store.catalog.confirmRelocation(
            departureID: group.departure.id, candidatePhotoID: chosen.candidate.photoID, keeping: nil, expecting: preview.fingerprint
        )
        XCTAssertEqual(try photo("c/copy-2.jpg")?.id, one.id)
        XCTAssertNotNil(try photo("c/copy-1.jpg"))
        XCTAssertEqual(try proposals(), [])
    }

    func testTwoDeparturesCompetingForTheSameFileAreBothShownWithTheCompetition() async throws {
        await discover()
        // `a/one.jpg` et `a/two.jpg` ont la même taille et la même date (copies l'une de l'autre).
        try copy("a/one.jpg", to: "a/twin.jpg")
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let twin = try decide("a/twin.jpg", .reject)
        try copy("a/one.jpg", to: "c/copy.jpg")
        try FileManager.default.removeItem(at: folder.url("a/one.jpg"))
        try FileManager.default.removeItem(at: folder.url("a/twin.jpg"))
        await discover()
        let groups = try proposals()
        XCTAssertEqual(Set(groups.map(\.departure.photoID)), [one.id, twin.id])
        for group in groups {
            XCTAssertEqual(group.proposals.first?.candidate.path, "c/copy.jpg")
            XCTAssertEqual(group.proposals.first?.competingDepartures, 1, "le fichier est aussi proposé pour l'autre photo")
        }
        // Confirmer pour l'une fait disparaître la proposition de l'autre : le fichier n'existe plus à part.
        let first = try XCTUnwrap(groups.first { $0.departure.photoID == one.id })
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: first.departure.id, candidatePhotoID: first.proposals[0].candidate.photoID))
        _ = try store.catalog.confirmRelocation(
            departureID: first.departure.id, candidatePhotoID: first.proposals[0].candidate.photoID, keeping: nil, expecting: preview.fingerprint
        )
        XCTAssertEqual(try overview().setAside.map(\.photoID), [twin.id], "l'autre photo reste mise à part, intacte")
        XCTAssertEqual(try storedFlag(twin.id), PhotoDecision.reject.rawValue)
        // Le fichier, maintenant rattaché à la première, reste proposé pour l'autre : mais il porte une décision
        // différente, donc un rattachement exigerait un choix explicite, jamais un écrasement.
        let remaining = try XCTUnwrap(proposals().first)
        XCTAssertEqual(remaining.departure.photoID, twin.id)
        XCTAssertEqual(remaining.proposals.first?.candidate.photoID, one.id)
        let second = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: remaining.departure.id, candidatePhotoID: one.id))
        XCTAssertTrue(second.needsDecisionChoice)
    }

    // MARK: - Même chemin, autre fichier

    func testAFileReplacingAnotherPhotosPathIsProposedBySamePathOnly() async throws {
        await discover()
        let one = try decide("a/one.jpg", .keep)
        let two = try decide("a/two.jpg", .reject)
        _ = try FileManager.default.replaceItemAt(folder.url("a/two.jpg"), withItemAt: folder.url("a/one.jpg"))
        await discover()
        let group = try XCTUnwrap(proposals().first { $0.departure.photoID == two.id })
        XCTAssertEqual(group.proposals.map(\.candidate.path), ["a/two.jpg"])
        XCTAssertEqual(group.proposals.first?.reasons, [.samePath])
        XCTAssertEqual(group.proposals.first?.candidate.decision, .keep, "ce fichier est celui de la photo qui a suivi son contenu")
        XCTAssertEqual(try photo("a/two.jpg")?.id, one.id)
        // Le rapprochement manuel de la photo écrasée avec ce fichier serait un vrai conflit : jamais silencieux.
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: group.departure.id, candidatePhotoID: one.id))
        XCTAssertTrue(preview.needsDecisionChoice)
    }

    // MARK: - Rattachement à la main

    func testManualAttachWorksWithoutAnyCommonSignalAndSaysSo() async throws {
        await discover()
        let two = try decide("a/two.jpg", .keep)
        let collection = try store.catalog.createManualCollection(libraryID: library.id, name: "Choix", addingPhotoID: two.id)
        try FileManager.default.removeItem(at: folder.url("a/two.jpg"))
        try folder.addImage("e/retouched-two.jpg", shade: 0.77)
        await discover()
        XCTAssertEqual(try proposals(), [], "rien de commun : aucune proposition")
        let entry = try XCTUnwrap(overview().setAside.first)
        let found = try store.catalog.relocationAttachCandidates(inLibrary: library.id, matching: "retouched")
        XCTAssertEqual(found.map(\.path), ["e/retouched-two.jpg"])
        XCTAssertEqual(try store.catalog.relocationAttachCandidates(inLibrary: library.id, matching: "  "), [])
        let candidate = try XCTUnwrap(found.first)
        let preview = try XCTUnwrap(store.catalog.relocationAttachPreview(departureID: entry.id, candidatePhotoID: candidate.photoID))
        XCTAssertEqual(preview.reasons, [], "aucun signal commun : à dire clairement")
        XCTAssertEqual(
            try store.catalog.confirmRelocation(departureID: entry.id, candidatePhotoID: candidate.photoID, keeping: nil, expecting: preview.fingerprint),
            .applied(relocationID: entry.id)
        )
        XCTAssertEqual(try photo("e/retouched-two.jpg")?.id, two.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: two.id), .keep)
        XCTAssertEqual(try members(two.id), [collection.id])
        let applied = try XCTUnwrap(overview().entries.first)
        guard case let .evidence(evidence) = RelocationEvidence.read(applied.evidenceJSON) else { return XCTFail() }
        XCTAssertEqual(evidence.rule, "manual")
        XCTAssertEqual(try store.catalog.undoRelocation(id: entry.id), .undone)
        XCTAssertEqual(try overview().setAside.map(\.photoID), [two.id])
    }

    func testSearchEscapesWildcardsAndIsBounded() async throws {
        await discover()
        for index in 0 ..< 45 { try folder.addImage("many/img-\(index).jpg", shade: 0.1 + Double(index) / 100) }
        await discover()
        XCTAssertEqual(try store.catalog.relocationAttachCandidates(inLibrary: library.id, matching: "img-").count, RelocationProposalLimits.searchResults)
        XCTAssertEqual(try store.catalog.relocationAttachCandidates(inLibrary: library.id, matching: "%").count, 0, "« % » n'est pas un joker")
        XCTAssertEqual(try store.catalog.relocationAttachCandidates(inLibrary: library.id, matching: "_").count, 0, "« _ » n'est pas un joker")
    }

    // MARK: - Dossier de démonstration (les étapes « copie » et « retouche » font ce qu'elles annoncent)

    func testTheDemoFolderStepsProduceTheAnnouncedProposalAndTheManualCase() async throws {
        let demo = try TemporaryLibrary(prefix: "culling-proposal-demo")
        extraFolders.append(demo)
        try RelocationLibraryFixtures.populate(demo)
        try KeywordFixtures.writeDemoMarker(in: demo)
        let demoLibrary = try LibraryAccess(catalog: store.catalog).add(folder: demo.root)
        func run() async {
            let current = (try? store.catalog.library(id: demoLibrary.id)) ?? demoLibrary
            _ = await LibraryDiscovery(catalog: store.catalog, observer: SystemFileObserver())
                .runReporting(library: current, root: demo.root) { _ in }
        }
        await run()
        let photos = try store.catalog.photos(inLibrary: demoLibrary.id)
        let copied = try XCTUnwrap(photos.first { $0.relativePath == RelocationLibraryFixtures.copiedFrom })
        let retouched = try XCTUnwrap(photos.first { $0.relativePath == RelocationLibraryFixtures.retouchedFrom })
        try store.catalog.setDecision(.keep, forPhoto: copied.id)
        try store.catalog.setDecision(.maybe, forPhoto: retouched.id)

        try RelocationLibraryFixtures.copy(demo)
        try RelocationLibraryFixtures.retouch(demo)
        await run()
        let groups = try store.catalog.relocationProposals(inLibrary: demoLibrary.id)
        XCTAssertEqual(groups.map(\.departure.photoID), [copied.id], "la copie est proposée, la photo retouchée ne l'est pas")
        XCTAssertEqual(groups.first?.proposals.map(\.candidate.path), [RelocationLibraryFixtures.copiedTo])
        XCTAssertEqual(groups.first?.proposals.first?.reasons, [.sameSizeAndDate(.different)])
        let aside = try store.catalog.relocationOverview(inLibrary: demoLibrary.id).setAside
        XCTAssertEqual(Set(aside.map(\.photoID)), [copied.id, retouched.id])
        XCTAssertEqual(try store.catalog.relocationOverview(inLibrary: demoLibrary.id).entries, [])
        // Chaque étape refuse de s'appliquer deux fois.
        XCTAssertThrowsError(try RelocationLibraryFixtures.copy(demo))
        XCTAssertThrowsError(try RelocationLibraryFixtures.retouch(demo))
    }
}
