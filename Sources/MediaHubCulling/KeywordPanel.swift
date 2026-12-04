import CullingCore
import SwiftUI

/// Bloc « Mots-clés » de la zone d'aperçu (slice 003, lecture seule). Il montre
/// ce que le catalogue contient pour la photo sélectionnée, jamais pour une
/// autre : tant que la lecture n'est pas arrivée, il dit « pas encore lus ».
/// Chaque mot-clé porte sa provenance en toutes lettres (image, sidecar, ou les deux).
struct KeywordPanel: View {
    @ObservedObject var model: AppModel

    private var info: PhotoKeywordInfo { model.selectedKeywordInfo }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mots-clés")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            content
            ForEach(Array(info.notices.enumerated()), id: \.offset) { _, notice in
                if notice == .iptcNotRead {
                    limitRow(Self.noticeText(notice))
                } else {
                    noticeRow(Self.noticeText(notice))
                }
            }
            if info.anomalies > 0 {
                noticeRow(Self.anomalyText(info.anomalies))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var content: some View {
        switch info.state {
        case .pending, .noKeyword, .unread:
            Text(Self.statusText(info, indexing: model.keywordIndexing, discovering: model.discovery))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .withKeywords:
            ChipFlow(spacing: 6) {
                ForEach(info.keywords) { keyword in
                    keywordChip(keyword)
                }
            }
        }
    }

    /// Pastille cliquable. Le filtre et le libellé accessible restent ceux de la ligne.
    private func keywordChip(_ keyword: PhotoKeyword) -> some View {
        Button {
            model.applyKeywordFilter(pathKey: keyword.pathKey, components: keyword.components)
        } label: {
            Text(keyword.displayText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().stroke(Theme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help("\(keyword.displayText), \(keyword.sources.text). Filtrer la grille sur ce mot-clé")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KeywordFilterText.panelRowLabel(keyword))
        .accessibilityHint("Filtre la grille sur ce mot-clé")
        .accessibilityAddTraits(.isButton)
    }

    private func noticeRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Avertissement de lecture potentiellement incomplète : à part, sous les
    /// mots-clés, avec son propre symbole. Il ne se mêle pas à la provenance
    /// (image, sidecar), qui reste sur chaque ligne de mot-clé.
    private func limitRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avertissement. \(text)")
    }

    // MARK: - Textes

    /// « Aucun mot-clé » (lue, rien trouvé) ne se confond jamais avec « non lus »
    /// (lecture impossible) ni avec « pas encore lus » (lecture à venir).
    static func statusText(
        _ info: PhotoKeywordInfo, indexing: KeywordIndexingStatus, discovering: DiscoveryStatus = .idle
    ) -> String {
        switch info.state {
        case .withKeywords: return ""
        case .noKeyword:
            // Quand l'IPTC n'est pas lu, « Aucun mot-clé » serait une affirmation sans réserve.
            return info.isPotentiallyIncomplete ? "Aucun mot-clé lu" : "Aucun mot-clé"
        case .unread: return "Mots-clés non lus"
        case .pending:
            if case .running = indexing { return "Lecture des mots-clés en cours…" }
            if case .running = discovering { return "Lecture des mots-clés à venir…" }
            return "Mots-clés pas encore lus"
        }
    }

    static func noticeText(_ notice: KeywordNotice) -> String {
        switch notice {
        case let .sidecarUnreadable(name):
            return "Le sidecar « \(name) » est illisible : ses mots-clés ne sont pas retenus."
        case let .sidecarAmbiguous(name):
            return "Le sidecar « \(name) » pourrait concerner plusieurs photos du dossier : il n'est rattaché à aucune."
        case let .sidecarSuperseded(name):
            return "Le sidecar « \(name) » est écarté : un autre, plus récent, est lu."
        case .imageUnreadable:
            return "L'image n'a pas pu être lue : ses mots-clés intégrés ne sont pas affichés."
        case .imageFormatUnsupported:
            return "Les mots-clés intégrés à ce format (GIF, WebP) ne sont pas lus. Seul un sidecar l'est."
        case .iptcNotRead:
            return Self.iptcWarning
        }
    }

    /// Texte exact validé le 2026-12-01.
    static let iptcWarning = "Lecture potentiellement incomplète : les mots-clés IPTC de cette image ne sont pas lus."

    static func anomalyText(_ count: Int) -> String {
        count == 1
            ? "Une valeur vide ou mal formée a été ignorée."
            : "\(count) valeurs vides ou mal formées ont été ignorées."
    }
}

/// Pastilles sur plusieurs lignes, dans la largeur du panneau.
private struct ChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 280
        let rows = rows(width: width, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        var index = 0
        for row in rows {
            var x = bounds.minX
            for size in row.sizes {
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(width: size.width, height: size.height)
                )
                x += size.width + spacing
                index += 1
            }
            y += row.height + spacing
        }
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [(sizes: [CGSize], height: CGFloat)] {
        var rows: [(sizes: [CGSize], height: CGFloat)] = []
        var sizes: [CGSize] = []
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width {
                size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
                size.width = min(size.width, width)
            }
            let next = rowWidth == 0 ? size.width : rowWidth + spacing + size.width
            if rowWidth > 0, next > width {
                rows.append((sizes, rowHeight))
                sizes = [size]
                rowWidth = size.width
                rowHeight = size.height
            } else {
                sizes.append(size)
                rowWidth = next
                rowHeight = max(rowHeight, size.height)
            }
        }
        if !sizes.isEmpty { rows.append((sizes, rowHeight)) }
        return rows
    }
}
