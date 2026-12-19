import CullingCore
import SwiftUI

/// Identifiants stables du bloc de décision, partagés par une photo et par un groupe.
enum DecisionCommandID {
    static let panel = "decision-panel"
    static let state = "decision-state"
    static let bar = "decision-command-bar"
    static let rating = "decision-rating-slot"
    static let clearRating = "decision-rating-clear"
    static let releaseRating = "decision-rating-release"
    static let provenance = "decision-rating-provenance"
    static let fileWriteState = "decision-file-write-state"
    static let fileWrite = "decision-file-write"
    static let fileRestore = "decision-file-restore"
    static let fileGrant = "decision-file-grant"
    static let noteDifference = "note-difference"
    static let resolve = "decision-rating-resolve"
    static let noteOptionsMenu = "note-options-menu"
    static let noteInfo = "note-info-button"
    static let noteStatus = "note-compact-status"
    static let advance = "decision-advance"

    static func star(_ rank: Int) -> String { "decision-rating-star-\(rank)" }
    static let activeMark = "decision-active-mark"

    static func choice(_ action: DecisionAction) -> String {
        switch action {
        case .keep: return "decision-choice-keep"
        case .maybe: return "decision-choice-maybe"
        case .reject: return "decision-choice-reject"
        case .clear: return "decision-choice-clear"
        }
    }
}

/// Trois grands boutons de même largeur, « Sans décision », puis les étoiles.
/// Aucune de ces vues n'écrit autre chose que l'action de décision qu'on lui donne.
struct DecisionCommandBar: View {
    /// État visible, construit par `DecisionPanelState.single` ou `.group` (slice 066).
    var state: DecisionPanelState
    var actions: DecisionPanelActions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(CompactDecisionState.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                DecisionClearCommand(
                    isSelected: state.clearSelected,
                    isEnabled: state.clearEnabled,
                    perform: { actions.perform(.clear) }
                )
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(DecisionAction.primaryChoices, id: \.self) { action in
                    DecisionChoiceCard(
                        action: action,
                        isActive: action.decision == state.active,
                        isEnabled: state.commandsEnabled,
                        perform: { actions.perform(action) }
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(CompactDecisionState.title)
            .accessibilityValue(state.decisionAccessibleValue)
            .background(LayoutMarker(
                name: "decision-group", label: CompactDecisionState.title, value: state.decisionAccessibleValue
            ))
            if let variedSummary = state.variedSummary {
                Text(variedSummary)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(LayoutMarker(name: "group-state", label: variedSummary))
                    .accessibilityIdentifier("group-state")
            }
            DecisionRatingRow(
                rating: state.rating, mixed: state.ratingMixed, caption: state.ratingCaption,
                enabled: state.ratingEnabled, rate: actions.rate,
                noteStatus: state.noteStatus, noteMenuActions: state.noteMenuActions,
                onNoteMenuAction: actions.noteMenu, writeReport: state.writeReport
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: DecisionCommandID.bar))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(DecisionCommandID.bar)
    }
}

/// Gomme à droite du titre « Décision » : retire la décision (raccourci U). Icône seule de 32 pt ; son libellé
/// accessible est « Retirer la décision », l'ancien libellé devient l'aide. Inactive sans décision à retirer.
private struct DecisionClearCommand: View {
    let isSelected: Bool
    let isEnabled: Bool
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            Image(systemName: "eraser")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isEnabled ? Theme.textSecondary : Theme.textTertiary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.6)
        .inspectorFocusRing(radius: 6, marker: DecisionCommandID.choice(.clear))
        .background(LayoutMarker(
            name: DecisionCommandID.choice(.clear),
            label: CompactDecisionState.clearLabel,
            value: isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .accessibilityLabel(CompactDecisionState.clearLabel)
        .accessibilityValue(isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityIdentifier(DecisionCommandID.choice(.clear))
        .help(DecisionChoiceCopy.help(for: .clear))
    }
}
