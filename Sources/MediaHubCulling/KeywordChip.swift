import CullingCore
import SwiftUI

/// Slice 098 : pastille d'un mot-clé de la section ouverte. Le nom filtre la grille ; la croix retire l'association
/// des photos ciblées qui l'ont dans Culling. Partielle (sur une partie de la sélection) : contour cuivre, fond vide.
/// Un mot-clé inscrit dans le fichier garde une croix inactive : le fichier n'est jamais modifié.
struct KeywordChip: View {
    let keyword: PhotoKeyword
    let presence: PresenceMotCle?
    /// Photos ciblées d'où la croix retire vraiment le mot-clé.
    let removableCount: Int
    var onFilter: () -> Void
    var onRemove: () -> Void

    @State private var hoveringRemove = false

    private var partial: Bool { presence?.coverage == .partial }
    private var canRemove: Bool { removableCount > 0 }

    var body: some View {
        HStack(spacing: 3) {
            Button(action: onFilter) {
                Text(keyword.displayText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .help(filterHelp)
            .accessibilityLabel(filterLabel)
            .accessibilityHint(L10n.text("KeywordPanel.filterHint"))
            removeButton
        }
        .padding(.leading, 9)
        .padding(.trailing, 3)
        .padding(.vertical, 2)
        .background(partial ? Color.clear : Theme.card, in: Capsule())
        .overlay(Capsule().stroke(partial ? Theme.copper : Theme.separator, lineWidth: 1).allowsHitTesting(false))
        .accessibilityElement(children: .contain)
        .background(LayoutMarker(name: "inspector-keyword-chip", label: keyword.displayText, enabled: !partial))
    }

    private var removeButton: some View {
        Button {
            guard canRemove else { return }
            hoveringRemove = false
            onRemove()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(removeColor)
                .frame(width: 16, height: 16)
                .background(Circle().fill(hoveringRemove && canRemove ? Theme.terracotta.opacity(0.22) : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!canRemove)
        .onHover { hoveringRemove = $0 }
        .animation(.easeOut(duration: 0.12), value: hoveringRemove)
        .accessibilityLabel(KeywordEditText.removeLabel(keyword.displayText))
        .accessibilityHint(removeHelp)
        .help(removeHelp)
        .background(LayoutMarker(name: "inspector-keyword-remove", label: KeywordEditText.removeLabel(keyword.displayText), enabled: canRemove))
    }

    private var removeColor: Color {
        guard canRemove else { return Theme.textTertiary.opacity(0.55) }
        return hoveringRemove ? Theme.terracotta : Theme.textSecondary
    }

    private var removeHelp: String {
        canRemove ? KeywordEditText.removeHelp(count: removableCount) : KeywordEditText.removeUnavailable
    }

    private var filterHelp: String {
        let source = KeywordFilterText.sourceLabel(keyword.sources)
        guard partial, let presence else {
            return L10n.text("KeywordPanel.chipHelp", keyword.displayText, source)
        }
        return KeywordEditText.partialChipHelp(
            keyword.displayText, source: source, present: presence.presentCount, targeted: presence.targetedCount
        )
    }

    private var filterLabel: String {
        let row = KeywordFilterText.panelRowLabel(keyword)
        return partial ? L10n.text("KeywordPanel.partialCoverage", row) : row
    }
}
