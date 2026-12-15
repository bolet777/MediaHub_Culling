import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Slice 066 : matrice des états de la zone décision/note, sur les builders purs, sans vue.
final class DecisionPanelStateTests: XCTestCase {
    private let noCompact: (status: NoteCompactStatusLine?, actions: [NoteMenuAction]) = (nil, [])

    private func single(
        decision: PhotoDecision? = nil,
        hasSelection: Bool = true,
        compact: (status: NoteCompactStatusLine?, actions: [NoteMenuAction])? = nil
    ) -> DecisionPanelState {
        DecisionPanelState.single(
            decision: decision, hasSelection: hasSelection,
            rating: PhotoRating(2), ratingCaption: "légende", compact: compact ?? noCompact
        )
    }

    // MARK: - Photo seule

    func testWithoutSelectionEverythingIsInactive() {
        let state = single(hasSelection: false)
        XCTAssertFalse(state.commandsEnabled)
        XCTAssertFalse(state.clearEnabled)
        XCTAssertFalse(state.ratingEnabled)
        XCTAssertNil(state.variedSummary)
        XCTAssertEqual(state.decisionAccessibleValue, DecisionPanel.stateText(nil))
    }

    func testADecidedPhotoActivatesItsChoiceAndTheEraser() {
        let state = single(decision: .keep)
        XCTAssertEqual(state.active, .keep)
        XCTAssertTrue(state.commandsEnabled)
        XCTAssertTrue(state.clearEnabled)
        XCTAssertFalse(state.clearSelected)
        XCTAssertEqual(state.decisionAccessibleValue, DecisionPanel.stateText(.keep))
        XCTAssertFalse(state.ratingMixed)
        XCTAssertNil(state.writeReport)
    }

    func testAnUndecidedPhotoKeepsTheEraserOff() {
        XCTAssertFalse(single(decision: nil).clearEnabled)
    }

    func testTheNoteRowCarriesTheRatingAndTheCompactPresentation() {
        let status = NoteCompactPresentation.groupStatus("statut")
        let actions = NoteCompactPresentation.groupActions(canRelease: true)
        let state = single(compact: (status, actions))
        XCTAssertEqual(state.rating, PhotoRating(2))
        XCTAssertTrue(state.ratingEnabled)
        XCTAssertEqual(state.ratingCaption, "légende")
        XCTAssertEqual(state.noteStatus, status)
        XCTAssertEqual(state.noteMenuActions, actions)
    }

    // MARK: - Groupe et couple

    func testAUniformGroupActivatesItsDecisionAndNote() {
        let state = DecisionPanelState.group(
            ids: [1, 2], decisions: [1: .reject, 2: .reject], ratingKeys: [1: 4, 2: 4],
            coupleIdentity: nil, canRelease: false, writeReport: nil
        )
        XCTAssertEqual(state.active, .reject)
        XCTAssertTrue(state.clearEnabled)
        XCTAssertNil(state.variedSummary)
        XCTAssertEqual(state.rating, PhotoRating(4))
        XCTAssertFalse(state.ratingMixed)
        XCTAssertEqual(state.ratingCaption, CoreModelL10n.groupRatingStateName(PhotoRating(4)))
    }

    func testAMixedGroupSelectsNothingAndSaysSo() {
        let state = DecisionPanelState.group(
            ids: [1, 2, 3], decisions: [1: .keep, 2: .reject], ratingKeys: [1: 5, 2: 2],
            coupleIdentity: nil, canRelease: true, writeReport: nil
        )
        XCTAssertNil(state.active)
        XCTAssertNotNil(state.variedSummary)
        XCTAssertEqual(state.decisionAccessibleValue, L10n.text("CompactDecisionState.decisionsVariees"))
        XCTAssertTrue(state.ratingMixed)
        XCTAssertNil(state.rating)
        let segments = GroupRatingSummary.make(ids: [1, 2, 3], keys: [1: 5, 2: 2]).mixedPhraseSegments
        XCTAssertEqual(state.ratingCaption, CoreModelL10n.groupRatingMixedPhrase(try XCTUnwrap(segments)))
        XCTAssertEqual(state.noteStatus, NoteCompactPresentation.groupStatus(state.ratingCaption))
        XCTAssertEqual(state.noteMenuActions, NoteCompactPresentation.groupActions(canRelease: true))
    }

    func testAGroupWithoutAnyNoteOrDecision() {
        let state = DecisionPanelState.group(
            ids: [1, 2], decisions: [:], ratingKeys: [:],
            coupleIdentity: nil, canRelease: false, writeReport: nil
        )
        XCTAssertEqual(state.ratingCaption, CoreModelL10n.groupRatingStateName(nil))
        XCTAssertFalse(state.ratingMixed)
        XCTAssertFalse(state.clearEnabled)
        XCTAssertNil(state.active)
    }

    func testAGroupAllToVerifySaysVerify() {
        let state = DecisionPanelState.group(
            ids: [1, 2], decisions: [:], ratingKeys: [1: -1, 2: -1],
            coupleIdentity: nil, canRelease: false, writeReport: nil
        )
        XCTAssertEqual(state.ratingCaption, L10n.text("GroupActionPanel.verifier"))
        XCTAssertNil(state.rating)
    }

    func testACoupleAloneKeepsItsOwnDecisionActiveAndCarriesItsReport() {
        let state = DecisionPanelState.group(
            ids: [10, 11], decisions: [10: .keep], ratingKeys: [:],
            coupleIdentity: 10, canRelease: false, writeReport: "bilan"
        )
        XCTAssertEqual(state.active, .keep)
        XCTAssertNotNil(state.variedSummary)
        XCTAssertEqual(state.writeReport, "bilan")
        let asGroup = DecisionPanelState.group(
            ids: [10, 11], decisions: [10: .keep], ratingKeys: [:],
            coupleIdentity: nil, canRelease: false, writeReport: nil
        )
        XCTAssertNil(asGroup.active, "sans couple seul, la règle de groupe s'applique")
    }

    // MARK: - Slice 070 : un couple seul montre la note de sa vignette (le JPEG)

    private func couple(jpeg: Int?, dng: Int?) -> DecisionPanelState {
        var keys: [Int64: Int] = [:]
        if let jpeg { keys[10] = jpeg }
        if let dng { keys[11] = dng }
        return DecisionPanelState.group(
            ids: [10, 11], decisions: [:], ratingKeys: keys,
            coupleIdentity: 10, canRelease: false, writeReport: nil
        )
    }

    func testACoupleShowsTheJPEGRatingAndNamesTheDNGDifference() {
        let state = couple(jpeg: 2, dng: 0)
        XCTAssertEqual(state.rating, PhotoRating(2), "les étoiles de l'inspecteur sont celles de la vignette")
        XCTAssertFalse(state.ratingMixed)
        XCTAssertEqual(
            state.ratingCaption,
            CoreModelL10n.coupleRatingDifference(jpeg: CoreModelL10n.ratingLabel(2), dng: L10n.text("CapturePairText.ratingNone"))
        )
        XCTAssertTrue(state.ratingCaption.contains("JPEG") && state.ratingCaption.contains("DNG"))
        XCTAssertEqual(state.noteStatus?.detailText, state.ratingCaption)
    }

    func testACoupleWithEqualRatingsHasNoDifferenceLine() {
        let state = couple(jpeg: 3, dng: 3)
        XCTAssertEqual(state.rating, PhotoRating(3))
        XCTAssertFalse(state.ratingMixed)
        XCTAssertEqual(state.ratingCaption, CoreModelL10n.groupRatingStateName(PhotoRating(3)))
    }

    func testACoupleWhoseDNGAloneIsRatedShowsNoStarLikeItsThumbnail() {
        let state = couple(jpeg: nil, dng: 4)
        XCTAssertNil(state.rating)
        XCTAssertFalse(state.ratingMixed)
        XCTAssertEqual(
            state.ratingCaption,
            CoreModelL10n.coupleRatingDifference(jpeg: L10n.text("CapturePairText.ratingNone"), dng: CoreModelL10n.ratingLabel(4))
        )
    }

    func testACoupleWhoseJPEGIsToVerifySaysVerify() {
        let same = couple(jpeg: -1, dng: -1)
        XCTAssertNil(same.rating)
        XCTAssertFalse(same.ratingMixed)
        XCTAssertEqual(same.ratingCaption, L10n.text("GroupActionPanel.verifier"))
        let differs = couple(jpeg: -1, dng: 2)
        XCTAssertNil(differs.rating)
        XCTAssertTrue(differs.ratingCaption.contains("DNG"))
    }

    func testSeveralEntriesKeepTheGroupRule() {
        let state = DecisionPanelState.group(
            ids: [10, 11, 12], decisions: [:], ratingKeys: [10: 2, 11: 0, 12: 2],
            coupleIdentity: nil, canRelease: false, writeReport: nil
        )
        XCTAssertNil(state.rating)
        XCTAssertTrue(state.ratingMixed)
    }
}
