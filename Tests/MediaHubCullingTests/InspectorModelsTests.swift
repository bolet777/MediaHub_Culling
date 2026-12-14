import CullingCore
@testable import MediaHubCulling
import XCTest

/// Valeurs de présentation de l'inspecteur (data-model.md) : aucune vue, aucune fenêtre.
final class InspectorModelsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
    }

    func testContextFollowsTheSelection() {
        XCTAssertEqual(InspectorContext.resolve(selectionCount: 1, isCoupleEntry: false, linkedSeparated: false), .single)
        XCTAssertEqual(InspectorContext.resolve(selectionCount: 1, isCoupleEntry: true, linkedSeparated: false), .couple)
        XCTAssertEqual(InspectorContext.resolve(selectionCount: 1, isCoupleEntry: false, linkedSeparated: true), .separatedMember)
        XCTAssertEqual(InspectorContext.resolve(selectionCount: 3, isCoupleEntry: true, linkedSeparated: false), .group)
        // Un couple groupé a deux fichiers cibles et suit les règles de groupe.
        XCTAssertTrue(InspectorContext.couple.usesGroupRules(targetCount: 2))
        XCTAssertFalse(InspectorContext.single.usesGroupRules(targetCount: 1))
        XCTAssertTrue(InspectorContext.group.usesGroupRules(targetCount: 5))
    }

    func testDecisionStateActiveOnlyWhenAllAgree() {
        let same = CompactDecisionState.make(ids: [1, 2], decisions: [1: .keep, 2: .keep])
        XCTAssertEqual(same.active, .keep)
        XCTAssertNil(same.variedSummary)
        XCTAssertEqual(same.accessibleValue, "Conservée")
        XCTAssertTrue(same.clearEnabled)

        let varied = CompactDecisionState.make(ids: [1, 2], decisions: [1: .keep])
        XCTAssertNil(varied.active, "aucun bouton actif quand les décisions diffèrent")
        XCTAssertEqual(varied.variedSummary, "Décisions variées : conservées 1 · sans décision 1")
        XCTAssertEqual(varied.accessibleValue, "Décisions variées")
        XCTAssertTrue(varied.clearEnabled)

        let none = CompactDecisionState.make(ids: [1], decisions: [:])
        XCTAssertNil(none.active)
        XCTAssertNil(none.variedSummary)
        XCTAssertEqual(none.accessibleValue, "Sans décision")
        XCTAssertFalse(none.clearEnabled, "rien à retirer")

        let single = CompactDecisionState.make(ids: [1], decisions: [1: .reject])
        XCTAssertEqual(single.active, .reject)
        XCTAssertEqual(single.accessibleValue, "Rejetée")
    }

    /// Prise JPEG + DNG sélectionnée seule : la décision de la prise reste visible quand l'autre fichier diffère.
    func testSingleCoupleWithDifferingFilesKeepsTheIdentityDecisionActive() {
        let jpegOnly = CompactDecisionState.make(ids: [1, 2], decisions: [1: .keep], coupleIdentity: 1)
        XCTAssertEqual(jpegOnly.active, .keep, "le bouton de la décision de la prise est actif")
        XCTAssertEqual(jpegOnly.variedSummary, "Décisions variées : conservées 1 · sans décision 1", "l'écart reste dit")
        XCTAssertEqual(jpegOnly.accessibleValue, "Décisions variées")
        XCTAssertTrue(jpegOnly.clearEnabled)

        let opposed = CompactDecisionState.make(ids: [1, 2], decisions: [1: .maybe, 2: .reject], coupleIdentity: 1)
        XCTAssertEqual(opposed.active, .maybe)

        let dngOnly = CompactDecisionState.make(ids: [1, 2], decisions: [2: .keep], coupleIdentity: 1)
        XCTAssertNil(dngOnly.active, "la prise n'a pas de décision : comme la vignette, aucun bouton actif")
        XCTAssertNotNil(dngOnly.variedSummary)

        let group = CompactDecisionState.make(ids: [1, 2, 3, 4], decisions: [1: .keep], coupleIdentity: nil)
        XCTAssertNil(group.active, "plusieurs entrées : la règle de groupe ne change pas")

        let agreeing = CompactDecisionState.make(ids: [1, 2], decisions: [1: .reject, 2: .reject], coupleIdentity: 1)
        XCTAssertEqual(agreeing.active, .reject)
        XCTAssertNil(agreeing.variedSummary)
    }

    func testMemberPickerValue() {
        let jpeg = MemberPickerState(visible: true, consulted: .jpeg, jpegAvailable: true, dngAvailable: true)
        XCTAssertEqual(jpeg.accessibleValue, "Consulté : JPEG")
        let dng = MemberPickerState(visible: true, consulted: .dng, jpegAvailable: true, dngAvailable: false)
        XCTAssertEqual(dng.accessibleValue, "Consulté : DNG")
    }

    func testInfoLineAndAvailabilityNeverSayPresent() {
        let date = Date(timeIntervalSince1970: 1_796_600_000)
        let text = PreviewInfoLine.date(date)
        XCTAssertTrue(text.contains("déc."), text)
        XCTAssertNil(InspectorHeaderModel.availability(.present), "« présent » n'est jamais écrit")
        XCTAssertEqual(InspectorHeaderModel.availability(.unreadable), "illisible")
        XCTAssertEqual(InspectorHeaderModel.availability(.unavailable), "indisponible")
    }

    func testHeaderMenuLabelsAndEmptyMenu() {
        var header = InspectorHeaderModel(
            title: "IMG", badge: nil, filesLabel: nil, subtitle: nil, availabilityMessage: nil,
            fileDetails: [], menuActions: []
        )
        XCTAssertTrue(header.menuActions.isEmpty, "un menu vide n'est pas affiché")
        XCTAssertEqual(header.menuLabel, "Actions du fichier")
        header.badge = CoreModelL10n.capturePair(.badge)
        header.menuActions = [.showSeparately]
        XCTAssertEqual(header.menuLabel, "Actions du couple")
        XCTAssertEqual(InspectorHeaderModel.MenuAction.regroup.title, CoreModelL10n.capturePair(.regroup))
    }

    @MainActor
    func testGroupSubtitle() {
        XCTAssertEqual(AppModel.groupSubtitle(selection: 3, targets: 3), "Photo principale · 3 photos sélectionnées")
        XCTAssertEqual(AppModel.groupSubtitle(selection: 3, targets: 4), "Photo principale · 3 photos sélectionnées · 4 fichiers")
    }

    func testFoldKeepsFileDetailsAcrossPhotos() {
        var fold = EtatDepliage()
        XCTAssertFalse(fold.fileDetailsOpen)
        fold.fileDetailsOpen = true
        let other = fold
        XCTAssertTrue(other.fileDetailsOpen)
        XCTAssertEqual(EtatDepliage().technicalOpen, false, "les autres défauts sont inchangés")
    }

    func testNoteGroupActionsHaveNoFileWriteEntry() {
        let actions = NoteCompactPresentation.groupActions(canRelease: true)
        XCTAssertEqual(actions.map(\.id), [.clearGroupNote, .releaseFileNote])
        XCTAssertEqual(NoteCompactPresentation.groupActions(canRelease: false).map(\.id), [.clearGroupNote])
        let forbidden: Set<NoteMenuActionID> = [.writeFile, .retryWrite, .cancelWrite, .activateWrite, .grantFolder]
        XCTAssertTrue(Set(actions.map(\.id)).isDisjoint(with: forbidden))
        XCTAssertFalse(NoteCompactPresentation.groupStatus("Notes identiques").needsAttention)
    }
}
