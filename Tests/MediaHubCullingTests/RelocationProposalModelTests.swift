import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import Darwin
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 008 (livraison 2) vue du modèle réel et de la fenêtre réelle : propositions, confirmation explicite,
/// choix de décision, refus mémorisé, rattachement à la main, textes, disposition. Dossiers, catalogue et
/// préférences temporaires ; aucune touche système. La géométrie prouve la hiérarchie de vues, **pas le rendu
/// graphique** (essai à la main à faire).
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

private actor RelocationProposalGate {
    private var started = false
    private var released = false
    private var finished = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []

    func hold() async {
        started = true
        startWaiters.forEach { $0.resume() }
        startWaiters = []
        if released { return }
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        released = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }

    func markFinished() {
        finished = true
        finishWaiters.forEach { $0.resume() }
        finishWaiters = []
    }

    func waitUntilFinished() async {
        if finished { return }
        await withCheckedContinuation { finishWaiters.append($0) }
    }
}

@MainActor
final class RelocationProposalModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow?
    private var host: NSHostingView<AnyView>?
    private var relocation: RelocationModel { model.relocationModel! }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-proposal-model-\(UUID().uuidString)")
        preferencesName = "culling-test-proposal-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-proposal-model")
        for index in 0 ..< 12 {
            try library.addImage("p/img\(String(format: "%02d", index)).jpg", shade: Double(index) / 20)
        }
    }

    override func tearDown() async throws {
        model?.shutDown()
        if let sheet = window?.attachedSheet { window?.endSheet(sheet) }
        window?.orderOut(nil)
        window = nil
        host = nil
        model = nil
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func ready() async throws -> AppModel {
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
        try XCTSkipUnless(
            made.libraryList.libraries.first?.volumeUUID != nil && SystemFileObserver().rootIdentity(of: library.root).fsKind == .apfs,
            "volume non identifié ou hors APFS sur cette machine : rapprochement non pris en charge ici"
        )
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

    private func decide(_ path: String, _ decision: PhotoDecision) async throws -> Int64 {
        let id = try photoID(path)
        model.selectedPhotoID = id
        switch decision {
        case .keep: model.decide(.keep)
        case .maybe: model.decide(.maybe)
        case .reject: model.decide(.reject)
        }
        await waitUntil { self.model.decisionState.decisions[id] == decision }
        XCTAssertEqual(model.decisionState.decisions[id], decision)
        return id
    }

    private func copyKeepingDate(_ from: String, to: String, deleteOriginal: Bool) throws {
        try FileManager.default.createDirectory(at: library.url(to).deletingLastPathComponent(), withIntermediateDirectories: true)
        guard copyfile(library.url(from).path, library.url(to).path, nil, copyfile_flags_t(COPYFILE_ALL)) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        if deleteOriginal { try FileManager.default.removeItem(at: library.url(from)) }
    }

    /// `p/img03.jpg` copiée en `p/copy03.jpg`, original supprimé, puis actualisation : une proposition.
    private func proposeACopy(_ model: AppModel, decision: PhotoDecision = .keep) async throws -> Int64 {
        let id = try await decide("p/img03.jpg", decision)
        try copyKeepingDate("p/img03.jpg", to: "p/copy03.jpg", deleteOriginal: true)
        await refreshAndWait(model)
        await waitUntil { !self.relocation.relocationProposals.isEmpty }
        return id
    }

    // MARK: - Propositions

    func testACopyIsProposedInTheModelButNothingIsAppliedAndTheNoticeIsNotAnAlert() async throws {
        let model = try await ready()
        let id = try await proposeACopy(model)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        XCTAssertEqual(relocation.relocationProposals.count, 1)
        XCTAssertEqual(group.departure.photoID, id)
        XCTAssertEqual(group.proposals.map(\.candidate.path), ["p/copy03.jpg"])
        XCTAssertEqual(relocation.relocationOverview.entries, [], "rien n'est appliqué sans confirmation")
        XCTAssertNil(model.decisionState.decisions[try photoID("p/copy03.jpg")], "la copie n'a reçu aucune décision")
        XCTAssertNil(model.notice, "ni alerte ni fenêtre modale")
        XCTAssertTrue(RelocationText.proposalNotice(count: 1).contains("Aucune n'a été modifiée"))
    }

    func testConfirmingWithoutConflictAppliesOnlyAfterTheExplicitGestureAndMovesNoFile() async throws {
        let model = try await ready()
        let id = try await proposeACopy(model)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let proposal = try XCTUnwrap(group.proposals.first)
        let snapshot = try library.snapshot()

        relocation.showRelocations()
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: proposal.candidate.photoID)
        let draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertNil(draft.choice, "aucun choix préselectionné")
        XCTAssertTrue(draft.canConfirm, "une seule décision : rien à choisir")
        XCTAssertEqual(relocation.relocationOverview.entries, [], "afficher l'écran ne change rien")

        relocation.cancelRelocationDraft()
        XCTAssertNil(relocation.relocationDraft)
        XCTAssertEqual(relocation.relocationOverview.entries, [], "annuler ne change rien")

        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: proposal.candidate.photoID)
        relocation.confirmRelocationDraft()
        await waitUntil { self.relocation.relocationOverview.entries.count == 1 }
        XCTAssertNil(relocation.relocationDraft)
        XCTAssertEqual(try photoID("p/copy03.jpg"), id)
        await waitUntil { model.decisionState.decisions[id] == .keep }
        XCTAssertEqual(model.decisionState.decisions[id], .keep)
        XCTAssertEqual(try library.snapshot(), snapshot, "aucun fichier déplacé ni modifié")
        await waitUntil { self.relocation.relocationProposals.isEmpty }
        XCTAssertEqual(relocation.relocationProposals, [])
        let entry = try XCTUnwrap(relocation.relocationOverview.entries.first)
        XCTAssertTrue(RelocationText.explanation(of: entry).hasPrefix("Confirmé par vous."))
        XCTAssertTrue(RelocationText.explanation(of: entry).contains("ne prouve pas"))
    }

    func testTwoDifferentDecisionsCannotBeConfirmedUntilTheUserChoosesAndNothingIsOverwritten() async throws {
        let model = try await ready()
        let id = try await proposeACopy(model, decision: .keep)
        let copy = try photoID("p/copy03.jpg")
        model.selectedPhotoID = copy
        model.decide(.reject)
        await waitUntil { model.decisionState.decisions[copy] == .reject }
        relocation.refreshRelocationProposals()
        await waitUntil { self.relocation.relocationProposals.first?.proposals.first?.candidate.decision == .reject }
        let group = try XCTUnwrap(relocation.relocationProposals.first)

        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: copy)
        var draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertTrue(draft.preview.needsDecisionChoice)
        XCTAssertFalse(draft.canConfirm)
        XCTAssertTrue(RelocationText.consequences(of: draft.preview, choice: nil).contains { $0.contains("à choisir") })

        relocation.confirmRelocationDraft()
        XCTAssertNotNil(relocation.relocationDraft, "sans choix, la confirmation ne fait rien")
        XCTAssertNil(relocation.relocationDraft?.refusal, "le geste est inerte : il n'atteint même pas le catalogue")
        XCTAssertEqual(relocation.relocationOverview.entries, [])
        XCTAssertEqual(model.decisionState.decisions[copy], .reject, "rien n'a été écrasé")

        relocation.chooseRelocationDecision(.departure)
        draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertEqual(draft.choice, .departure)
        XCTAssertTrue(draft.canConfirm)
        let lines = RelocationText.consequences(of: draft.preview, choice: .departure)
        XCTAssertTrue(lines.contains { $0.contains("mise de côté") && $0.contains("Défaire la restitue") }, "\(lines)")
        relocation.confirmRelocationDraft()
        await waitUntil { self.relocation.relocationOverview.entries.count == 1 }
        await waitUntil { model.decisionState.decisions[id] == .keep }
        XCTAssertEqual(model.decisionState.decisions[id], .keep)
        XCTAssertNil(relocation.relocationDraft)
    }

    func testWhatChangedAfterTheDisplayIsRefusedReloadedAndTheChoiceMustBeMadeAgain() async throws {
        let model = try await ready()
        _ = try await proposeACopy(model)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let copy = try XCTUnwrap(group.proposals.first).candidate.photoID
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: copy)
        XCTAssertEqual(relocation.relocationDraft?.preview.needsDecisionChoice, false)

        model.selectedPhotoID = copy
        model.decide(.reject)
        await waitUntil { model.decisionState.decisions[copy] == .reject }
        relocation.confirmRelocationDraft()
        let draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertEqual(draft.refusal, .changedSinceShown)
        XCTAssertTrue(draft.preview.needsDecisionChoice, "l'écran a été relu : il montre maintenant le conflit")
        XCTAssertNil(draft.choice)
        XCTAssertEqual(relocation.relocationOverview.entries, [], "rien n'a été écrit")
        XCTAssertTrue(RelocationText.confirmRefusal(.changedSinceShown).contains("Rien n'a été modifié"))
    }

    func testNoWriteGestureActsWhileAReadIsRunning() async throws {
        let model = try await ready()
        _ = try await proposeACopy(model)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let copy = try XCTUnwrap(group.proposals.first).candidate.photoID
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: copy)
        XCTAssertNotNil(relocation.relocationDraft)

        model.refresh()
        XCTAssertNotNil(model.libraryRun.activeRun, "une lecture est en cours (le test n'a pas rendu la main)")
        relocation.confirmRelocationDraft()
        relocation.refuseRelocationProposal(departureID: group.departure.id, candidatePhotoID: copy)
        XCTAssertEqual(relocation.relocationOverview.entries, [], "rien n'est écrit pendant une lecture")
        XCTAssertNotNil(relocation.relocationDraft)
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        XCTAssertEqual(relocation.relocationOverview.entries, [])
        XCTAssertEqual(relocation.relocationProposals.count, 1, "la proposition n'a été ni appliquée ni refusée")
    }

    func testAChoiceAlreadyMadeIsDroppedWhenWhatWasShownChangesAgain() async throws {
        let model = try await ready()
        _ = try await proposeACopy(model, decision: .keep)
        let copy = try photoID("p/copy03.jpg")
        model.selectedPhotoID = copy
        model.decide(.reject)
        await waitUntil { model.decisionState.decisions[copy] == .reject }
        relocation.refreshRelocationProposals()
        await waitUntil { self.relocation.relocationProposals.first?.proposals.first?.candidate.decision == .reject }
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: copy)
        relocation.chooseRelocationDecision(.departure)
        XCTAssertEqual(relocation.relocationDraft?.choice, .departure)

        // Le fichier reçoit une autre décision, toujours différente : ce que l'utilisateur a vu n'est plus vrai.
        model.decide(.maybe)
        await waitUntil { model.decisionState.decisions[copy] == .maybe }
        relocation.confirmRelocationDraft()
        let draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertEqual(draft.refusal, .changedSinceShown)
        XCTAssertNil(draft.choice, "le choix portait sur un état qui n'existe plus : à refaire")
        XCTAssertFalse(draft.canConfirm)
        XCTAssertEqual(draft.preview.candidate.decision, .maybe)
        XCTAssertEqual(relocation.relocationOverview.entries, [])
    }

    func testRefusingIsRememberedAcrossRefreshes() async throws {
        let model = try await ready()
        let id = try await proposeACopy(model)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let proposal = try XCTUnwrap(group.proposals.first)
        relocation.refuseRelocationProposal(departureID: group.departure.id, candidatePhotoID: proposal.candidate.photoID)
        await waitUntil { self.relocation.relocationProposals.isEmpty }
        XCTAssertEqual(relocation.relocationProposals, [])
        XCTAssertEqual(relocation.relocationOverview.setAside.map(\.photoID), [id], "la photo reste mise à part")
        await refreshAndWait(model)
        relocation.refreshRelocationProposals()
        try? await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(relocation.relocationProposals, [], "pas de proposition répétée")
    }

    func testManualAttachGoesThroughSearchThenTheSameConfirmationScreen() async throws {
        let model = try await ready()
        let id = try await decide("p/img04.jpg", .maybe)
        try FileManager.default.removeItem(at: library.url("p/img04.jpg"))
        try library.addImage("q/new-look.jpg", shade: 0.93)
        await refreshAndWait(model)
        await waitUntil { !self.relocation.relocationOverview.setAside.isEmpty }
        XCTAssertEqual(relocation.relocationProposals, [], "rien de commun : aucune proposition")
        let entry = try XCTUnwrap(relocation.relocationOverview.setAside.first)

        relocation.showRelocations()
        relocation.beginRelocationSearch(departureID: entry.id)
        XCTAssertNotNil(relocation.relocationSearch)
        relocation.updateRelocationSearch("new-look")
        XCTAssertEqual(relocation.relocationSearch?.results.map(\.path), ["q/new-look.jpg"])
        relocation.updateRelocationSearch("   ")
        XCTAssertEqual(relocation.relocationSearch?.results, [])
        relocation.updateRelocationSearch("new-look")
        let candidate = try XCTUnwrap(relocation.relocationSearch?.results.first)
        relocation.beginRelocationAttach(departureID: entry.id, candidatePhotoID: candidate.photoID)
        XCTAssertNil(relocation.relocationSearch, "la confirmation remplace la recherche")
        let draft = try XCTUnwrap(relocation.relocationDraft)
        XCTAssertEqual(draft.preview.reasons, [])
        XCTAssertEqual(RelocationText.facts(of: draft.preview), [RelocationText.noFactInCommon])
        XCTAssertEqual(relocation.relocationOverview.entries, [], "rien n'est écrit avant le geste")
        relocation.confirmRelocationDraft()
        await waitUntil { self.relocation.relocationOverview.entries.count == 1 }
        await waitUntil { model.decisionState.decisions[id] == .maybe }
        XCTAssertEqual(try photoID("q/new-look.jpg"), id)
        XCTAssertTrue(RelocationText.explanation(of: try XCTUnwrap(relocation.relocationOverview.entries.first)).hasPrefix("Rattaché à la main par vous."))

        relocation.beginRelocationSearch(departureID: 999)
        relocation.cancelRelocationSearch()
        XCTAssertNil(relocation.relocationSearch)
    }

    func testClosingTheSheetOrChangingLibraryDropsTheDraftWithoutWritingAnything() async throws {
        let model = try await ready()
        _ = try await proposeACopy(model)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let copy = try XCTUnwrap(group.proposals.first).candidate.photoID
        relocation.showRelocations()
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: copy)
        XCTAssertNotNil(relocation.relocationDraft)
        relocation.closeRelocations()
        XCTAssertNil(relocation.relocationDraft)
        XCTAssertNil(relocation.relocationSearch)
        XCTAssertEqual(relocation.relocationOverview.entries, [])
        XCTAssertEqual(relocation.relocationProposals.count, 1, "la proposition reste, non appliquée")
    }

    func testChangingLibraryWhileProposalCalculationIsHeldDropsTheFirstSessionResult() async throws {
        let model = try await ready()
        _ = try await proposeACopy(model)
        let firstLibraryID = try XCTUnwrap(model.selectedLibraryID)
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        let copy = try XCTUnwrap(group.proposals.first).candidate.photoID
        relocation.showRelocations()
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: copy)
        XCTAssertNotNil(relocation.relocationDraft)
        let firstSnapshot = try library.snapshot()

        let gate = RelocationProposalGate()
        let load = relocation.proposalPageLoader
        relocation.proposalPageLoader = { libraryID, groupLimit, candidateLimits, defaultCandidateLimit in
            if libraryID == firstLibraryID { await gate.hold() }
            let page = await load(libraryID, groupLimit, candidateLimits, defaultCandidateLimit)
            if libraryID == firstLibraryID { await gate.markFinished() }
            return page
        }
        relocation.refreshRelocationProposals()
        await gate.waitUntilStarted()

        let second = try TemporaryLibrary(prefix: "culling-proposal-model-other")
        defer { second.remove() }
        try second.addImage("other/only.jpg", shade: 0.7)
        await model.add(folder: second.root)
        let secondLibraryID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertNotEqual(secondLibraryID, firstLibraryID, "le test change réellement de bibliothèque")
        await gate.release()
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.count == 1 }
        await gate.waitUntilFinished()

        XCTAssertFalse(relocation.isRelocationSheetPresented)
        XCTAssertNil(relocation.relocationDraft)
        XCTAssertNil(relocation.relocationSearch)
        XCTAssertNil(relocation.relocationNotice)
        XCTAssertEqual(relocation.relocationProposals, [])
        XCTAssertEqual(relocation.relocationOverview, .empty)
        XCTAssertEqual(try library.snapshot(), firstSnapshot, "le calcul tardif n'écrit rien dans la première bibliothèque")
    }

    // MARK: - Textes

    func testProposalTextsStateTheLimitsAndNeverClaimIdentity() throws {
        var texts: [String] = [
            RelocationText.proposalsHelp, RelocationText.setAsideNoProposalHelp, RelocationText.notProof,
            RelocationText.chooseDecision, RelocationText.chooseRating, RelocationText.noFactInCommon, RelocationText.searchHelp,
            RelocationText.attachUnavailable, RelocationText.proposalNotice(count: 1), RelocationText.proposalNotice(count: 3),
            RelocationText.competing(1), RelocationText.competing(2), RelocationText.hiddenProposals(1), RelocationText.hiddenProposals(5),
        ]
        for cause in [RelocationCause.disappeared, .replaced, nil] {
            for reason in [
                RelocationProposalReason.sameSizeAndDate(.equal), .sameSizeAndDate(.different), .sameSizeAndDate(.unavailable), .samePath,
            ] { texts.append(RelocationText.proposalReason(reason, cause: cause)) }
        }
        let refusals: [RelocationConfirmRefusal] = [
            .departureNotOpen, .candidateNotFound, .otherLibrary, .choiceRequired, .ratingChoiceRequired,
            .changedSinceShown, .identifierInUse,
        ]
        texts += refusals.map(RelocationText.confirmRefusal)
        let preview = RelocationAttachPreview(
            departureID: 1, departurePhotoID: 1, departurePath: "a.jpg", departureDecision: .keep, departureCollectionNames: ["A"],
            candidate: RelocationCandidateInfo(photoID: 2, path: "b.jpg", decision: .reject, collectionNames: ["B"]),
            reasons: [.sameSizeAndDate(.different)], needsDecisionChoice: true, mergedCollectionNames: ["A", "B"], fingerprint: "f"
        )
        for choice in [nil, RelocationDecisionChoice.departure, .candidate] {
            texts += RelocationText.consequences(of: preview, choice: choice)
        }
        texts.append(RelocationText.dataLine(decision: .keep, collections: ["A", "B"]))

        let forbidden = ["reconnue", "fusionn", "à coup sûr", "même image", "prouvé", "certain que", "garanti", "doublon", "écras"]
        for text in texts {
            for word in forbidden where text.lowercased().contains(word) { XCTFail("« \(word) » dans : \(text)") }
        }
        // Une raison n'affirme jamais l'identité : chaque proposition issue de taille et date le dit.
        for comparison in [FileIDComparison.different, .unavailable] {
            XCTAssertTrue(RelocationText.proposalReason(.sameSizeAndDate(comparison), cause: nil).contains("Rien ne prouve"))
        }
        XCTAssertEqual(Set(refusals.map(RelocationText.confirmRefusal)).count, refusals.count, "un texte par refus")
        for refusal in refusals { XCTAssertTrue(RelocationText.confirmRefusal(refusal).hasSuffix("Rien n'a été modifié.")) }
        XCTAssertTrue(RelocationText.proposalsHelp.contains("n'est pas une preuve"))
        XCTAssertTrue(RelocationText.notProof.contains("pas une preuve"))
        // Les conséquences disent ce qui arrive aux décisions, aux collections, et aux fichiers.
        let lines = RelocationText.consequences(of: preview, choice: .candidate)
        XCTAssertTrue(lines.contains { $0.contains("Collections après rattachement : A, B") })
        XCTAssertTrue(lines.contains { $0.contains("Aucun fichier n'est déplacé, renommé ni modifié") })
        XCTAssertTrue(lines.contains { $0.contains("Défaire restitue") })
        XCTAssertEqual(RelocationText.decisionName(nil), "Sans décision")
        XCTAssertEqual(RelocationText.decisionName(.maybe), "À revoir")
        XCTAssertEqual(RelocationText.dataLine(decision: nil, collections: []), "Aucune décision ni collection")
    }

    func testAConfirmedEvidenceIsExplainedFromItsRecordedFactsOnly() {
        func evidence(_ json: String) -> String {
            RelocationText.explanation(of: RelocationEntry(
                id: 1, photoID: 1, state: .applied, fromPath: "a", toPath: "b", resolvedAt: Date(), evidenceJSON: json, isLatestForPhoto: true
            ))
        }
        let base = """
            {"basis":"observed","candidates":1,"kind":"confirmed","mode":"confirmed","observedAt":1,"rule":"R5a",\
            "signals":{"fileID":false,"mtime":true,"size":true},"v":1,\
            "values":{"fileNo":1,"fsKind":"apfs","linkCount":1,"mtimeNs":1,"size":1,"volumeUUID":"V"}}
            """
        let text = evidence(base)
        XCTAssertTrue(text.contains("taille identique"), text)
        XCTAssertTrue(text.contains("identifiant de fichier absent ou différent"), "la limite reste visible : \(text)")
        XCTAssertTrue(text.contains("ne prouve pas"))
        XCTAssertFalse(text.contains("Même fichier sur le disque"), "jamais le texte d'un rapprochement automatique")
        let withCarry = base.replacingOccurrences(
            of: "\"candidates\":1,",
            with: "\"candidates\":1,\"carry\":{\"candidateID\":9,\"choice\":\"departure\",\"displacedFromCandidate\":{\"flag\":\"reject\",\"updatedAt\":1},\"droppedMembers\":[],\"finalDecisionFromCandidate\":false,\"finalMembers\":[1],\"movedMembers\":[{\"addedAt\":1,\"collectionID\":1}]},"
        )
        let carried = evidence(withCarry)
        XCTAssertTrue(carried.contains("une décision a été mise de côté"), carried)
        XCTAssertTrue(carried.contains("1 collection a été réunie"), carried)
        // Un relevé automatique de la livraison 1 garde son texte.
        let automatic = evidence(base.replacingOccurrences(of: "\"kind\":\"confirmed\",", with: "").replacingOccurrences(of: "\"mode\":\"confirmed\"", with: "\"mode\":\"auto\"").replacingOccurrences(of: "R5a", with: "R1"))
        XCTAssertTrue(automatic.hasPrefix("Même fichier sur le disque"), automatic)
    }

    // MARK: - Disposition

    private func mountWindow() async {
        let newWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        let hosting = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        newWindow.contentView = hosting
        newWindow.makeKeyAndOrderFront(nil)
        newWindow.setContentSize(NSSize(width: 1020, height: 640))
        window = newWindow
        host = hosting
        _ = await settle()
    }

    private func measure() -> CGSize? {
        guard let host else { return nil }
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }

    private func settle() async -> CGSize? {
        var last = measure()
        var stable = 0
        let deadline = Date().addingTimeInterval(5)
        while stable < 3, Date() < deadline {
            try? await Task.sleep(nanoseconds: 60_000_000)
            let current = measure()
            stable = current == last ? stable + 1 : 0
            last = current
        }
        return last
    }

    func testTheProposalNoticeTheSheetAndTheConfirmationScreenKeepTheWindowMinimumSize() async throws {
        let model = try await ready()
        await mountWindow()
        let settled = await settle()
        let reference = try XCTUnwrap(settled)
        XCTAssertLessThanOrEqual(reference.width, 1020)
        XCTAssertLessThanOrEqual(reference.height, 640)

        _ = try await proposeACopy(model)
        var settledNow = await settle()
        var size = try XCTUnwrap(settledNow)
        XCTAssertEqual(size, reference, "avis des propositions : la taille minimale a changé")

        relocation.showRelocations()
        await waitUntil { self.window?.attachedSheet != nil }
        XCTAssertNotNil(window?.attachedSheet, "la feuille est présentée avec la section « À rapprocher »")
        let group = try XCTUnwrap(relocation.relocationProposals.first)
        relocation.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: try XCTUnwrap(group.proposals.first).candidate.photoID)
        try? await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNotNil(window?.attachedSheet)
        XCTAssertNotNil(relocation.relocationDraft)
        relocation.closeRelocations()
        await waitUntil { self.window?.attachedSheet == nil }
        XCTAssertNil(window?.attachedSheet)
        settledNow = await settle()
        size = try XCTUnwrap(settledNow)
        XCTAssertEqual(size, reference)
    }
}
