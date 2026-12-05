import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 026 : transitions pures entre critères appliqués et brouillon du panneau, sans fenêtre ni catalogue
/// (`specs/026-compact-filter-header/contracts/brouillon.md`, table de `data-model.md`).
final class FilterPanelSessionTests: XCTestCase {
    private func applied(name: String = "tour") -> FilterCriteria {
        FilterCriteria(
            decisions: [.keep], stars: .atLeast(4), keyword: ["Lieux", "Architecture"], name: name, formats: [.jpeg]
        )
    }

    private func opened(_ criteria: FilterCriteria? = nil) -> FilterPanelSession {
        var session = FilterPanelSession()
        session.open(from: criteria ?? applied())
        return session
    }

    // MARK: - Ouvrir, éditer

    func testOpeningCopiesTheFourFieldsAndLeavesTheNameOut() {
        let session = opened()
        XCTAssertEqual(session.phase, .open)
        XCTAssertEqual(session.draft?.decisions, [.keep])
        XCTAssertEqual(session.draft?.stars, .atLeast(4))
        XCTAssertEqual(session.draft?.keyword, ["Lieux", "Architecture"])
        XCTAssertEqual(session.draft?.formats, [.jpeg])
        XCTAssertFalse(session.differs(from: applied()), "juste après l'ouverture, le brouillon est identique")
        XCTAssertFalse(session.differs(from: applied(name: "autre")), "le nom appliqué ne participe pas à la comparaison")
    }

    func testEditingTheDraftNeverChangesTheAppliedCriteria() {
        let criteria = applied()
        var session = opened(criteria)
        session.edit { draft in
            draft.decisions.insert(.reject)
            draft.stars = nil
            draft.keyword = nil
            draft.formats = [.heic, .png]
        }
        XCTAssertEqual(criteria, applied(), "les critères appliqués sont une valeur à part")
        XCTAssertTrue(session.differs(from: criteria))
        XCTAssertEqual(session.draft?.decisions, [.keep, .reject])
        XCTAssertEqual(session.phase, .open, "modifier une section laisse la surface ouverte")
    }

    func testOpeningAgainKeepsTheDraftAlreadyBeingEdited() {
        var session = opened()
        session.edit { $0.decisions = [.maybe] }
        session.open(from: applied())
        XCTAssertEqual(session.draft?.decisions, [.maybe], "une session ouverte ne se recopie pas")
    }

    func testEditingWithoutAnOpenSessionDoesNothing() {
        var session = FilterPanelSession()
        session.edit { $0.decisions = [.reject] }
        XCTAssertNil(session.draft)
        XCTAssertEqual(session.phase, .absent)
        var held = opened()
        _ = held.requestSave(applied: {
            var c = applied(); c.formats = []; return c
        }())
        let before = held.draft
        held.edit { $0.decisions = [.reject] }
        XCTAssertEqual(held.draft, before, "pendant le dialogue, le brouillon est tenu, pas modifiable")
    }

    // MARK: - Appliquer, abandonner

    func testApplyingReplacesTheFourFieldsAndKeepsTheName() {
        var session = opened()
        session.edit { draft in
            draft.decisions = [.maybe, .undecided]
            draft.stars = .unrated
            draft.keyword = nil
            draft.formats = [.heic]
        }
        var criteria = applied(name: "nom tapé depuis")
        let changed = session.apply(to: &criteria)
        XCTAssertTrue(changed)
        XCTAssertEqual(criteria.decisions, [.maybe, .undecided])
        XCTAssertEqual(criteria.stars, .unrated)
        XCTAssertNil(criteria.keyword)
        XCTAssertEqual(criteria.formats, [.heic])
        XCTAssertEqual(criteria.name, "nom tapé depuis", "le nom est celui du moment de l'application")
        XCTAssertEqual(session.phase, .absent)
        XCTAssertNil(session.draft)
    }

    func testApplyingAnIdenticalDraftChangesNothingAndClosesThePanel() {
        var session = opened()
        var criteria = applied()
        let before = criteria
        XCTAssertFalse(session.apply(to: &criteria), "pas de changement : la grille ne se recalcule pas")
        XCTAssertEqual(criteria, before)
        XCTAssertEqual(session.phase, .absent)
    }

    func testAbandoningRestoresTheAbsentSessionAndReopeningShowsTheAppliedValues() {
        let criteria = applied()
        var session = opened(criteria)
        session.edit { $0.decisions = [.reject]; $0.formats = [] }
        session.abandon()
        XCTAssertEqual(session.phase, .absent)
        XCTAssertNil(session.draft)
        session.open(from: criteria)
        XCTAssertEqual(session.draft, FilterDraft(criteria), "aucune trace des valeurs abandonnées")
    }

    func testApplyingWithoutASessionNeverRestoresAnAbandonedDraft() {
        var session = opened()
        session.edit { $0.decisions = [.reject] }
        session.abandon()
        var criteria = applied()
        XCTAssertFalse(session.apply(to: &criteria))
        XCTAssertEqual(criteria, applied())
    }

    // MARK: - Gestes immédiats

    func testRemovingAChipWritesTheEffectThenEndsTheSessionSoApplyingCannotRestoreIt() {
        var criteria = applied()
        var session = opened(criteria)
        session.edit { $0.formats = [.heic]; $0.decisions = [.keep, .maybe] }
        // Retirer la pastille « Conserver » : l'effet immédiat actuel, puis la fin de session.
        criteria.decisions.remove(.keep)
        session.finishAfterImmediateGesture()
        XCTAssertEqual(session.phase, .absent)
        XCTAssertNil(session.draft, "le reste du brouillon est abandonné")
        XCTAssertTrue(criteria.decisions.isEmpty)
        XCTAssertEqual(criteria.formats, [.jpeg])
        XCTAssertFalse(session.apply(to: &criteria), "un appliquer ultérieur n'existe plus pour ce brouillon")
        XCTAssertTrue(criteria.decisions.isEmpty, "la condition retirée ne revient pas")
    }

    func testClearAllWritesTheEffectThenEndsTheSessionAndKeepsNothingOfTheDraft() {
        var criteria = applied()
        var session = opened(criteria)
        session.edit { $0.stars = .review }
        criteria = FilterCriteria()
        session.finishAfterImmediateGesture()
        XCTAssertEqual(session.phase, .absent)
        XCTAssertFalse(session.apply(to: &criteria))
        XCTAssertTrue(criteria.isEmpty)
    }

    func testTypingInTheSearchEndsTheSessionWithoutClearingTheNameAlreadyWritten() {
        var criteria = applied(name: "tour")
        var session = opened(criteria)
        session.edit { $0.decisions = [.reject] }
        criteria.name = "tour eiffel"
        session.finishAfterImmediateGesture()
        XCTAssertEqual(session.phase, .absent)
        XCTAssertEqual(criteria.name, "tour eiffel", "le nom déjà écrit reste")
        XCTAssertEqual(criteria.decisions, [.keep], "le reste du brouillon n'a pas été appliqué")
    }

    // MARK: - Enregistrer

    private func differing() -> FilterCriteria { applied() }

    func testSavingWithoutASessionOpensTheSheetAndStaysAbsent() {
        var session = FilterPanelSession()
        XCTAssertEqual(session.requestSave(applied: differing()), .openSheet)
        XCTAssertEqual(session.phase, .absent)
    }

    func testSavingWithAnIdenticalDraftOpensTheSheetAndHoldsTheSession() {
        var session = opened()
        XCTAssertEqual(session.requestSave(applied: applied()), .openSheet)
        XCTAssertEqual(session.phase, .held)
        XCTAssertEqual(session.cover, .sheet)
        XCTAssertEqual(session.draft, FilterDraft(applied()), "ouvrir la feuille ne termine pas la session")
        session.sheetCancelled()
        XCTAssertEqual(session.phase, .open)
    }

    func testSavingWithADifferentDraftAsksAndHoldsTheSessionWithoutApplyingOrAbandoning() {
        let criteria = applied()
        var session = opened(criteria)
        session.edit { $0.decisions = [.reject] }
        let draft = session.draft
        XCTAssertEqual(session.requestSave(applied: criteria), .askWhichCriteria)
        XCTAssertEqual(session.phase, .held)
        XCTAssertEqual(session.cover, .prompt)
        XCTAssertTrue(session.isShowingPrompt)
        XCTAssertEqual(session.draft, draft)
        XCTAssertEqual(criteria, applied(), "ouvrir le dialogue ne change pas les critères appliqués")
    }

    func testPromptCancelAndEscapeBothShowTheSamePanelWithTheSameDraft() {
        var session = opened()
        session.edit { $0.formats = [.png] }
        let draft = session.draft
        _ = session.requestSave(applied: applied())
        XCTAssertEqual(session.resolvePrompt(.cancel), .backToPanel)
        XCTAssertEqual(session.phase, .open)
        XCTAssertEqual(session.draft, draft)
        XCTAssertFalse(session.isShowingPrompt)
    }

    func testPromptSaveAppliedOpensTheSheetOnAppliedCriteriaAndKeepsTheDraft() {
        let criteria = applied()
        var session = opened(criteria)
        session.edit { $0.stars = .unrated }
        let draft = session.draft
        _ = session.requestSave(applied: criteria)
        XCTAssertEqual(session.resolvePrompt(.saveApplied), .openSheetOnApplied)
        XCTAssertEqual(session.phase, .held)
        XCTAssertEqual(session.cover, .sheet)
        XCTAssertEqual(session.draft, draft)
        // Annuler cette feuille : le panneau est rouvert avec le même brouillon.
        session.sheetCancelled()
        XCTAssertEqual(session.phase, .open)
        XCTAssertEqual(session.draft, draft)
        XCTAssertEqual(criteria, applied(), "les critères appliqués n'ont pas changé")
    }

    func testPromptApplyThenSaveAppliesTheDraftAndCancellingTheSheetLeavesTheAppliedCriteria() {
        var criteria = applied()
        var session = opened(criteria)
        session.edit { $0.decisions = [.maybe]; $0.keyword = nil }
        _ = session.requestSave(applied: criteria)
        XCTAssertEqual(session.resolvePrompt(.applyThenSave), .applyThenSave)
        XCTAssertTrue(session.apply(to: &criteria))
        XCTAssertEqual(criteria.decisions, [.maybe])
        XCTAssertNil(criteria.keyword)
        XCTAssertEqual(session.phase, .absent, "Appliquer termine la session")
        // La feuille s'ouvre sur les critères désormais appliqués ; l'annuler ne revient pas en arrière.
        session.sheetCancelled()
        XCTAssertEqual(session.phase, .absent)
        XCTAssertEqual(criteria.decisions, [.maybe], "deux actions successives : les filtres restent appliqués")
    }

    func testAFailedApplyThenSaveReturnsToTheOpenPanelWithTheSameDraft() {
        let criteria = applied()
        var session = opened(criteria)
        session.edit { $0.keyword = ["Styles", "Architecture"] }
        let draft = session.draft
        _ = session.requestSave(applied: criteria)
        XCTAssertEqual(session.resolvePrompt(.applyThenSave), .applyThenSave)
        session.applyFailed()
        XCTAssertEqual(session.phase, .open)
        XCTAssertEqual(session.draft, draft, "aucune écriture partielle, le brouillon reste")
        XCTAssertEqual(criteria, applied())
    }

    func testASuccessfulSaveEndsTheSessionSoTheDraftCannotRecreateTheChips() {
        var criteria = applied()
        var session = opened(criteria)
        session.edit { $0.decisions = [.reject] }
        _ = session.requestSave(applied: criteria)
        XCTAssertEqual(session.resolvePrompt(.saveApplied), .openSheetOnApplied)
        // La collection devient la vue ; `discardFilters` efface les critères et la session.
        criteria = FilterCriteria()
        session.saveSucceeded()
        XCTAssertEqual(session.phase, .absent)
        XCTAssertNil(session.draft)
        XCTAssertFalse(session.apply(to: &criteria))
        XCTAssertTrue(criteria.isEmpty, "le brouillon ne recrée pas les pastilles")
    }

    func testTheSheetCancellationDoesNotResumeAnAbsentSessionOrAPrompt() {
        var session = FilterPanelSession()
        session.sheetCancelled()
        XCTAssertEqual(session.phase, .absent)
        var asking = opened()
        asking.edit { $0.decisions = [.reject] }
        _ = asking.requestSave(applied: applied())
        asking.sheetCancelled()
        XCTAssertEqual(asking.phase, .held, "la feuille n'est pas le dialogue : celui-ci attend son choix")
        XCTAssertEqual(asking.cover, .prompt)
    }

    // MARK: - Vue agrandie et comparaison

    func testAViewerOrComparisonHoldsTheSessionWithoutEmptyingItAndTheReturnShowsThePanelAgain() {
        var session = opened()
        session.edit { $0.decisions = [.reject] }
        let draft = session.draft
        session.hideBehindSurface()
        XCTAssertEqual(session.phase, .held)
        XCTAssertEqual(session.cover, .hidden)
        XCTAssertEqual(session.draft, draft)
        session.revealAfterSurface()
        XCTAssertEqual(session.phase, .open)
        XCTAssertEqual(session.draft, draft)
    }

    func testHidingAndRevealingNeverTouchAnAbsentSessionOrADialog() {
        var session = FilterPanelSession()
        session.hideBehindSurface()
        session.revealAfterSurface()
        XCTAssertEqual(session.phase, .absent)

        var asking = opened()
        asking.edit { $0.decisions = [.reject] }
        _ = asking.requestSave(applied: applied())
        asking.revealAfterSurface()
        XCTAssertEqual(asking.cover, .prompt, "le retour d'une vue agrandie ne ferme pas le dialogue")
        asking.hideBehindSurface()
        XCTAssertEqual(asking.cover, .prompt)
    }

    // MARK: - Brouillon

    func testTheDraftComparisonIgnoresTheNameAndSeesEachOfTheFourFields() {
        let base = applied()
        let draft = FilterDraft(base)
        XCTAssertTrue(draft.isSame(as: base))
        var other = base
        other.name = "autre"
        XCTAssertTrue(draft.isSame(as: other))
        for change in [
            { (c: inout FilterCriteria) in c.decisions = [] },
            { (c: inout FilterCriteria) in c.stars = .review },
            { (c: inout FilterCriteria) in c.keyword = nil },
            { (c: inout FilterCriteria) in c.formats = [.heic] },
        ] {
            var changed = base
            change(&changed)
            XCTAssertFalse(draft.isSame(as: changed))
        }
    }
}
