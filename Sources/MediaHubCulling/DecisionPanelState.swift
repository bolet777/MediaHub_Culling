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
        let note: (rating: PhotoRating?, mixed: Bool, caption: String)
        if let identity = coupleIdentity, ids.contains(identity) {
            note = coupleNote(identity: identity, ids: ids, keys: ratingKeys)
        } else {
            let ratings = GroupRatingSummary.make(ids: ids, keys: ratingKeys)
            note = (ratings.uniformRating, !ratings.isUniform && ratings.total > 0, groupRatingCaption(ratings))
        }
        let caption = note.caption
        return DecisionPanelState(
            active: decision.active,
            commandsEnabled: true,
            clearEnabled: decision.clearEnabled,
            decisionAccessibleValue: decision.accessibleValue,
            variedSummary: decision.variedSummary,
            rating: note.rating,
            ratingMixed: note.mixed,
            ratingCaption: caption,
            ratingEnabled: true,
            noteStatus: NoteCompactPresentation.groupStatus(caption),
            noteMenuActions: NoteCompactPresentation.groupActions(canRelease: canRelease),
            writeReport: writeReport
        )
    }

    /// Slice 070 : un couple seul montre la note de sa vignette (le JPEG), jamais un état mixte.
    /// Une note différente sur le DNG est dite en texte, les deux fichiers nommés.
    private static func coupleNote(
        identity: Int64, ids: [Int64], keys: [Int64: Int]
    ) -> (rating: PhotoRating?, mixed: Bool, caption: String) {
        let own = keys[identity] ?? 0
        let rating = (1 ... 5).contains(own) ? PhotoRating(own) : nil
        let other = ids.first { $0 != identity }.map { keys[$0] ?? 0 }
        if let other, other != own {
            return (rating, false, CoreModelL10n.coupleRatingDifference(jpeg: coupleLabel(own), dng: coupleLabel(other)))
        }
        if own == -1 { return (nil, false, L10n.text("GroupActionPanel.verifier")) }
        return (rating, false, CoreModelL10n.groupRatingStateName(rating))
    }

    private static func coupleLabel(_ key: Int) -> String {
        if key == -1 { return L10n.text("CapturePairText.ratingToVerify") }
        guard (1 ... 5).contains(key) else { return L10n.text("CapturePairText.ratingNone") }
        return CoreModelL10n.ratingLabel(key)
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
