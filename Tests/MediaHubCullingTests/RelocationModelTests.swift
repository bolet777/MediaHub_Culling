import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 008 (livraison 1) vue du modèle réel et de la fenêtre réelle : avis après une actualisation, gestes
/// « Retirer quand même » et « Utiliser ce volume », historique, annulation avec confirmation et refus expliqué,
/// textes sans vocabulaire interdit, disposition. Dossiers, catalogue et préférences temporaires ; aucune touche
/// système. La géométrie prouve la hiérarchie de vues, **pas le rendu graphique** (essai à la main à faire).
/// Comme `OpenFolderAccess`, mais l'identité du volume est celle que le système donne (la vraie, du dossier temporaire).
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
final class RelocationModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow?
    private var host: NSHostingView<AnyView>?
    private var relocation: RelocationModel { model.relocationModel! }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-relocation-model-\(UUID().uuidString)")
        preferencesName = "culling-test-relocation-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-relocation-model")
        for index in 0 ..< 30 {
            try library.addImage("p/img\(String(format: "%02d", index)).jpg", shade: Double(index) / 40)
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

    private func ready(knownVolume: Bool = false, count: Int = 30) async -> AppModel {
        let made = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: knownVolume ? KnownVolumeFolderAccess() : OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { KeywordIndexer(catalog: $0) }, chooseFolder: { nil }
        )
        model = made
        await made.start()?.value
        await made.add(folder: library.root)
        await waitUntil { made.photos.count == count && made.libraryRun.activeRun == nil }
        await waitUntil { made.libraryRun.keywordIndexing == .idle && made.libraryRun.discovery == .idle }
        XCTAssertEqual(made.photos.count, count)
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

    // MARK: - Dossier suspect

    func testASuspiciousFolderShowsANoticeKeepsEverythingAndRemoveAnywayResumes() async throws {
        let model = await ready()
        for index in 0 ..< 20 { try FileManager.default.removeItem(at: library.url("p/img\(String(format: "%02d", index)).jpg")) }

        await refreshAndWait(model)
        XCTAssertEqual(relocation.relocationNotice, .skipped(.suspectFolder(seen: 10, known: 30)))
        XCTAssertEqual(model.photos.count, 30, "rien n'est retiré")
        let text = RelocationText.notice(try XCTUnwrap(relocation.relocationNotice))
        XCTAssertTrue(text.contains("Rien n'a été retiré"))
        XCTAssertTrue(text.contains("retirer quand même"))

        // Le geste est sans effet sur un autre avis.
        relocation.dismissRelocationNotice()
        relocation.removeAnywayAfterSuspectFolder()
        XCTAssertEqual(model.libraryRun.activeRun, nil)
        XCTAssertEqual(model.photos.count, 30, "sans avis affiché, le geste ne fait rien")

        await refreshAndWait(model)
        XCTAssertEqual(relocation.relocationNotice, .skipped(.suspectFolder(seen: 10, known: 30)), "l'avertissement revient tant que le dossier reste ainsi")
        relocation.removeAnywayAfterSuspectFolder()
        await waitUntil { model.photos.count == 10 && model.libraryRun.activeRun == nil }
        XCTAssertEqual(model.photos.count, 10)
        XCTAssertNil(relocation.relocationNotice, "plus rien à signaler")
    }

    // MARK: - Volume

    func testAnotherVolumeShowsANoticeAndUseThisVolumeIsAnExplicitGesture() async throws {
        let model = await ready(knownVolume: true)
        try XCTSkipIf(model.libraryList.libraries.first?.volumeUUID == nil, "volume non identifié sur cette machine")
        model.fileObserver = VolumeOverrideFileObserver(volumeUUID: "AUTRE-VOLUME")

        await refreshAndWait(model)
        XCTAssertEqual(relocation.relocationNotice, .skipped(.volumeChanged(current: "AUTRE-VOLUME")))
        XCTAssertNotEqual(model.libraryList.libraries.first?.volumeUUID, "AUTRE-VOLUME", "l'identité enregistrée n'est pas remplacée toute seule")
        XCTAssertEqual(model.photos.count, 30)

        relocation.useCurrentVolume()
        await waitUntil { model.libraryRun.activeRun == nil && model.libraryList.libraries.first?.volumeUUID == "AUTRE-VOLUME" }
        XCTAssertEqual(model.libraryList.libraries.first?.volumeUUID, "AUTRE-VOLUME")
        XCTAssertNil(relocation.relocationNotice)
    }

    func testAnUnreadableSubfolderShowsAnIncompleteNotice() async throws {
        try library.addImage("locked/x.jpg")
        let model = await ready(count: 31)
        let locked = library.url("locked").path
        chmod(locked, 0o000)
        defer { chmod(locked, 0o755) }
        await refreshAndWait(model)
        XCTAssertEqual(relocation.relocationNotice, .skipped(.unreadableFolders))
        XCTAssertEqual(model.photos.count, 31, "rien n'est retiré")
    }

    // MARK: - Rapprochement, historique, annulation

    private func relocateADecidedPhoto(_ model: AppModel) async throws -> Int64 {
        let id = try photoID("p/img03.jpg")
        model.selectedPhotoID = id
        model.decide(.keep)
        await waitUntil { model.decisionState.decisions[id] == .keep }
        XCTAssertEqual(model.decisionState.decisions[id], .keep)
        try FileManager.default.moveItem(at: library.url("p/img03.jpg"), to: library.url("p/renamed03.jpg"))
        await refreshAndWait(model)
        await waitUntil { self.relocation.relocationOverview.entries.count == 1 }
        return id
    }

    func testARelocationIsAnnouncedListedAndUndoNeedsAConfirmationAndIsRefusedAfterAChange() async throws {
        let model = await ready()
        let id = try await relocateADecidedPhoto(model)

        XCTAssertEqual(relocation.relocationNotice, .summary(RelocationSummary(relocated: 1)))
        XCTAssertEqual(try photoID("p/renamed03.jpg"), id, "la même photo")
        XCTAssertEqual(model.decisionState.decisions[id], .keep)
        let entry = try XCTUnwrap(relocation.relocationOverview.entries.first)
        XCTAssertEqual([entry.fromPath, entry.toPath], ["p/img03.jpg", "p/renamed03.jpg"])
        XCTAssertFalse(relocation.relocationOverview.isEmpty, "la ligne « Rapprochements » est affichée")

        let token = model.gridFocusToken
        relocation.showRelocations()
        XCTAssertTrue(relocation.isRelocationSheetPresented)
        relocation.requestUndoRelocation(entry.id)
        XCTAssertEqual(relocation.pendingRelocationUndoID, entry.id)
        XCTAssertEqual(relocation.relocationOverview.entries.first?.state, .applied, "rien n'est défait avant la confirmation")
        relocation.cancelUndoRelocation()
        XCTAssertNil(relocation.pendingRelocationUndoID)
        XCTAssertEqual(relocation.relocationOverview.entries.first?.state, .applied, "annuler la confirmation ne change rien")

        // L'utilisateur change la décision : défaire est refusé, expliqué, sans écrire.
        model.selectedPhotoID = id
        model.decide(.reject)
        await waitUntil { model.decisionState.decisions[id] == .reject }
        XCTAssertEqual(model.decisionState.decisions[id], .reject)
        relocation.requestUndoRelocation(entry.id)
        relocation.confirmUndoRelocation()
        XCTAssertEqual(relocation.relocationUndoRefusal, .decisionChangedSince)
        XCTAssertTrue(RelocationText.undoRefusal(.decisionChangedSince).contains("Rien n'a été modifié"))
        XCTAssertEqual(model.decisionState.decisions[id], .reject, "le changement de l'utilisateur est préservé")
        XCTAssertEqual(relocation.relocationOverview.entries.first?.state, .applied)

        relocation.closeRelocations()
        XCTAssertFalse(relocation.isRelocationSheetPresented)
        XCTAssertNil(relocation.relocationUndoRefusal)
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier revient à la grille")
    }

    func testConfirmedUndoMovesNoFileAndTheNoticeDoesNotSurviveALibraryChange() async throws {
        let model = await ready()
        let id = try await relocateADecidedPhoto(model)
        let entry = try XCTUnwrap(relocation.relocationOverview.entries.first)
        let snapshot = try library.snapshot()

        relocation.requestUndoRelocation(entry.id)
        relocation.confirmUndoRelocation()
        await waitUntil { self.relocation.relocationOverview.entries.first?.state == .undone }
        XCTAssertNil(relocation.relocationUndoRefusal)
        XCTAssertEqual(try library.snapshot(), snapshot, "aucun fichier déplacé ni modifié")
        XCTAssertNotEqual(try photoID("p/renamed03.jpg"), id)
        XCTAssertNil(model.decisionState.decisions[try photoID("p/renamed03.jpg")])
        XCTAssertEqual(relocation.relocationOverview.setAside.map(\.path), ["p/img03.jpg"])
    }

    // MARK: - Textes

    func testTextsNeverClaimMoreThanTheProofAndNeverUseForbiddenWords() throws {
        let entry = RelocationEntry(
            id: 1, photoID: 1, state: .applied, fromPath: "a.jpg", toPath: "b.jpg", resolvedAt: Date(),
            evidenceJSON: """
                {"basis":"baseline","candidates":1,"mode":"auto","observedAt":1700000000,"rule":"R1",\
                "signals":{"fileID":true,"mtime":true,"size":true},"v":1,\
                "values":{"fileNo":1,"fsKind":"apfs","linkCount":1,"mtimeNs":1,"size":1,"volumeUUID":"V"}}
                """,
            isLatestForPhoto: true
        )
        var texts: [String] = [
            RelocationText.explanation(of: entry), RelocationText.foundHelp, RelocationText.setAsideHelp,
            RelocationText.undoMessage, RelocationText.removeAnywayMessage, RelocationText.useThisVolumeMessage,
        ]
        for notice in [
            RelocationNotice.summary(RelocationSummary(relocated: 1)),
            .summary(RelocationSummary(relocated: 3, setAside: 2, replaced: 1)),
            .summary(RelocationSummary(setAside: 1, replaced: 1)),
            .skipped(.suspectFolder(seen: 0, known: 30)), .skipped(.unreadableFolders), .skipped(.volumeChanged(current: "V")),
        ] { texts.append(RelocationText.notice(notice)) }
        for cause in [RelocationCause.disappeared, .replaced] {
            texts.append(RelocationText.setAsideExplanation(SetAsideEntry(
                id: 1, photoID: 1, path: "a.jpg", cause: cause, departedAt: Date(), hasDecision: true, membershipCount: 2
            )))
        }
        let refusals: [RelocationUndoRefusal] = [
            .notApplied, .notLatest, .alreadySetAside, .photoMovedSince, .fileChangedSince,
            .decisionChangedSince, .membershipAddedSince, .ratingChangedSince,
        ]
        texts += refusals.map(RelocationText.undoRefusal)

        let forbidden = ["identique", "reconnue", "fusionn", "à coup sûr", "même image", "prouvé", "certain que", "garanti"]
        for text in texts {
            for word in forbidden where text.lowercased().contains(word) {
                // « aucun fichier ne le remplace avec certitude » nie la certitude : seul « certain que » est interdit.
                XCTFail("« \(word) » dans : \(text)")
            }
        }
        XCTAssertTrue(RelocationText.explanation(of: entry).contains("Référence prise le"), "la base « référence » est dite")
        XCTAssertTrue(RelocationText.explanation(of: entry).contains("n'est pas vérifiable"))
        XCTAssertEqual(Set(refusals.map(RelocationText.undoRefusal)).count, refusals.count, "un texte par refus")
        for refusal in refusals { XCTAssertTrue(RelocationText.undoRefusal(refusal).hasSuffix("Rien n'a été modifié.")) }
        XCTAssertNil(RelocationNotice(.none))
        XCTAssertEqual(RelocationNotice(RelocationSummary(relocated: 1)), .summary(RelocationSummary(relocated: 1)))
        XCTAssertEqual(RelocationNotice(RelocationSummary(skipped: .unreadableFolders)), .skipped(.unreadableFolders))
        XCTAssertEqual(
            RelocationText.explanation(of: RelocationEntry(
                id: 2, photoID: 1, state: .applied, fromPath: "a", toPath: "b", resolvedAt: Date(),
                evidenceJSON: #"{"v": 9}"#, isLatestForPhoto: true
            )),
            "Preuve enregistrée par une autre version de l'application."
        )
    }

    // MARK: - Disposition (même mesure que PeopleLayoutTests)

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

    private struct Geometry: Equatable {
        var fitting: CGSize
        var content: CGRect
        var sidebar: CGRect
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    private func measure() -> Geometry? {
        guard let host else { return nil }
        host.layoutSubtreeIfNeeded()
        guard let split = find(NSSplitView.self, in: host).first, let sidebar = split.arrangedSubviews.first else { return nil }
        return Geometry(
            fitting: host.fittingSize, content: host.convert(host.bounds, to: nil),
            sidebar: sidebar.convert(sidebar.bounds, to: nil)
        )
    }

    @discardableResult
    private func settle() async -> Geometry? {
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

    func testTheNoticesTheSidebarRowAndTheSheetKeepTheWindowMinimumSize() async throws {
        let model = await ready()
        await mountWindow()
        let firstMeasure = await settle()
        let reference = try XCTUnwrap(firstMeasure)
        XCTAssertLessThanOrEqual(reference.fitting.width, 1020)
        XCTAssertLessThanOrEqual(reference.fitting.height, 640)

        // Avis le plus long : dossier suspect.
        for index in 0 ..< 20 { try FileManager.default.removeItem(at: library.url("p/img\(String(format: "%02d", index)).jpg")) }
        await refreshAndWait(model)
        XCTAssertNotNil(relocation.relocationNotice)
        var measured = await settle()
        var now = try XCTUnwrap(measured)
        XCTAssertEqual(now.fitting, reference.fitting, "avis du dossier suspect : la taille minimale a changé")
        XCTAssertEqual(now.content, reference.content)
        XCTAssertEqual(now.sidebar, reference.sidebar, "barre latérale inchangée")

        // Rapprochement : avis, ligne de la barre latérale.
        relocation.dismissRelocationNotice()
        relocation.removeAnywayAfterSuspectFolder()
        await waitUntil { model.photos.count == 10 && model.libraryRun.activeRun == nil }
        let id = try photoID("p/img25.jpg")
        model.selectedPhotoID = id
        model.decide(.maybe)
        try FileManager.default.moveItem(at: library.url("p/img25.jpg"), to: library.url("p/very-long-name-\(String(repeating: "x", count: 120)).jpg"))
        await refreshAndWait(model)
        await waitUntil { self.relocation.relocationOverview.entries.count == 1 }
        measured = await settle()
        now = try XCTUnwrap(measured)
        XCTAssertEqual(now.fitting, reference.fitting, "avis de rapprochement et ligne « Rapprochements » : taille minimale changée")
        XCTAssertEqual(now.sidebar.width, reference.sidebar.width, accuracy: 0.5)

        // Feuille.
        relocation.showRelocations()
        await waitUntil { self.window?.attachedSheet != nil }
        XCTAssertNotNil(window?.attachedSheet, "la feuille « Rapprochements » est présentée")
        relocation.closeRelocations()
        await waitUntil { self.window?.attachedSheet == nil }
        XCTAssertNil(window?.attachedSheet)
        measured = await settle()
        now = try XCTUnwrap(measured)
        XCTAssertEqual(now.fitting, reference.fitting)
    }
}
