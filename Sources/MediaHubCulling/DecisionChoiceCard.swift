import CullingCore
import SwiftUI

/// Cadre du libellé visible et du contenu (icône + libellé), dans l'espace de la carte.
private struct DecisionChoiceGeometry: Equatable {
    var labels: [CGRect] = []
    var content: CGRect = .zero
}

private struct DecisionChoiceGeometryKey: PreferenceKey {
    static var defaultValue = DecisionChoiceGeometry()
    static func reduce(value: inout DecisionChoiceGeometry, nextValue: () -> DecisionChoiceGeometry) {
        let next = nextValue()
        value.labels.append(contentsOf: next.labels)
        if next.content.width > 0, next.content.height > 0 { value.content = next.content }
    }
}

/// Bouton de décision de la rangée basse (symbole et libellé, 36 pt au moins). Le raccourci quitte la face : il reste dans
/// l'aide et dans le libellé accessible. Atteignable par Tab et VoiceOver ; les raccourcis de la grille ne changent pas.
struct DecisionChoiceCard: View {
    private var cardSpace: String { "decision-choice-card-\(DecisionCommandID.choice(action))" }
    let action: DecisionAction
    let isActive: Bool
    let isEnabled: Bool
    let perform: () -> Void

    @State private var hovered = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.legibilityWeight) private var legibility
    @Environment(\.decisionAccessibilityOverride) private var accessibilityOverride

    private var increasedContrast: Bool {
        accessibilityOverride.increasedContrast ?? (contrast == .increased)
    }

    private var differentiateWithoutColor: Bool {
        accessibilityOverride.differentiateWithoutColor ?? differentiate
    }

    private var style: DecisionChoiceStyle {
        DecisionChoiceStyle.resolve(
            isActive: isActive,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        )
    }

    private var reservedMark: CGFloat {
        DecisionChoiceStyle.resolve(
            isActive: true,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        ).markHeight
    }

    private var typeScale: CGFloat { DecisionChoiceMetrics.scale(for: dynamicType) }
    private var labelSize: CGFloat { 12.5 * min(typeScale, 1.35) }
    private var iconSize: CGFloat { 14 * min(typeScale, 1.2) }
    /// Hauteur minimale de 36 pt, qui suit la taille du texte ; la barre active est réservée dans tous les états.
    private var rowHeight: CGFloat { max(36, 30 + reservedMark) * min(typeScale, 1.25) }
    /// Texte très grand ou « sans la couleur » : symbole au-dessus du libellé.
    private var forcesVertical: Bool { typeScale > 1.3 || differentiateWithoutColor }

    private var tint: Color {
        guard action.decision != nil else { return Theme.textSecondary }
        return Theme.copper
    }

    private var activeBarColor: Color {
        guard let decision = action.decision else { return Theme.textPrimary }
        return DecisionMarkStyle.inspectorActiveBar(for: decision)
    }

    private var icon: some View {
        Image(systemName: action.symbol)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(tint)
            .frame(height: iconSize * 1.25)
            .accessibilityHidden(true)
    }

    private static var longestLabel: String {
        DecisionAction.primaryChoices.map(\.label).max { $0.count < $1.count } ?? ""
    }

    /// La largeur du libellé est celle de sa graisse la plus large : passer à l'état actif ne change ni la largeur
    /// ni le choix de la mise en page (horizontale ou verticale), donc aucune géométrie (spec 040, contracts/decision.md).
    private var label: some View {
        ZStack {
            // Le plus long des trois libellés, gras : les trois boutons prennent la même mise en page.
            Text(Self.longestLabel)
                .font(.system(size: labelSize, weight: DecisionChoiceMetrics.labelWeight(active: true, boldText: true)))
                .lineLimit(1)
                .hidden()
                .accessibilityHidden(true)
            Text(action.label)
                .font(.system(
                    size: labelSize,
                    weight: DecisionChoiceMetrics.labelWeight(active: isActive, boldText: legibility == .bold)
                ))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .allowsTightening(true)
                .background { labelGeometry }
        }
    }

    /// Cadre du libellé visible, pour que le trait suive le texte et non l'icône.
    private var labelGeometry: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: DecisionChoiceGeometryKey.self,
                value: DecisionChoiceGeometry(labels: [proxy.frame(in: .named(cardSpace))])
            )
        }
    }

    private var contentGeometry: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: DecisionChoiceGeometryKey.self,
                value: DecisionChoiceGeometry(content: proxy.frame(in: .named(cardSpace)))
            )
        }
    }

    private var horizontal: some View {
        HStack(spacing: 4) { icon; label }
    }

    private var vertical: some View {
        VStack(spacing: 2) { icon; label }
    }

    var body: some View {
        Button(action: perform) {
            Group {
                if forcesVertical {
                    vertical
                } else {
                    ViewThatFits(in: .horizontal) { horizontal; vertical }
                }
            }
            .background { contentGeometry }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 4 + reservedMark / 2)
            .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: .infinity)
            .background { cardFill }
            .overlay { cardBorder }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .inspectorFocusRing(radius: 10, marker: DecisionCommandID.choice(action))
        .onHover { hovered = $0 }
        .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: .infinity)
        .background(LayoutMarker(
            name: DecisionCommandID.choice(action),
            label: DecisionChoiceCopy.accessibilityLabel(for: action),
            value: isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .coordinateSpace(name: cardSpace)
        .overlayPreferenceValue(DecisionChoiceGeometryKey.self, alignment: .bottomLeading) { geometry in
            activeMark(geometry)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: action))
        .accessibilityValue(isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier(DecisionCommandID.choice(action))
        .help(DecisionChoiceCopy.help(for: action))
    }

    private var cardFill: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.card)
            if isActive {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(increasedContrast ? 0.4 : 0.26))
            } else if hovered && isEnabled {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            }
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(isActive ? tint : (increasedContrast ? Theme.textSecondary : Theme.separator), lineWidth: style.borderWidth)
    }

    /// Le trait a la largeur du libellé visible et son centre. S'il y a deux mesures
    /// (les deux mises en page essayées), on garde celle du contenu réellement posé.
    private func labelSpan(in geometry: DecisionChoiceGeometry) -> CGRect? {
        let candidates = geometry.labels.filter { $0.width > 1 && $0.height > 1 }
        let content = geometry.content
        let visible: [CGRect]
        if content.width > 1, content.height > 1 {
            let host = content.insetBy(dx: -2, dy: -2)
            visible = candidates.filter { host.contains(CGPoint(x: $0.midX, y: $0.midY)) }
        } else {
            visible = candidates
        }
        guard let first = visible.first else { return nil }
        guard visible.count > 1 else { return first }
        let stacked = content.height > iconSize * 1.25 + 8
        if stacked {
            return visible.min { abs($0.midX - content.midX) < abs($1.midX - content.midX) }
        }
        return visible.max { $0.midX < $1.midX }
    }

    @ViewBuilder
    private func activeMark(_ geometry: DecisionChoiceGeometry) -> some View {
        if style.markHeight > 0, let text = labelSpan(in: geometry) {
            ZStack {
                Capsule().fill(activeBarColor)
                LayoutMarker(name: DecisionCommandID.activeMark)
            }
            .frame(width: text.width, height: style.markHeight)
            .padding(.bottom, 4)
            .offset(x: text.minX)
            .accessibilityIdentifier(DecisionCommandID.activeMark)
            .allowsHitTesting(false)
        }
    }
}
