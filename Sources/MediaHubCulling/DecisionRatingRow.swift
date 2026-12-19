import CullingCore
import SwiftUI

/// Cinq étoiles et « Sans note ». Les boutons ne prennent pas le focus.
/// Le groupe lui-même n'est pas un bouton : ce sont les étoiles et l'effacement.
/// Une photo : titre « Note », fraction, carte seulement si les notes diffèrent.
struct DecisionRatingRow: View {
    var rating: PhotoRating?
    var mixed: Bool
    var caption: String
    var enabled: Bool
    var rate: (PhotoRating?) -> Void
    var noteStatus: NoteCompactStatusLine?
    var noteMenuActions: [NoteMenuAction]
    var onNoteMenuAction: (NoteMenuActionID) -> Void
    var writeReport: String?

    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var noteDetailOpen = false

    private var shown: PhotoRating? { mixed ? nil : rating }
    private var shownStarCount: Int? { mixed ? nil : rating?.value }
    private var spoken: String { mixed ? caption : DecisionRatingCopy.state(shown?.value) }
    private var announced: String { mixed ? caption : DecisionRatingCopy.announced(shown?.value) }

    private var starSize: CGFloat {
        15 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.35)
    }

    var body: some View {
        compactBody
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(LayoutMarker(
            name: DecisionCommandID.rating, label: spoken, value: announced, enabled: enabled
        ))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
        .accessibilityValue(announced)
        .accessibilityIdentifier(DecisionCommandID.rating)
        .help(DecisionRatingCopy.help)
        .opacity(enabled ? 1 : 0.45)
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(DecisionRatingCopy.sectionTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 2) {
                    ForEach(1 ... DecisionRatingCopy.starCount, id: \.self) { rank in
                        starButton(rank)
                    }
                }
                Spacer(minLength: 4)
                // Un menu sans entrée n'apporte aucune information : il n'est pas affiché (FR-034).
                if !noteMenuActions.isEmpty { noteOptionsMenu }
            }
            if let noteStatus {
                compactStatusRow(noteStatus)
            }
            if let writeReport {
                Text(writeReport)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(LayoutMarker(name: "couple-write-report", label: writeReport))
                    .accessibilityIdentifier("couple-write-report")
            }
        }
    }

    private var noteOptionsMenu: some View {
        Menu {
            ForEach(noteMenuActions) { action in
                Button {
                    onNoteMenuAction(action.id)
                } label: {
                    if let symbol = action.systemImage {
                        Label(action.title, systemImage: symbol)
                    } else {
                        Text(action.title)
                    }
                }
                .disabled(!action.enabled)
                .accessibilityIdentifier(action.identifier)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    // Point d'attention : décoration, la valeur accessible dit « à traiter ».
                    if noteStatus?.needsAttention == true {
                        Circle().fill(Theme.peach).frame(width: 7, height: 7).accessibilityHidden(true)
                    }
                }
        }
        .frame(width: 32, height: 32)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .background(LayoutMarker(
            name: DecisionCommandID.noteOptionsMenu, label: NoteCompactPresentation.optionsMenuLabel,
            value: noteStatus?.needsAttention == true ? L10n.text("DecisionRatingCopy.needsAttention") : ""
        ))
        .accessibilityValue(noteStatus?.needsAttention == true ? L10n.text("DecisionRatingCopy.needsAttention") : "")
        .accessibilityLabel(NoteCompactPresentation.optionsMenuLabel)
        .accessibilityIdentifier(DecisionCommandID.noteOptionsMenu)
        .help(NoteCompactPresentation.optionsMenuLabel)
    }

    private func compactStatusRow(_ status: NoteCompactStatusLine) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: status.iconName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(status.needsAttention ? Theme.peach : Theme.textTertiary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(status.shortLabel)
                .font(.system(size: 12, weight: status.needsAttention ? .medium : .regular))
                .foregroundStyle(status.needsAttention ? Theme.textPrimary : Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if status.showsInfoButton {
                Button {
                    noteDetailOpen = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $noteDetailOpen, arrowEdge: .bottom) {
                    ScrollView {
                        Text(status.detailText)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: 280, alignment: .leading)
                            .padding(12)
                    }
                    .accessibilityLabel(status.detailText)
                }
                .accessibilityLabel(NoteCompactPresentation.infoButtonLabel)
                .accessibilityIdentifier(DecisionCommandID.noteInfo)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(status.shortLabel)
        .background(LayoutMarker(name: DecisionCommandID.noteStatus, label: status.shortLabel))
        .accessibilityIdentifier(DecisionCommandID.noteStatus)
    }

    private func starButton(_ rank: Int) -> some View {
        let filled = !mixed && (shown?.value ?? 0) >= rank
        let selected = !mixed && shown?.value == rank
        return Button {
            let next = ThumbnailStarClick.value(clicked: rank, current: shownStarCount)
            rate(next)
        } label: {
            Image(systemName: filled ? "star.fill" : "star")
                .font(.system(size: starSize, weight: .regular))
                .foregroundStyle(filled ? Theme.peach : Theme.textTertiary)
                .frame(width: max(28, starSize + 8), height: max(28, starSize + 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .inspectorFocusRing(radius: 4, marker: DecisionCommandID.star(rank))
        .background(LayoutMarker(
            name: DecisionCommandID.star(rank),
            label: DecisionRatingCopy.starLabel(rank),
            value: selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.star(rank))
        .accessibilityLabel(NoteCompactPresentation.starAccessibilityLabel(rank: rank, current: shownStarCount))
        .accessibilityValue(selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(DecisionRatingCopy.starLabel(rank))
    }
}
