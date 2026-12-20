import CullingCore
import SwiftUI

/// Contrôle segmenté compact : Conserver, À revoir, Rejeter. Trois segments jointifs de même largeur, un contour
/// commun fin et des séparateurs discrets. Le segment de la décision courante a un fond terracotta, texte et icône
/// blancs ; les autres restent neutres. Chaque segment reste un bouton (Tab, VoiceOver, aide avec le raccourci) ;
/// les raccourcis de la grille ne changent pas.
struct DecisionSegmentedControl: View {
    var active: PhotoDecision?
    var isEnabled: Bool
    var perform: (DecisionAction) -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.decisionAccessibilityOverride) private var accessibilityOverride

    private var increasedContrast: Bool {
        accessibilityOverride.increasedContrast ?? (contrast == .increased)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DecisionSegmentMetrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        let choices = DecisionAction.primaryChoices
        HStack(spacing: 0) {
            ForEach(Array(choices.enumerated()), id: \.element) { index, action in
                DecisionSegment(
                    action: action,
                    position: .init(index: index, count: choices.count),
                    isActive: action.decision == active,
                    isEnabled: isEnabled,
                    perform: { perform(action) }
                )
                .frame(maxWidth: .infinity)
            }
        }
        .background { shape.fill(Theme.segmentFill) }
        .overlay {
            shape
                .strokeBorder(
                    increasedContrast ? Theme.textSecondary : Theme.segmentOutline,
                    lineWidth: DecisionChoiceStyle.outlineWidth(increasedContrast: increasedContrast)
                )
                .allowsHitTesting(false)
        }
        .opacity(isEnabled ? 1 : 0.5)
    }
}

enum DecisionSegmentMetrics {
    static let cornerRadius: CGFloat = 9
}

/// Place d'un segment dans la rangée : seuls les bords extérieurs sont arrondis.
struct DecisionSegmentPosition: Equatable {
    var index: Int
    var count: Int

    var isFirst: Bool { index == 0 }
    var isLast: Bool { index == count - 1 }

    var shape: UnevenRoundedRectangle {
        let radius = DecisionSegmentMetrics.cornerRadius
        return UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? radius : 0,
            bottomLeadingRadius: isFirst ? radius : 0,
            bottomTrailingRadius: isLast ? radius : 0,
            topTrailingRadius: isLast ? radius : 0,
            style: .continuous
        )
    }
}

/// Un segment : symbole et libellé, 36 pt de haut au moins. Le raccourci n'est pas sur la face : il reste dans
/// l'aide et dans le libellé accessible.
private struct DecisionSegment: View {
    let action: DecisionAction
    let position: DecisionSegmentPosition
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

    private var typeScale: CGFloat { DecisionChoiceMetrics.scale(for: dynamicType) }
    private var labelSize: CGFloat { 12.5 * min(typeScale, 1.35) }
    private var iconSize: CGFloat { 13 * min(typeScale, 1.2) }
    private var rowHeight: CGFloat { 36 * min(typeScale, 1.25) }
    /// Texte très grand ou « sans la couleur » : symbole au-dessus du libellé.
    private var forcesVertical: Bool { typeScale > 1.3 || differentiateWithoutColor }

    private var labelColor: Color { isActive ? .white : Theme.textPrimary }
    private var iconColor: Color { isActive ? .white : Theme.textSecondary }

    private var icon: some View {
        Image(systemName: action.symbol)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(iconColor)
            .frame(height: iconSize * 1.25)
            .accessibilityHidden(true)
    }

    private var label: some View {
        Text(action.label)
            .font(.system(
                size: labelSize,
                weight: DecisionChoiceMetrics.labelWeight(active: isActive, boldText: legibility == .bold)
            ))
            .foregroundStyle(labelColor)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .allowsTightening(true)
    }

    var body: some View {
        Button(action: perform) {
            Group {
                if forcesVertical {
                    VStack(spacing: 2) { icon; label }
                } else {
                    // Symbole à côté du libellé, comme la maquette ; le libellé se resserre plutôt que de passer dessous.
                    HStack(spacing: 6) { icon; label }
                }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: .infinity)
            .background { fill }
            .overlay(alignment: .leading) { divider }
            .contentShape(position.shape)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .inspectorFocusRing(radius: DecisionSegmentMetrics.cornerRadius, marker: DecisionCommandID.choice(action))
        .onHover { hovered = $0 }
        .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: .infinity)
        .background(LayoutMarker(
            name: DecisionCommandID.choice(action),
            label: DecisionChoiceCopy.accessibilityLabel(for: action),
            value: isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: action))
        .accessibilityValue(isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier(DecisionCommandID.choice(action))
        .help(DecisionChoiceCopy.help(for: action))
    }

    @ViewBuilder
    private var fill: some View {
        if isActive {
            ZStack {
                position.shape.fill(Theme.segmentSelected)
                if style.selectedInsetWidth > 0 {
                    position.shape
                        .inset(by: style.selectedInsetWidth / 2 + 1)
                        .stroke(Color.white, lineWidth: style.selectedInsetWidth)
                }
                LayoutMarker(name: DecisionCommandID.selectedSegment)
            }
            .accessibilityHidden(true)
        } else if hovered && isEnabled {
            position.shape.fill(Color.white.opacity(0.05))
        }
    }

    /// Séparateur au bord gauche de chaque segment sauf le premier ; il ne prend aucune largeur.
    @ViewBuilder
    private var divider: some View {
        if !position.isFirst {
            Rectangle()
                .fill(increasedContrast ? Theme.textSecondary : Theme.segmentDivider)
                .frame(width: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
