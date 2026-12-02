import CullingCore
import CullingMedia
import SwiftUI

/// Message non modal d'une action groupée. Le bouton « Annuler » n'est là que si une décision a changé.
struct GroupResult: Equatable {
    var text: String
    var undoAvailable: Bool
}

struct PendingGroupUndo {
    var revision: Int
    var previous: [PreviousDecision]
    var action: DecisionAction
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

    private var summary: GroupDecisionSummary {
        GroupDecisionSummary.make(ids: SelectionRules.target(
            model.selection, displayed: model.displayedPhotos.map(\.id)
        ), decisions: model.decisions)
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
                .accessibilityIdentifier("group-state")

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                ForEach(DecisionAction.allCases, id: \.self) { action in
                    DecisionChoiceButton(
                        action: action,
                        isActive: isActive(action),
                        perform: { model.decide(action) }
                    )
                }
            }

            advanceLine
            addMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group-panel")
    }

    private func isActive(_ action: DecisionAction) -> Bool {
        guard summary.isUniform, let uniform = summary.uniformDecision else { return false }
        return uniform == action.decision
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
            .help(GroupActionText.noAdvance)
            Text(GroupActionText.noAdvance)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(2)
        }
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

/// Bouton de décision du panneau de groupe : ne prend pas le focus.
private struct DecisionChoiceButton: View {
    let action: DecisionAction
    let isActive: Bool
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            HStack(spacing: 6) {
                Image(systemName: action.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14)
                Text(action.label)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text(action.shortcut)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isActive ? Color(hex: 0x2B1810).opacity(0.7) : Theme.textTertiary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? Color(hex: 0x2B1810) : Theme.textPrimary)
            .background(RoundedRectangle(cornerRadius: 8).fill(isActive ? Theme.peach : Theme.card))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isActive ? Theme.peach : Theme.separator, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel("\(action.label), raccourci \(action.shortcut)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help("\(action.label) (\(action.shortcut))")
    }
}
