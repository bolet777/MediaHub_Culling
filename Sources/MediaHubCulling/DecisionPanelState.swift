import CullingCore
import CullingMedia

/// État visible de la zone décision/note (slice 066). Valeur immuable : la vue la rend, sans règle.
///
/// Construit par `single` (une photo) ou `group` (groupe, couple), à partir de faits déjà connus de
/// l'application. Les builders ne lisent ni fichier, ni catalogue, ni `AppModel`.
struct DecisionPanelState: Equatable {
    var active: PhotoDecision?
    var clearSelected = false
    var commandsEnabled: Bool
    var clearEnabled: Bool
    /// Valeur accessible de la décision : « Conservée », « Décisions variées »…
    var decisionAccessibleValue: String
    /// Seulement si les décisions diffèrent (groupe, couple).
    var variedSummary: String?

    var rating: PhotoRating?
    var ratingMixed = false
    /// Dite par VoiceOver quand les notes sont mixtes.
    var ratingCaption: String
    var ratingEnabled: Bool
    /// Ligne d'état compacte de la note ; la différence, la libération et l'écriture passent par elle et par le menu.
    var noteStatus: NoteCompactStatusLine?
    var noteMenuActions: [NoteMenuAction]
    /// Bilan par fichier d'un couple, de la catégorie « note » seulement (FR-033).
    var writeReport: String?
}

/// Gestes du panneau. Les écritures restent déclenchées par les méthodes de l'application.
struct DecisionPanelActions {
    var perform: (DecisionAction) -> Void
    var rate: (PhotoRating?) -> Void
    var noteMenu: (NoteMenuActionID) -> Void
}

extension DecisionPanelState {
    /// Une photo, ou rien de sélectionné.
    static func single(
        decision: PhotoDecision?,
        hasSelection: Bool,
        rating: PhotoRating?,
        ratingCaption: String,
        compact: (status: NoteCompactStatusLine?, actions: [NoteMenuAction])
    ) -> DecisionPanelState {
        DecisionPanelState(
            active: decision,
            commandsEnabled: hasSelection,
            clearEnabled: hasSelection && decision != nil,
            decisionAccessibleValue: DecisionPanel.stateText(decision),
            variedSummary: nil,
            rating: rating,
            ratingCaption: ratingCaption,
            ratingEnabled: hasSelection,
            noteStatus: compact.status,
            noteMenuActions: compact.actions,
            writeReport: nil
        )
    }

    /// Un groupe ou un couple : décision et note de groupe, jamais un statut d'écriture de fichier (FR-027).
    static func group(
        ids: [Int64],
        decisions: [Int64: PhotoDecision],
        ratingKeys: [Int64: Int],
        coupleIdentity: Int64?,
        canRelease: Bool,
        writeReport: String?
    ) -> DecisionPanelState {
        let decision = CompactDecisionState.make(ids: ids, decisions: decisions, coupleIdentity: coupleIdentity)
        let ratings = GroupRatingSummary.make(ids: ids, keys: ratingKeys)
        let caption = groupRatingCaption(ratings)
        return DecisionPanelState(
            active: decision.active,
            commandsEnabled: true,
            clearEnabled: decision.clearEnabled,
            decisionAccessibleValue: decision.accessibleValue,
            variedSummary: decision.variedSummary,
            rating: ratings.uniformRating,
            ratingMixed: !ratings.isUniform && ratings.total > 0,
            ratingCaption: caption,
            ratingEnabled: true,
            noteStatus: NoteCompactPresentation.groupStatus(caption),
            noteMenuActions: NoteCompactPresentation.groupActions(canRelease: canRelease),
            writeReport: writeReport
        )
    }

    /// Phrase mixte, « Vérifier » si tout est à vérifier, sinon le nom de la note commune.
    private static func groupRatingCaption(_ summary: GroupRatingSummary) -> String {
        if let segments = summary.mixedPhraseSegments {
            return CoreModelL10n.groupRatingMixedPhrase(segments)
        }
        if summary.counts[-1] != nil, summary.counts.count == 1 { return L10n.text("GroupActionPanel.verifier") }
        return CoreModelL10n.groupRatingStateName(summary.uniformRating)
    }
}
