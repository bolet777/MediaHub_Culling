import AppKit
import CullingCore
import CullingMedia
import SwiftUI

// MARK: - Disposition

/// Clé de disposition : l'élément s'étire jusqu'au bout de sa rangée (la recherche).
private struct FlowGrows: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    /// Dans un `FlowLayout`, étire cet élément sur la place restante de sa rangée.
    func flowGrows() -> some View { layoutValue(key: FlowGrows.self, value: true) }
}

/// Rangée qui passe à la ligne quand la largeur manque : à 1 020 pt de fenêtre, la colonne centrale n'a
/// guère plus de 430 pt et les contrôles ne tiennent pas toujours sur une seule rangée.
/// Sans proposition de largeur, la taille minimale reste celle du plus grand élément : elle ne grandit
/// ni en largeur ni en hauteur avec le nombre de contrôles. À la largeur réelle, les éléments passent à la ligne.
/// Un élément marqué `flowGrows()` prend le reste de sa rangée.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8
    /// Propose à chaque élément la hauteur de sa rangée : un élément extensible en hauteur (bouton d'en-tête)
    /// prend la hauteur du plus haut de sa rangée (le champ de recherche).
    var stretchesRowHeight = false

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var rows: [Int] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var used: CGFloat = 0
        var row = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if subview[FlowGrows.self] {
                // Largeur minimale du champ : un long texte ne pousse pas les boutons à la ligne.
                let lineHeight = size.height
                size.width = 170
                size.height = lineHeight
            }
            if maxWidth > 0, size.width > maxWidth {
                size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                size.width = min(size.width, maxWidth)
            }
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
                row += 1
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            rows.append(row)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            used = max(used, x - spacing)
        }
        var width = used
        if maxWidth > 0, maxWidth.isFinite {
            var stretched = false
            for current in Set(rows) {
                let indices = frames.indices.filter { rows[$0] == current }
                guard let grower = indices.first(where: { subviews[$0][FlowGrows.self] }),
                      let last = indices.last else { continue }
                let slack = maxWidth - frames[last].maxX
                guard slack > 0 else { continue }
                frames[grower].size.width += slack
                for later in indices where later > grower { frames[later].origin.x += slack }
                stretched = true
            }
            if stretched { width = maxWidth }
        }
        if stretchesRowHeight {
            // Hauteur mesurée à la largeur finale : la hauteur idéale du champ, sans largeur proposée, dépasse sa
            // hauteur réelle. Les rangées suivantes se décalent si une rangée change de hauteur.
            var rowHeights: [Int: CGFloat] = [:]
            for index in frames.indices {
                let measured = subviews[index].sizeThatFits(ProposedViewSize(width: frames[index].width, height: nil)).height
                rowHeights[rows[index]] = max(rowHeights[rows[index]] ?? 0, measured)
            }
            var top: CGFloat = 0
            for current in rowHeights.keys.sorted() {
                let height = rowHeights[current] ?? 0
                for index in frames.indices where rows[index] == current {
                    frames[index].origin.y = top
                    frames[index].size.height = height
                }
                top += height + rowSpacing
            }
            y = max(0, top - rowSpacing)
            rowHeight = 0
        }
        return (frames, CGSize(width: width, height: frames.isEmpty ? 0 : y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if let width = proposal.width, width > 0, width.isFinite {
            return arrange(subviews, maxWidth: width).size
        }
        var width: CGFloat = 0
        var height: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if subview[FlowGrows.self] {
                let lineHeight = size.height
                size.width = 170
                size.height = lineHeight
            }
            width = max(width, size.width)
            height = max(height, size.height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arranged = arrange(subviews, maxWidth: bounds.width)
        for (subview, frame) in zip(subviews, arranged.frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }
}
