import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Règles de présentation pures : l'état actif ne repose pas sur une couleur,
/// Rejeter reste une croix, et la notation n'est pas une donnée.
final class DecisionChoiceStyleTests: XCTestCase {
    func testTheActiveChoiceIsDistinctWithoutUsingColorAlone() {
        for contrast in [false, true] {
            for differentiate in [false, true] {
                let idle = DecisionChoiceStyle.resolve(
                    isActive: false, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                let active = DecisionChoiceStyle.resolve(
                    isActive: true, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                XCTAssertGreaterThan(active.borderWidth, idle.borderWidth)
                XCTAssertEqual(idle.markHeight, 0)
                XCTAssertGreaterThan(active.markHeight, 0)
                XCTAssertTrue(active.emphasizesLabel)
                XCTAssertFalse(idle.emphasizesLabel)
            }
        }
        let plain = DecisionChoiceStyle.resolve(isActive: true, increasedContrast: false, differentiateWithoutColor: false)
        let shaped = DecisionChoiceStyle.resolve(isActive: true, increasedContrast: false, differentiateWithoutColor: true)
        let contrasted = DecisionChoiceStyle.resolve(isActive: true, increasedContrast: true, differentiateWithoutColor: false)
        XCTAssertGreaterThan(shaped.markHeight, plain.markHeight)
        XCTAssertGreaterThan(contrasted.markHeight, plain.markHeight)
        XCTAssertGreaterThan(
            DecisionChoiceStyle.resolve(isActive: false, increasedContrast: true, differentiateWithoutColor: false).borderWidth,
            DecisionChoiceStyle.resolve(isActive: false, increasedContrast: false, differentiateWithoutColor: false).borderWidth
        )
    }

    func testBoldTextStrengthensEveryLabelAndTheMarkStillSeparatesTheActiveOne() {
        XCTAssertEqual(DecisionChoiceMetrics.labelWeight(active: false, boldText: false), .medium)
        XCTAssertEqual(DecisionChoiceMetrics.labelWeight(active: true, boldText: false), .semibold)
        XCTAssertEqual(DecisionChoiceMetrics.labelWeight(active: false, boldText: true), .bold)
        XCTAssertEqual(DecisionChoiceMetrics.labelWeight(active: true, boldText: true), .bold)
        let active = DecisionChoiceStyle.resolve(isActive: true, increasedContrast: true, differentiateWithoutColor: true)
        let idle = DecisionChoiceStyle.resolve(isActive: false, increasedContrast: true, differentiateWithoutColor: true)
        XCTAssertGreaterThan(active.markHeight, idle.markHeight)
    }

    func testTypeScaleFollowsTheAccessibilitySizes() {
        XCTAssertLessThan(DecisionChoiceMetrics.scale(for: .xSmall), DecisionChoiceMetrics.scale(for: .large))
        XCTAssertGreaterThan(DecisionChoiceMetrics.scale(for: .accessibility3), DecisionChoiceMetrics.scale(for: .xxxLarge))
        XCTAssertGreaterThan(DecisionChoiceMetrics.scale(for: .accessibility5), 2)
    }

    func testRejectStaysACrossAndTheStarsAreNotAScore() {
        XCTAssertEqual(DecisionAction.primaryChoices, [.keep, .maybe, .reject])
        XCTAssertEqual(DecisionAction.keep.symbol, "checkmark")
        XCTAssertEqual(DecisionAction.maybe.symbol, "clock")
        XCTAssertEqual(DecisionAction.reject.symbol, "xmark")
        XCTAssertNotEqual(DecisionAction.reject.symbol, "trash")
        XCTAssertEqual(DecisionAction.clear.shortcut, "U")
        XCTAssertEqual(DecisionRatingCopy.starCount, 5)
        XCTAssertTrue(DecisionRatingCopy.help.contains("JPEG"))
        XCTAssertTrue(DecisionRatingCopy.help.contains("PNG"))
        XCTAssertTrue(DecisionRatingCopy.help.contains("TIFF"))
        XCTAssertTrue(DecisionRatingCopy.help.contains("reste dans Culling"))
        XCTAssertEqual(FileWriteCopy.grantButton, "Choisir le dossier pour autoriser…")
        let panel = FileWriteCopy.grantPanel(libraryName: "Librairie_Amateur")
        XCTAssertFalse(panel.contains("Enregistrer les étoiles dans vos photos ?"))
        XCTAssertTrue(panel.contains("Librairie_Amateur"))
        XCTAssertTrue(panel.contains("sans modifier l'image"))
        XCTAssertTrue(panel.contains("Annuler laisse la note dans Culling"))
        XCTAssertEqual(FileWriteCopy.notesTitle, "Enregistrer les notes dans les photos ?")
        XCTAssertEqual(FileWriteCopy.activateButton, "Activer l'écriture")
        XCTAssertEqual(FileWriteCopy.activateMenu, "Activer l'écriture des notes")
        XCTAssertEqual(FileWriteCopy.deactivateMenu, "Désactiver l'écriture des notes")
        let notes = FileWriteCopy.notesPrompt(libraryName: "Librairie_Amateur")
        XCTAssertTrue(notes.contains("Librairie_Amateur"))
        XCTAssertTrue(notes.contains("sans modifier les pixels ni les autres métadonnées"))
        XCTAssertTrue(notes.contains("notes en attente"))
        let refused = FileWriteCopy.blocked(
            fileName: "IMG.HEIC", reason: .structure,
            detail: "La note Exif n'est pas une valeur modifiable sur place. Rien n'a été écrit."
        )
        XCTAssertTrue(refused.contains("n'a pas été écrite"))
        XCTAssertTrue(refused.contains("La note Exif n'est pas une valeur modifiable sur place. Rien n'a été écrit."))
        XCTAssertEqual(FileWriteCopy.decisionsTitle, "Enregistrer les décisions dans les photos ?")
        XCTAssertEqual(FileWriteCopy.activateDecisionsButton, "Activer l'écriture des décisions")
        XCTAssertEqual(FileWriteCopy.activateDecisionsMenu, "Activer l'écriture des décisions")
        XCTAssertEqual(FileWriteCopy.deactivateDecisionsMenu, "Désactiver l'écriture des décisions")
        let decisions = FileWriteCopy.decisionsPrompt(libraryName: "Librairie_Amateur")
        XCTAssertTrue(decisions.contains("Librairie_Amateur"))
        XCTAssertTrue(decisions.contains("fichiers compatibles"))
        XCTAssertTrue(decisions.contains("sans modifier les pixels ni les autres métadonnées"))
        XCTAssertTrue(decisions.contains("décisions en attente"))
        XCTAssertFalse(decisions.contains("digiKam:PickLabel"))
        XCTAssertFalse(decisions.contains(FileWriteCopy.activateButton))
        XCTAssertTrue(FileWriteCopy.decisionsHelp.contains("digiKam:PickLabel"))
        XCTAssertFalse(FileWriteCopy.notesHelp.contains("digiKam:PickLabel"))
        assertActivationAlert(
            DecisionsWriteAlert.prepared(libraryName: "Librairie_Amateur"),
            title: FileWriteCopy.decisionsTitle,
            body: decisions,
            first: FileWriteCopy.activateDecisionsButton,
            help: FileWriteCopy.decisionsHelp
        )
        assertActivationAlert(
            NotesWriteAlert.prepared(libraryName: "Librairie_Amateur"),
            title: FileWriteCopy.notesTitle,
            body: notes,
            first: FileWriteCopy.activateButton,
            help: FileWriteCopy.notesHelp
        )
        XCTAssertEqual(DecisionRatingCopy.state(nil), "Sans note")
        XCTAssertEqual(DecisionRatingCopy.state(1), "1 étoile")
        XCTAssertEqual(DecisionRatingCopy.state(3), "3 étoiles")
        XCTAssertNil(PhotoRating(0))
        let keep = parts(Theme.nsDecisionTint(.keep))
        let maybe = parts(Theme.nsDecisionTint(.maybe))
        let reject = parts(Theme.nsDecisionTint(.reject))
        XCTAssertGreaterThan(keep.green, keep.red)
        XCTAssertGreaterThan(keep.green, keep.blue)
        XCTAssertGreaterThan(maybe.red, maybe.blue)
        XCTAssertGreaterThan(maybe.green, maybe.blue)
        XCTAssertGreaterThan(reject.red, reject.green)
        XCTAssertGreaterThan(reject.red, reject.blue)
    }

    private func parts(_ color: NSColor) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let converted = color.usingColorSpace(.sRGB) ?? color
        return (converted.redComponent, converted.greenComponent, converted.blueComponent)
    }

    /// Texte simple à l'écran, nom technique seulement dans l'aide, Retour et Échap sur les boutons.
    private func assertActivationAlert(
        _ alert: NSAlert, title: String, body: String, first: String, help: String
    ) {
        XCTAssertEqual(alert.messageText, title)
        XCTAssertEqual(alert.informativeText, body)
        XCTAssertFalse(body.contains("digiKam:PickLabel"))
        XCTAssertEqual(alert.buttons.map(\.title), [first, "Pas maintenant"])
        XCTAssertEqual(alert.buttons[0].keyEquivalent, "\r")
        XCTAssertEqual(alert.buttons[1].keyEquivalent, "\u{1b}")
        XCTAssertEqual(alert.window.accessibilityHelp(), help)
        XCTAssertEqual(alert.buttons.map { $0.accessibilityLabel() }, [first, "Pas maintenant"])
        XCTAssertTrue(alert.buttons.allSatisfy { $0.isEnabled })
    }
}

final class NotePanelPresentationTests: XCTestCase {
    func testFractionNamesAnAbsenceAndCountsANote() {
        XCTAssertEqual(DecisionRatingCopy.fraction(nil), "Sans note")
        XCTAssertEqual(DecisionRatingCopy.fraction(2), "2 / 5")
        XCTAssertEqual(DecisionRatingCopy.storedInCulling, "Notes enregistrées dans Culling")
    }

    func testTheCardAppearsOnlyWhenCullingDiffersFromTheFile() {
        let file = ExternalNote(token: .stars(1), failed: false, source: .file, identity: "stars:1")
        let apart = NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: true, review: nil),
            external: file, conflict: false
        )
        XCTAssertEqual(apart, NoteDifferenceContent(culling: .stars(2), file: .stars(1)))
        XCTAssertTrue(apart?.spoken.contains("Aucune des deux n'a été écrasée.") == true)

        let same = NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: false, review: nil),
            external: ExternalNote(token: .stars(2), failed: false, source: .file, identity: "stars:2"),
            conflict: false
        )
        XCTAssertNil(same)

        let stale = NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: false, review: nil),
            external: ExternalNote(token: .stars(2), failed: false, source: .file, identity: "stars:2"),
            conflict: true
        )
        XCTAssertNil(stale, "un conflit en retard ne dessine pas 2 contre 2")

        let fromFile = NotePanelPresentation.difference(
            displayed: .stars(1, provenance: .file, differs: false, review: nil),
            external: file, conflict: false
        )
        XCTAssertNil(fromFile)
    }

    func testAnUnreadableFileIsWordsAndAClearIsSansNote() {
        let rejected = ExternalNote(token: .rejected, failed: false, source: .file, identity: "rejected")
        let card = NotePanelPresentation.difference(
            displayed: .unrated(provenance: .culling, differs: true, review: .rejected),
            external: rejected, conflict: false
        )
        XCTAssertEqual(card?.culling, .words("Sans note"))
        XCTAssertEqual(card?.file, .words("Rejet dans le fichier"))
    }

    func testAgreeingImageAndSidecarAreNotADifference() {
        let read = FileRatingRead(
            imageToken: .stars(2), imageFailed: false, sidecarToken: .stars(2), sidecarFailed: false
        )
        let external = ExternalRatingRules.external(from: read)
        XCTAssertFalse(ExternalRatingRules.sourcesContradict(read))
        XCTAssertNil(NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: false, review: nil),
            external: external, conflict: true, read: read
        ))
    }

    func testASourceDisagreementShowsEachValueInsteadOfEqualStars() {
        let read = FileRatingRead(
            imageToken: .stars(1), imageFailed: false, sidecarToken: .stars(2), sidecarFailed: false
        )
        let external = ExternalRatingRules.external(from: read)
        let displayed = ExternalRatingRules.display(stars: PhotoRating(2), clearIdentity: nil, external: external)
        let card = NotePanelPresentation.difference(
            displayed: displayed, external: external, conflict: false, read: read
        )
        XCTAssertEqual(card?.leadingTitle, "Image")
        XCTAssertEqual(card?.culling, .stars(1))
        XCTAssertEqual(card?.file, .stars(2))
        XCTAssertEqual(card?.sideTitle, "Sidecar")
        XCTAssertFalse(card?.spoken.contains("Culling, 2 étoiles") == true)
    }

    func testContradictoryOrInvalidFieldsStayWords() {
        XCTAssertEqual(ExternalRatingRules.token(xmp: "2.0", microsoft: nil, acdsee: nil), .invalid)
        let invalid = ExternalNote(token: .invalid, failed: false, source: .file, identity: "invalid")
        let invalidCard = NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: true, review: .invalid),
            external: invalid, conflict: true
        )
        XCTAssertEqual(invalidCard?.file, .words("Note invalide"))
        let contradictory = ExternalNote(
            token: .contradictory, failed: false, source: .file, identity: "contradictory"
        )
        let card = NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: true, review: .contradictory),
            external: contradictory, conflict: true
        )
        XCTAssertEqual(card?.file, .words("Notes contradictoires"))
        XCTAssertNotEqual(card?.file, .stars(2))
    }

    func testTheCardNamesASidecarWhenThatSourceWins() {
        let sidecar = ExternalNote(token: .stars(1), failed: false, source: .sidecar, identity: "stars:1")
        let card = NotePanelPresentation.difference(
            displayed: .stars(2, provenance: .culling, differs: true, review: nil),
            external: sidecar, conflict: true
        )
        XCTAssertEqual(card?.source, .sidecar)
        XCTAssertEqual(card?.sideTitle, "Sidecar")
        XCTAssertEqual(card?.file, .stars(1))
        XCTAssertTrue(card?.spoken.contains("Sidecar") == true)
    }

    func testAVerifiedJournalDoesNotClaimResolutionWhenTheReadDisagrees() {
        let calm = "2 étoiles écrites dans le fichier."
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: calm, kind: .verified, readAgrees: true),
            .lock(DecisionRatingCopy.writtenInFile)
        )
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: calm, kind: .verified, readAgrees: false, source: .file),
            .explanation(DecisionRatingCopy.readDisagrees)
        )
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: calm, kind: .verified, readAgrees: false, source: .sidecar),
            .explanation(DecisionRatingCopy.sidecarKeeps)
        )
        let record = FileWriteRecord(
            assetID: 1, kind: .verified, failureReason: nil, stars: 2, requestedClear: false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil, updatedAt: Date()
        )
        let file = ExternalNote(token: .stars(2), failed: false, source: .file, identity: "stars:2")
        let sidecar = ExternalNote(token: .stars(1), failed: false, source: .sidecar, identity: "stars:1")
        XCTAssertTrue(NotePanelPresentation.readAgrees(record: record, external: file))
        XCTAssertFalse(NotePanelPresentation.readAgrees(record: record, external: sidecar))
    }

    func testStorageUsesTheLockForACalmNoteAndTheFullSentenceOtherwise() {
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: FileWriteCopy.local, kind: nil),
            .lock(DecisionRatingCopy.storedInCulling)
        )
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: FileWriteCopy.local, kind: .local),
            .lock(DecisionRatingCopy.storedInCulling)
        )
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: "4 étoiles écrites dans le fichier.", kind: .verified),
            .lock(DecisionRatingCopy.writtenInFile)
        )
        let diverged = "4 étoiles écrites dans le fichier. La note de Culling est différente."
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: diverged, kind: .verified),
            .explanation(diverged)
        )
        let blocked = FileWriteCopy.blocked(fileName: "a.jpg", reason: .locked, detail: nil)
        XCTAssertEqual(
            NotePanelPresentation.storage(caption: blocked, kind: .failed),
            .explanation(blocked)
        )
    }

    func testTheWriteButtonStaysOutOfTheDifferenceCard() {
        XCTAssertFalse(NotePanelPresentation.showsManualWrite(
            canWrite: true, kind: .pending, failure: nil, hasDifference: true
        ))
        XCTAssertTrue(NotePanelPresentation.showsManualWrite(
            canWrite: true, kind: .pending, failure: nil, hasDifference: false
        ))
        XCTAssertFalse(NotePanelPresentation.showsManualWrite(
            canWrite: true, kind: .verified, failure: nil, hasDifference: false
        ))
        XCTAssertFalse(NotePanelPresentation.showsManualWrite(
            canWrite: true, kind: .failed, failure: .externalChange, hasDifference: false
        ))
        XCTAssertTrue(NotePanelPresentation.showsManualWrite(
            canWrite: true, kind: .failed, failure: .locked, hasDifference: false
        ))
    }
}

/// Fenêtre minimale 1 020 × 640. La colonne d'aperçu fait 340 pt.
/// Le rendu graphique et VoiceOver ne sont pas écoutés : on vérifie la géométrie,
/// les libellés et le fait qu'aucune note n'est écrite.
@MainActor
final class DecisionPresentationTests: XCTestCase {
    private var host: SelectionTestHost!
    private var window: NSWindow!
    private var view: NSHostingView<AnyView>!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        view = NSHostingView(rootView: AnyView(library(accessible: false)))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        view = nil
        host.close()
        host = nil
    }

    func testTheMinimumWindowShowsThreeEqualChoicesAndReservesTheStars() async throws {
        let path = "2024/03/a.jpg"
        try host.select([path])
        let id = try host.id(path)
        settle(view)
        let columns = try TestCatalog.rawQuery(
            "SELECT name FROM pragma_table_info('cull_decision') ORDER BY cid",
            at: host.databaseURL
        ).map { $0[0] }
        XCTAssertEqual(columns, ["asset_id", "flag", "updated_at", "lib_id", "rel_path"])

        assertChoiceRow(in: view, marked: nil)
        XCTAssertEqual(text(DecisionCommandID.state, in: view), "", "« Sans décision » n'est dit qu'une fois, sous les boutons")
        XCTAssertEqual(value(DecisionCommandID.choice(.clear), in: view), DecisionChoiceCopy.notSelected)
        XCTAssertEqual(enabled(DecisionCommandID.choice(.clear), in: view), false, outline(view))
        let untouched = try host.decisions()
        XCTAssertNotEqual(role(DecisionCommandID.rating, in: view), .button, "le groupe n'est pas le bouton")
        XCTAssertTrue(press(DecisionCommandID.star(3), in: view), outline(view))
        await host.waitUntil { self.host.model.ratings[id]?.value == 3 }
        settle(view)
        XCTAssertEqual(untouched, [])
        XCTAssertEqual(host.model.decisions[id], .keep, "la première étoile conserve la photo")
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["keep"])
        XCTAssertEqual(host.model.selectedPhotoID, id, "la note n'avance pas")
        XCTAssertEqual(value(DecisionCommandID.star(3), in: view), DecisionChoiceCopy.selected)
        XCTAssertEqual(value(DecisionCommandID.star(2), in: view), DecisionChoiceCopy.notSelected)
        XCTAssertTrue(text(DecisionCommandID.rating, in: view).contains("3 étoiles"))

        assertChoiceRow(in: view, marked: .keep)
        XCTAssertEqual(text(DecisionCommandID.state, in: view), "", "la ligne « Conservée » disparaît (spec 040)")
        XCTAssertEqual(value("decision-group", in: view), "Conservée", "l'état reste dit, une fois, au groupe de boutons")
        XCTAssertEqual(enabled(DecisionCommandID.choice(.clear), in: view), true, outline(view))
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["keep"])

        XCTAssertTrue(press(DecisionCommandID.choice(.maybe), in: view), outline(view))
        await host.waitUntil { self.host.model.decisions[id] == .maybe }
        settle(view)
        assertChoiceRow(in: view, marked: .maybe)
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["maybe"])

        XCTAssertTrue(press(DecisionCommandID.choice(.reject), in: view), outline(view))
        await host.waitUntil { self.host.model.decisions[id] == .reject }
        settle(view)
        assertChoiceRow(in: view, marked: .reject)
        let rejectLabel = text(DecisionCommandID.choice(.reject), in: view)
        XCTAssertTrue(rejectLabel.contains("X"))
        XCTAssertTrue(rejectLabel.contains("Ne supprime pas"))
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["reject"])

        XCTAssertTrue(press(DecisionCommandID.choice(.clear), in: view), outline(view))
        await host.waitUntil { self.host.model.decisions[id] == nil }
        settle(view)
        assertChoiceRow(in: view, marked: nil)
        XCTAssertEqual(try host.decisions(), [])
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200, "la présentation ne doit pas élargir la fenêtre")
        let visible = strings(in: view).joined(separator: "\n")
        XCTAssertFalse(visible.localizedCaseInsensitiveContains("corbeille"))
        XCTAssertFalse(visible.contains("Garder"))
    }

    /// Sélectionner une photo DÉJÀ marquée (sans appuyer sur le bouton) : l'état et le repère actif suivent.
    func testSelectingAnAlreadyMarkedPhotoShowsItsChoiceAndMark() async throws {
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"]
        let expected: [DecisionAction] = [.keep, .maybe, .reject]
        for (path, action) in zip(paths, expected) {
            try host.select([path])
            host.model.decide(action)
        }
        let ids = try paths.map { try host.id($0) }
        await host.waitUntil {
            ids.indices.allSatisfy { self.host.model.decisions[ids[$0]] == expected[$0].decision }
        }
        for _ in 0..<2 {
            for (path, action) in zip(paths, expected) {
                try host.select(["vrac/g.jpg"])
                settle(view)
                assertChoiceRow(in: view, marked: nil)
                try host.select([path])
                settle(view)
                assertChoiceRow(in: view, marked: action)
                XCTAssertEqual(host.model.selectedDecision, action.decision)
            }
        }
    }

    func testAccessibilitySettingsKeepTheChoicesReadable() async throws {
        let path = "2024/03/b.jpg"
        try host.select([path])
        let id = try host.id(path)
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisions[id] == .keep }
        view.rootView = AnyView(library(accessible: true))
        window.setContentSize(NSSize(width: 1020, height: 640))
        settle(view)
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200, "le grand texte ne doit pas élargir la fenêtre \(outline(view))")
        assertChoiceRow(
            in: view, marked: .keep, minimumButtonHeight: 44,
            readableSize: 15, readableWeight: .bold, minimumMarkHeight: 7, maximumMarkHeight: 9
        )
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["keep"], "les réglages d'accessibilité n'écrivent rien")
    }

    func testAMixedGroupSelectsNothingAndAUniformGroupSelectsOneChoice() async throws {
        let mixed = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"]
        try host.select([mixed[0]])
        host.model.decide(.keep)
        try host.select([mixed[1]])
        host.model.decide(.maybe)
        let ids = try mixed.map { try host.id($0) }
        await host.waitUntil {
            self.host.model.decisions[ids[0]] == .keep && self.host.model.decisions[ids[1]] == .maybe
        }
        let before = try host.decisions()
        try host.select(mixed)
        settle(view)
        XCTAssertEqual(try host.decisions(), before, "afficher le groupe n'écrit rien")
        XCTAssertEqual(
            text("group-state", in: view),
            "Décisions variées : conservées 1 · à revoir 1 · sans décision 1"
        )
        assertChoiceRow(in: view, marked: nil)
        XCTAssertEqual(value(DecisionCommandID.choice(.clear), in: view), DecisionChoiceCopy.notSelected)
        XCTAssertTrue(strings(in: view).contains(GroupActionText.addMenu))
        XCTAssertTrue(strings(in: view).contains { $0.contains("Avance automatique") })

        XCTAssertTrue(press(DecisionCommandID.choice(.reject), in: view), outline(view))
        await host.waitUntil { ids.allSatisfy { self.host.model.decisions[$0] == .reject } }
        settle(view)
        XCTAssertEqual(host.model.selectionCount, 3)
        assertChoiceRow(in: view, marked: .reject)
        XCTAssertEqual(try host.decisions().map { $0[1] }.sorted(), ["reject", "reject", "reject"])

        let undecided = ["vrac/g.jpg", "vrac/h.jpg"]
        try host.select(undecided)
        settle(view)
        XCTAssertEqual(text("group-state", in: view), "", "aucune ligne quand aucune photo n'a de décision (spec 040)")
        XCTAssertEqual(value("decision-group", in: view), "Sans décision")
        assertChoiceRow(in: view, marked: nil)
        XCTAssertEqual(enabled(DecisionCommandID.choice(.clear), in: view), false)
        XCTAssertEqual(value(DecisionCommandID.choice(.keep), in: view), DecisionChoiceCopy.notSelected)
    }

    private func library(accessible: Bool) -> some View {
        let window = LibraryWindow(model: host.model)
            .frame(minWidth: 1020, minHeight: 640)
            .preferredColorScheme(.dark)
        if accessible {
            return AnyView(window
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.legibilityWeight, .bold)
                .environment(\.decisionAccessibilityOverride, DecisionAccessibilityOverride(
                    increasedContrast: true, differentiateWithoutColor: true
                )))
        }
        return AnyView(window)
    }

    private func assertChoiceRow(
        in root: NSView, marked: DecisionAction?, minimumButtonHeight: CGFloat = 36,
        readableSize: CGFloat = 12.5, readableWeight: NSFont.Weight = .semibold,
        minimumMarkHeight: CGFloat = 3, maximumMarkHeight: CGFloat = 5.5,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        revealDecision(in: root)
        guard let keep = rect(DecisionCommandID.choice(.keep), in: root, file: file, line: line),
              let maybe = rect(DecisionCommandID.choice(.maybe), in: root, file: file, line: line),
              let reject = rect(DecisionCommandID.choice(.reject), in: root, file: file, line: line),
              let clear = rect(DecisionCommandID.choice(.clear), in: root, file: file, line: line),
              let rating = rect(DecisionCommandID.rating, in: root, file: file, line: line),
              let advance = rect(DecisionCommandID.advance, in: root, file: file, line: line)
        else { return }
        XCTAssertEqual(keep.width, maybe.width, accuracy: 2, "largeurs inégales \(outline(root))", file: file, line: line)
        XCTAssertEqual(maybe.width, reject.width, accuracy: 2, file: file, line: line)
        XCTAssertGreaterThanOrEqual(keep.width, 70, file: file, line: line)
        XCTAssertGreaterThanOrEqual(keep.height, minimumButtonHeight, file: file, line: line)
        // Spec 040 : « Sans décision » devient une gomme de 32 pt à droite du titre, au-dessus des trois boutons.
        XCTAssertGreaterThanOrEqual(clear.width, 28, "cible minimale de la gomme", file: file, line: line)
        XCTAssertGreaterThanOrEqual(clear.height, 28, "cible minimale de la gomme", file: file, line: line)
        XCTAssertLessThan(clear.width, keep.width, "la gomme reste une commande compacte", file: file, line: line)
        XCTAssertLessThanOrEqual(reject.maxX - keep.minX, 320, file: file, line: line)
        XCTAssertGreaterThanOrEqual(reject.maxX - keep.minX, 220, file: file, line: line)
        XCTAssertLessThanOrEqual(keep.maxX, maybe.minX + 1, file: file, line: line)
        XCTAssertLessThanOrEqual(maybe.maxX, reject.minX + 1, file: file, line: line)
        XCTAssertEqual(keep.midY, maybe.midY, accuracy: 2, file: file, line: line)
        XCTAssertEqual(maybe.midY, reject.midY, accuracy: 2, file: file, line: line)
        XCTAssertTrue(isAbove(clear, keep, flipped: root.isFlipped), "la gomme \(clear) est au-dessus des boutons \(keep)", file: file, line: line)
        XCTAssertTrue(isAbove(keep, rating, flipped: root.isFlipped), "étoiles \(rating) sous les boutons \(keep)", file: file, line: line)
        XCTAssertTrue(isAbove(rating, advance, flipped: root.isFlipped), file: file, line: line)

        for action in DecisionAction.primaryChoices {
            let expected = action == marked ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected
            XCTAssertEqual(value(DecisionCommandID.choice(action), in: root), expected, outline(root), file: file, line: line)
            let spoken = text(DecisionCommandID.choice(action), in: root)
            XCTAssertTrue(spoken.contains(action.label), spoken, file: file, line: line)
            XCTAssertTrue(spoken.contains(action.shortcut), spoken, file: file, line: line)
            let button = rect(DecisionCommandID.choice(action), in: root, file: file, line: line) ?? .zero
            assertReadable(action.label, size: readableSize, weight: readableWeight, inside: button, file: file, line: line)
            // La lettre du raccourci n'est plus sur la face (spec 040) : elle reste dite et en aide.
        }
        let clearSpoken = text(DecisionCommandID.choice(.clear), in: root)
        XCTAssertTrue(clearSpoken.contains("Retirer la décision"), clearSpoken, file: file, line: line)
        let ratingLabel = text(DecisionCommandID.rating, in: root)
        XCTAssertTrue(
            ratingLabel.contains("Sans note") || ratingLabel.contains("étoile"),
            ratingLabel, file: file, line: line
        )
        let announced = value(DecisionCommandID.rating, in: root)
        XCTAssertTrue(
            announced == "Sans note" || announced.contains("étoiles sur 5") || announced.contains("Notes variées"),
            announced, file: file, line: line
        )
        XCTAssertNotEqual(role(DecisionCommandID.rating, in: root), .button, outline(root), file: file, line: line)
        XCTAssertTrue(strings(in: root).contains { $0.contains("Avance automatique") }, outline(root), file: file, line: line)

        let marks = markers(DecisionCommandID.activeMark, in: root).filter { self.frame(of: $0, in: root).height > 1 }
        if let marked {
            guard marks.count == 1, let markView = marks.first else {
                XCTFail("repère actif \(marks.count) \(outline(root))", file: file, line: line)
                return
            }
            let mark = frame(of: markView, in: root)
            let button = rect(DecisionCommandID.choice(marked), in: root, file: file, line: line) ?? .zero
            XCTAssertTrue(
                button.insetBy(dx: -2, dy: -2).contains(CGPoint(x: mark.midX, y: mark.midY)),
                "repère \(mark) hors de \(marked) \(button)",
                file: file, line: line
            )
            XCTAssertGreaterThan(mark.width, mark.height, file: file, line: line)
            XCTAssertGreaterThanOrEqual(mark.height, minimumMarkHeight, file: file, line: line)
            XCTAssertLessThanOrEqual(mark.height, maximumMarkHeight, file: file, line: line)
        } else {
            XCTAssertTrue(marks.isEmpty, "un repère actif sans décision uniforme \(outline(root))", file: file, line: line)
        }
    }

    /// Le mot doit tenir dans le bouton à une taille encore lisible. Le texte SwiftUI
    /// n'est pas un `NSTextField` : on mesure la chaîne avec la police demandée.
    private func assertReadable(
        _ text: String, size: CGFloat, weight: NSFont.Weight, inside container: CGRect,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        let height = (text as NSString).size(withAttributes: [.font: font]).height
        XCTAssertLessThanOrEqual(width, container.width - 8, "« \(text) » (\(width)) ne tient pas dans \(container.width)", file: file, line: line)
        XCTAssertLessThanOrEqual(height, container.height, "« \(text) » est trop haut pour \(container.height)", file: file, line: line)
    }

    private func isAbove(_ upper: CGRect, _ lower: CGRect, flipped: Bool) -> Bool {
        if flipped { return upper.maxY <= lower.minY + 2 }
        return upper.minY + 2 >= lower.maxY
    }

    private func rect(_ identifier: String, in root: NSView, file: StaticString = #filePath, line: UInt = #line) -> CGRect? {
        guard let view = match(identifier, in: root) else {
            XCTFail("\(identifier) introuvable \(outline(root))", file: file, line: line)
            return nil
        }
        let rect = frame(of: view, in: root)
        guard rect.width > 1, rect.height > 1 else {
            XCTFail("\(identifier) \(rect) \(outline(root))", file: file, line: line)
            return nil
        }
        return rect
    }

    private func settle(_ host: NSView) {
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        host.layoutSubtreeIfNeeded()
        revealDecision(in: host)
    }

    /// Le bloc est dans la colonne qui défile : on l'amène au visible avant de lire l'accessibilité.
    private func revealDecision(in root: NSView) {
        root.layoutSubtreeIfNeeded()
        let anchor = match(DecisionCommandID.choice(.keep), in: root)
            ?? match(DecisionCommandID.panel, in: root)
            ?? match("group-panel", in: root)
        if let anchor {
            anchor.scrollToVisible(anchor.bounds)
            root.layoutSubtreeIfNeeded()
        }
    }

    private func frame(of view: NSView, in root: NSView) -> CGRect {
        view.convert(view.bounds, to: root)
    }

    private func center(of view: NSView, in root: NSView) -> CGPoint {
        let rect = frame(of: view, in: root)
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    /// Clic au centre du repère. Le repère laisse passer le coup : c'est le bouton SwiftUI qui le reçoit.
    private func click(_ view: NSView) -> Bool {
        guard let window = view.window else { return false }
        let point = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            )
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return false }
        window.sendEvent(down)
        window.sendEvent(up)
        return true
    }

    @discardableResult
    private func press(_ identifier: String, in root: NSView) -> Bool {
        revealDecision(in: root)
        if let node = semantic(identifier, in: root), !node.isMarker, node.press() { return true }
        guard let marker = match(identifier, in: root) else { return false }
        marker.scrollToVisible(marker.bounds)
        root.layoutSubtreeIfNeeded()
        if click(marker) { return true }
        let area = frame(of: marker, in: root).insetBy(dx: -2, dy: -2)
        guard let button = buttons(in: root).first(where: { area.contains(self.center(of: $0, in: root)) }) else {
            return false
        }
        button.performClick(nil)
        return true
    }

    private func enabled(_ identifier: String, in root: NSView) -> Bool? {
        semantic(identifier, in: root)?.enabled
    }

    private func match(_ identifier: String, in root: NSView) -> NSView? {
        let views = viewMatches(identifier, in: root)
        let markers = views.filter { $0 is LayoutMarker.MarkerView }
        return (markers.isEmpty ? views : markers).max { area($0, in: root) < area($1, in: root) }
    }

    private func markers(_ identifier: String, in root: NSView) -> [NSView] {
        viewMatches(identifier, in: root).filter { $0 is LayoutMarker.MarkerView }
    }

    private func viewMatches(_ identifier: String, in root: NSView) -> [NSView] {
        var found: [NSView] = []
        func walk(_ view: NSView) {
            if view.accessibilityIdentifier() == identifier { found.append(view) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    private func area(_ view: NSView, in root: NSView) -> CGFloat {
        let rect = frame(of: view, in: root)
        return rect.width * rect.height
    }

    /// Lecture figée d'un élément. Les méthodes d'accessibilité ne sont pas sur `NSObject`.
    private struct AccessNode {
        var identifier: String
        var label: String
        var value: String
        var role: NSAccessibility.Role?
        var enabled: Bool
        var isMarker: Bool
        var press: () -> Bool
    }

    /// Élément d'accessibilité du contrôle, pas le repère de disposition qui porte le même identifiant.
    private func semantic(_ identifier: String, in root: NSView) -> AccessNode? {
        let matches = gathered(in: root).filter { $0.identifier == identifier }
        return matches.first { !$0.isMarker && !$0.label.isEmpty }
            ?? matches.first { !$0.label.isEmpty }
            ?? matches.first { !$0.isMarker }
            ?? matches.first
    }

    private func value(_ identifier: String, in root: NSView) -> String {
        semantic(identifier, in: root)?.value ?? ""
    }

    private func text(_ identifier: String, in root: NSView) -> String {
        semantic(identifier, in: root)?.label ?? ""
    }

    private func role(_ identifier: String, in root: NSView) -> NSAccessibility.Role? {
        semantic(identifier, in: root)?.role
    }

    private func strings(in root: NSView) -> [String] {
        var labels = gathered(in: root).map(\.label).filter { !$0.isEmpty }
        func walk(_ view: NSView) {
            if let field = view as? NSTextField, !field.stringValue.isEmpty { labels.append(field.stringValue) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return labels
    }

    private func buttons(in root: NSView) -> [NSButton] {
        var found: [NSButton] = []
        func walk(_ view: NSView) {
            if let button = view as? NSButton { found.append(button) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    private func gathered(in root: NSView) -> [AccessNode] {
        var seen = Set<ObjectIdentifier>()
        var found: [AccessNode] = []
        func visit(_ object: AnyObject) {
            let identity = ObjectIdentifier(object)
            guard seen.insert(identity).inserted else { return }
            if let node = accessNode(object) { found.append(node) }
            if let view = object as? NSView {
                view.subviews.forEach { visit($0) }
                for child in view.accessibilityChildren() ?? [] {
                    guard let child = child as? AnyObject else { continue }
                    visit(child)
                }
            } else if let element = object as? NSAccessibilityElement {
                for child in element.accessibilityChildren() ?? [] {
                    guard let child = child as? AnyObject else { continue }
                    visit(child)
                }
            }
        }
        visit(root)
        return found
    }

    private func accessNode(_ object: AnyObject) -> AccessNode? {
        if let view = object as? NSView {
            return AccessNode(
                identifier: view.accessibilityIdentifier(),
                label: view.accessibilityLabel() ?? "",
                value: accessText(view.accessibilityValue()),
                role: view.accessibilityRole(),
                enabled: (view as? NSControl)?.isEnabled ?? view.isAccessibilityEnabled(),
                isMarker: view is LayoutMarker.MarkerView,
                press: {
                    if let button = view as? NSButton {
                        button.performClick(nil)
                        return true
                    }
                    return view.accessibilityPerformPress()
                }
            )
        }
        if let element = object as? NSAccessibilityElement {
            return AccessNode(
                identifier: element.accessibilityIdentifier() ?? "",
                label: element.accessibilityLabel() ?? "",
                value: accessText(element.accessibilityValue()),
                role: element.accessibilityRole(),
                enabled: element.isAccessibilityEnabled(),
                isMarker: false,
                press: { element.accessibilityPerformPress() }
            )
        }
        return nil
    }

    private func accessText(_ raw: Any?) -> String {
        if let text = raw as? String { return text }
        if let text = raw as? NSString { return text as String }
        return ""
    }

    private func outline(_ root: NSView) -> String {
        let nodes = gathered(in: root)
        var seen = Set<String>()
        let identifiers = nodes.compactMap { node -> String? in
            guard !node.identifier.isEmpty, seen.insert(node.identifier).inserted else { return nil }
            return node.identifier
        }
        let texts = nodes.map(\.label).filter { !$0.isEmpty && $0.count < 80 }
        return "marqueurs \(identifiers.prefix(40)) textes \(texts.prefix(20))"
    }
}
