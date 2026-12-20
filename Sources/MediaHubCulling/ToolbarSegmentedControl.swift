import AppKit
import SwiftUI

/// Petit contrôle segmenté de la barre d'outils : segments de même largeur sur un rail discret, le segment choisi
/// sur fond terracotta, texte blanc (mêmes teintes que le contrôle de décision). Le `Picker` segmenté natif ignore
/// la teinte sur macOS et grise la sélection quand la fenêtre n'est pas active. Chaque segment est un bouton.
struct ToolbarSegmentedControl: View {
    var titles: [String]
    var selectedIndex: Int
    var onSelect: (Int) -> Void

    @State private var hovered: Int?
    @Environment(\.colorSchemeContrast) private var contrast

    private static let font = Font.system(size: 13, weight: .medium)
    private static let segmentHeight: CGFloat = 24
    private static let inset: CGFloat = 2

    /// Largeur commune : celle du plus long titre, plus une marge de chaque côté.
    private var segmentWidth: CGFloat {
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let widest = titles.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return ceil(widest) + 24
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(titles.indices, id: \.self) { index in
                segment(index)
            }
        }
        .padding(Self.inset)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.06))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(contrast == .increased ? Theme.textSecondary : Theme.segmentDivider.opacity(0.6), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
    }

    private func segment(_ index: Int) -> some View {
        let selected = index == selectedIndex
        return Button { onSelect(index) } label: {
            Text(titles[index])
                .font(Self.font)
                .foregroundStyle(selected ? Color.white : Theme.textPrimary.opacity(0.85))
                .lineLimit(1)
                .frame(width: segmentWidth, height: Self.segmentHeight)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.segmentSelected)
                    } else if hovered == index {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.06))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? index : (hovered == index ? nil : hovered) }
        .accessibilityLabel(titles[index])
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
