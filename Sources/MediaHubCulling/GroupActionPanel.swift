import CullingCore
import CullingMedia
import SwiftUI

/// Message non modal d'une action groupée. Le bouton « Annuler » n'est là que si une décision a changé.
struct GroupWriteLedger {
    var written: [String] = []
    var failed: [(String, FileWriteFailure)] = []
    var unsupported: [String] = []
    var missing: [String] = []
    var pending = 0
}

struct GroupResult: Equatable {
    var text: String
    var undoAvailable: Bool
    var retryFileWrite = false
}

enum PendingGroupUndo {
    case decision(revision: Int, previous: [PreviousDecision], action: DecisionAction)
    case rating(
        revision: Int, previous: [PreviousRating], decisions: [PreviousDecision], stars: PhotoRating?
    )

    var revision: Int {
        switch self {
        case let .decision(revision, _, _), let .rating(revision, _, _, _): return revision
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
        if let result = model.groupActions.groupResult {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(Theme.peach)
                    .accessibilityHidden(true)
                Text(result.text)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(result.text)
                if result.retryFileWrite {
                    Button(FileWriteCopy.retryButton) { model.retryPendingFileWrites() }
                        .buttonStyle(QuietButtonStyle())
                        .focusable(false)
                }
                if result.undoAvailable {
                    Button(GroupActionText.undoButton) { model.groupActions.undoManager.undo() }
                        .buttonStyle(QuietButtonStyle())
                        .focusable(false)
                        .accessibilityLabel(L10n.text("GroupResultBanner.undoAccessibility", GroupActionText.undoButton, model.groupActions.undoManager.undoActionName))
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

    private var targetIDs: [Int64] { model.actionTargetPhotoIDs() }

    /// L'identité d'une prise groupée sélectionnée seule (sa décision est celle de la vignette).
    private var singleCoupleIdentity: Int64? {
        guard model.selectionCount == 1, let id = model.selectedPhotoID,
              model.browseEntries.contains(where: { $0.identity == id && $0.kind == .couple })
        else { return nil }
        return id
    }

    /// Un groupe ou un couple : décision de groupe, note de groupe, jamais un statut d'écriture de fichier (FR-027).
    var body: some View {
        let ids = targetIDs
        VStack(alignment: .leading, spacing: 10) {
            DecisionCommandBar(
                state: DecisionPanelState.group(
                    ids: ids,
                    decisions: model.decisionState.decisions,
                    ratingKeys: model.displayedRatingKeys,
                    coupleIdentity: singleCoupleIdentity,
                    writeReport: model.noteWriteReportForSelection
                ),
                actions: DecisionPanelActions(
                    perform: { action in model.inspectorFocus.perform { model.decide(action) } },
                    rate: { stars in model.inspectorFocus.perform { model.rate(stars) } },
                    noteMenu: { action in
                        model.inspectorFocus.perform {
                            if action == .clearNote { model.rate(nil) }
                        }
                    }
                )
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: "group-panel"))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group-panel")
    }
}
