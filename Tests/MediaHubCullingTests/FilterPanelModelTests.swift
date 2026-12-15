import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 065 : le sous-modèle de session du panneau, sans `AppModel` ni vue. Les règles de phase sont celles de
/// `FilterPanelSessionTests` ; ici, les jetons de focus et les valeurs de retour qui pilotent les effets.
@MainActor
final class FilterPanelModelTests: XCTestCase {
    private var model: FilterPanelModel!
    private var applied: FilterCriteria!

    override func setUp() async throws {
        model = FilterPanelModel()
        applied = FilterCriteria()
        applied.decisions = [.keep]
    }

    func testOpeningCopiesTheAppliedCriteriaAndGivesThePanelTheKeyboardOnce() {
        XCTAssertTrue(model.open(from: applied))
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.draft?.decisions, [.keep])
        XCTAssertEqual(model.focusToken, 1)
        XCTAssertFalse(model.open(from: FilterCriteria()), "une session présente n'est pas recopiée")
        XCTAssertEqual(model.draft?.decisions, [.keep])
        XCTAssertEqual(model.focusToken, 1)
    }

    func testDraftEditsOnlyWhileOpen() {
        model.toggleDecision(.reject)
        XCTAssertNil(model.draft)
        model.open(from: applied)
        model.toggleDecision(.reject)
        model.toggleDecision(.keep)
        model.setStars(.review)
        model.toggleFormat(.jpeg)
        model.setKeyword(["Lieux", "Mer"])
        XCTAssertEqual(model.draft?.decisions, [.reject])
        XCTAssertEqual(model.draft?.stars, .review)
        XCTAssertEqual(model.draft?.formats, [.jpeg])
        XCTAssertEqual(model.draft?.keyword, ["Lieux", "Mer"])
        model.toggleFormat(.jpeg)
        model.setKeyword(nil)
        XCTAssertEqual(model.draft?.formats, [])
        XCTAssertNil(model.draft?.keyword)
    }

    func testAbandonEndsOnlyAnOpenSessionAndReturnsFocusToFiltersOnRequest() {
        XCTAssertFalse(model.abandon(returnFocusToFiltersButton: true))
        XCTAssertEqual(model.filtersButtonFocusToken, 0)
        model.open(from: applied)
        XCTAssertTrue(model.abandon(returnFocusToFiltersButton: true))
        XCTAssertFalse(model.isPresent)
        XCTAssertEqual(model.filtersButtonFocusToken, 1)
        model.open(from: applied)
        XCTAssertTrue(model.abandon(returnFocusToFiltersButton: false))
        XCTAssertEqual(model.filtersButtonFocusToken, 1)
    }

    func testAbandonDoesNotEndAHeldSession() {
        model.open(from: applied)
        model.toggleDecision(.reject)
        _ = model.requestSave(applied: applied)
        XCTAssertFalse(model.abandon(returnFocusToFiltersButton: true))
        XCTAssertTrue(model.isPresent)
    }

    func testFinishEndsAnyPresentSession() {
        XCTAssertFalse(model.finish())
        model.open(from: applied)
        model.follow(viewerOrComparisonOpen: true)
        XCTAssertTrue(model.finish())
        XCTAssertFalse(model.isPresent)
    }

    func testApplyReplacesTheFourFieldsAndEndsTheSession() {
        applied.name = "IMG"
        model.open(from: applied)
        model.toggleDecision(.maybe)
        var criteria = applied!
        XCTAssertTrue(model.apply(to: &criteria))
        XCTAssertEqual(criteria.decisions, [.keep, .maybe])
        XCTAssertEqual(criteria.name, "IMG", "le nom est conservé")
        XCTAssertFalse(model.isPresent)
        XCTAssertFalse(model.apply(to: &criteria), "sans session, rien")
    }

    func testTheViewerHoldsThenRevealsAndOnlyTheRevealGivesTheKeyboard() {
        model.open(from: applied)
        model.follow(viewerOrComparisonOpen: true)
        XCTAssertFalse(model.isOpen)
        XCTAssertTrue(model.isPresent)
        XCTAssertEqual(model.focusToken, 1)
        model.follow(viewerOrComparisonOpen: false)
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.focusToken, 2)
        model.follow(viewerOrComparisonOpen: false)
        XCTAssertEqual(model.focusToken, 2, "rien à révéler : pas de jeton")
    }

    func testThePromptBackToPanelGivesTheKeyboardBack() {
        model.open(from: applied)
        model.toggleDecision(.reject)
        XCTAssertEqual(model.requestSave(applied: applied), .askWhichCriteria)
        XCTAssertTrue(model.isShowingPrompt)
        XCTAssertEqual(model.resolvePrompt(.cancel), .backToPanel)
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.focusToken, 2)
    }

    func testOtherPromptOutcomesDoNotTouchTheKeyboard() {
        model.open(from: applied)
        model.toggleDecision(.reject)
        _ = model.requestSave(applied: applied)
        XCTAssertEqual(model.resolvePrompt(.saveApplied), .openSheetOnApplied)
        XCTAssertEqual(model.focusToken, 1)
    }

    func testAClosedSheetBringsThePanelBackOnlyWhenItHeldTheSession() {
        model.collectionSheetClosed()
        XCTAssertEqual(model.focusToken, 0, "sans session : rien")
        model.open(from: applied)
        XCTAssertEqual(model.requestSave(applied: applied), .openSheet)
        model.collectionSheetClosed()
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.focusToken, 2)
        model.collectionSheetClosed()
        XCTAssertEqual(model.focusToken, 2, "session ouverte : rien")
    }

    func testFailuresBringThePanelBackWithTheSameDraft() {
        model.open(from: applied)
        model.toggleDecision(.reject)
        _ = model.requestSave(applied: applied)
        XCTAssertEqual(model.resolvePrompt(.applyThenSave), .applyThenSave)
        model.applyFailed()
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.draft?.decisions, [.keep, .reject])
        XCTAssertEqual(model.focusToken, 2)

        _ = model.requestSave(applied: applied)
        _ = model.resolvePrompt(.saveApplied)
        model.sheetCouldNotOpen()
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.focusToken, 3)
    }

    func testChangesArePublished() {
        var notified = 0
        let sink = model.objectWillChange.sink { notified += 1 }
        model.open(from: applied)
        model.toggleDecision(.reject)
        withExtendedLifetime(sink) { XCTAssertGreaterThan(notified, 0) }
    }
}
