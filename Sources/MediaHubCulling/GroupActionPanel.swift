import CullingCore
import CullingMedia
import SwiftUI

/// Message non modal d'une action groupée. Le bouton « Annuler » n'est là que si une décision a changé.
struct GroupResult: Equatable {
    var text: String
    var undoAvailable: Bool
}

enum PendingGroupUndo {
    case decision(revision: Int, previous: [PreviousDecision], action: DecisionAction)
    case rating(revision: Int, previous: [PreviousRating], stars: PhotoRating?)

    var revision: Int {
        switch self {
        case let .decision(revision, _, _), let .rating(revision, _, _): return revision
        }
    }
}

/// Compteur au-dessus de la grille, visible à partir de deux photos.
struct SelectionCounterBanner: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.selectionCount >= 2 {
            let text = GroupActionText.counter(
                selected: model.selectionCount, displayed: model.displayedPhotoCount
            )
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 5)
                .background(Theme.toolbar)
                .help(GroupActionText.escapeHelp)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(GroupActionText.counterValue(
                    selected: model.selectionCount, displayed: model.displayedPhotoCount
                ))
                .accessibilityIdentifier("selection-counter")
        }
    }
}

/// Bandeau de résultat. Il ne prend pas le focus : les boutons sont `focusable(false)`.
struct GroupResultBanner: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let result = model.groupResult {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(Theme.peach)
                    .accessibilityHidden(true)
                Text(result.text)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(result.text)
                if result.undoAvailable {
                    Button(GroupActionText.undoButton) { model.undoManager.undo() }
                        .buttonStyle(QuietButtonStyle())
                        .focusable(false)
                        .accessibilityLabel("\(GroupActionText.undoButton) \(model.undoManager.undoActionName)")
                }
                Button { model.dismissGroupResult() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(GroupActionText.closeResult)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Theme.toolbar)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("group-result")
        }
    }
}

/// Panneau de droite quand au moins deux photos sont sélectionnées.
/// Il remplace le bloc de décision et le bloc de collections d'une seule photo.
struct GroupActionPanel: View {
    @ObservedObject var model: AppModel

    private var targetIDs: [Int64] {
        SelectionRules.target(model.selection, displayed: model.displayedPhotos.map(\.id))
    }

    private var summary: GroupDecisionSummary {
        GroupDecisionSummary.make(ids: targetIDs, decisions: model.decisions)
    }

    private var ratingSummary: GroupRatingSummary {
        GroupRatingSummary.make(ids: targetIDs, keys: model.displayedRatingKeys)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(GroupActionText.panelTitle(count: model.selectionCount))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("group-panel-title")

            Text(GroupActionText.groupState(summary))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(4)
                .accessibilityLabel(GroupActionText.groupState(summary))
                .background(LayoutMarker(name: "group-state", label: GroupActionText.groupState(summary)))
                .accessibilityIdentifier("group-state")

            Text(groupRatingCaption)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(4)
                .accessibilityIdentifier("group-rating-state")

            DecisionCommandBar(
                active: activeDecision,
                clearSelected: clearSelected,
                commandsEnabled: true,
                clearEnabled: true,
                perform: { model.decide($0) },
                rating: ratingSummary.uniformRating,
                ratingMixed: !ratingSummary.isUniform && ratingSummary.total > 0,
                ratingCaption: groupRatingCaption,
                ratingEnabled: true,
                rate: { model.rate($0) },
                clearHighlighted: ratingSummary.isUniform && ratingSummary.uniformRating == nil
                    && ratingSummary.counts[-1] == nil && ratingSummary.total > 0,
                releaseEnabled: model.canReleaseGroupNote(ids: targetIDs),
                release: { model.releaseNote() }
            )

            advanceLine
            addMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: "group-panel"))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group-panel")
    }

    private var groupRatingCaption: String {
        if let phrase = ratingSummary.mixedPhrase { return phrase }
        if ratingSummary.counts[-1] != nil, ratingSummary.counts.count == 1 { return "À vérifier" }
        return GroupRatingSummary.stateName(ratingSummary.uniformRating)
    }

    /// Bouton primaire en évidence seulement si tout le groupe a cette décision.
    private var activeDecision: PhotoDecision? {
        guard summary.isUniform, case .some(.some(let decision)) = summary.uniformDecision else { return nil }
        return decision
    }

    /// « Sans décision » en évidence seulement si aucune photo du groupe n'a de décision.
    private var clearSelected: Bool {
        summary.isUniform && summary.uniformDecision == .some(.none)
    }

    private var advanceLine: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: .constant(model.advanceAfterDecision)) {
                Text("Passer à la photo suivante après une décision")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
            }
            .toggleStyle(.checkbox)
            .focusable(false)
            .disabled(true)
            .help(GroupActionText.noAdvance + " Une note ne fait pas passer à la photo suivante.")
            Text(GroupActionText.noAdvance)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(2)
        }
        .background(LayoutMarker(
            name: DecisionCommandID.advance,
            label: "Passer à la photo suivante après une décision"
        ))
        .accessibilityIdentifier(DecisionCommandID.advance)
    }

    private var addMenu: some View {
        Menu {
            if model.manualCollectionChoices.isEmpty {
                Button(GroupActionText.noManualCollection) {}
                    .disabled(true)
            } else {
                ForEach(model.manualCollectionChoices) { summary in
                    Button(summary.collection.name) {
                        model.addSelection(toCollection: summary.id)
                    }
                }
            }
        } label: {
            Text(GroupActionText.addMenu)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .menuStyle(.borderlessButton)
        .focusable(false)
        .accessibilityLabel(GroupActionText.addMenu)
        .accessibilityIdentifier("group-add-menu")
    }
}
