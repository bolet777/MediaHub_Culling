import CullingCore
import SwiftUI

/// Identifiants stables du bloc de décision, partagés par une photo et par un groupe.
enum DecisionCommandID {
    static let panel = "decision-panel"
    static let state = "decision-state"
    static let bar = "decision-command-bar"
    static let rating = "decision-rating-slot"
    static let clearRating = "decision-rating-clear"
    static let releaseRating = "decision-rating-release"
    static let provenance = "decision-rating-provenance"
    static let advance = "decision-advance"

    static func star(_ rank: Int) -> String { "decision-rating-star-\(rank)" }
    static let activeMark = "decision-active-mark"

    static func choice(_ action: DecisionAction) -> String {
        switch action {
        case .keep: return "decision-choice-keep"
        case .maybe: return "decision-choice-maybe"
        case .reject: return "decision-choice-reject"
        case .clear: return "decision-choice-clear"
        }
    }
}

/// Textes de la rangée de note (`contracts/notation.md`).
enum DecisionRatingCopy {
    static let starCount = 5
    static let help =
        "Note personnelle de 1 à 5. Elle ne change pas la décision et n'écrit rien dans le fichier. Raccourcis 1 à 5, 0 pour Sans note."
    static let clearLabel = "Sans note, raccourci 0"
    static let releaseLabel = "Reprendre la note du fichier"
    static let releaseHelp = "Abandonne la note enregistrée dans Culling et affiche la note des métadonnées. Aucun fichier n'est modifié."

    static func starLabel(_ rank: Int) -> String {
        rank == 1 ? "Noter 1 étoile" : "Noter \(rank) étoiles"
    }

    static func state(_ stars: Int?) -> String {
        switch stars {
        case nil: return "Sans note"
        case 1?: return "1 étoile"
        default: return "\(stars!) étoiles"
        }
    }

    /// Valeur annoncée du groupe : « Sans note » ou « n étoiles sur 5 ».
    static func announced(_ stars: Int?) -> String {
        switch stars {
        case nil: return "Sans note"
        default: return "\(stars!) étoiles sur 5"
        }
    }
}

enum DecisionChoiceCopy {
    static let selected = "Sélectionné"
    static let notSelected = "Non sélectionné"

    static func accessibilityLabel(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return "Rejeter, raccourci X. Ne supprime pas la photo."
        case .clear:
            return "Sans décision, raccourci U"
        default:
            return "\(action.label), raccourci \(action.shortcut)"
        }
    }

    static func help(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return "Rejeter (X). Ne supprime pas la photo."
        default:
            return "\(action.label) (\(action.shortcut))"
        }
    }
}

/// Ce qui distingue le bouton actif sans s'en remettre à la seule teinte :
/// un contour plus épais, une barre, un libellé plus fort.
struct DecisionChoiceStyle: Equatable {
    var borderWidth: CGFloat
    var markHeight: CGFloat
    var emphasizesLabel: Bool

    static func resolve(
        isActive: Bool, increasedContrast: Bool, differentiateWithoutColor: Bool
    ) -> DecisionChoiceStyle {
        let idleBorder: CGFloat = increasedContrast ? 1.5 : 1
        guard isActive else {
            return DecisionChoiceStyle(borderWidth: idleBorder, markHeight: 0, emphasizesLabel: false)
        }
        let mark: CGFloat
        if differentiateWithoutColor {
            mark = 8
        } else if increasedContrast {
            mark = 6
        } else {
            mark = 4
        }
        let border: CGFloat = (increasedContrast || differentiateWithoutColor) ? 3 : 2.5
        return DecisionChoiceStyle(borderWidth: border, markHeight: mark, emphasizesLabel: true)
    }
}

/// Permet aux tests d'appliquer contraste renforcé et différenciation sans couleur.
/// `nil` : on suit le réglage du système.
struct DecisionAccessibilityOverride: Equatable {
    var increasedContrast: Bool?
    var differentiateWithoutColor: Bool?
}

private struct DecisionAccessibilityOverrideKey: EnvironmentKey {
    static let defaultValue = DecisionAccessibilityOverride()
}

extension EnvironmentValues {
    var decisionAccessibilityOverride: DecisionAccessibilityOverride {
        get { self[DecisionAccessibilityOverrideKey.self] }
        set { self[DecisionAccessibilityOverrideKey.self] = newValue }
    }
}

enum DecisionChoiceMetrics {
    /// Le texte suit le réglage de taille, puis se resserre dans la largeur de la colonne.
    static func scale(for size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: return 0.85
        case .small: return 0.92
        case .medium: return 0.96
        case .large: return 1
        case .xLarge: return 1.12
        case .xxLarge: return 1.24
        case .xxxLarge: return 1.36
        case .accessibility1: return 1.5
        case .accessibility2: return 1.68
        case .accessibility3: return 1.86
        case .accessibility4: return 2.04
        case .accessibility5: return 2.22
        @unknown default: return 1
        }
    }

    /// Gras d'accessibilité : tous les libellés passent en gras. Sinon, seul l'actif est renforcé.
    static func labelWeight(active: Bool, boldText: Bool) -> Font.Weight {
        if boldText { return .bold }
        return active ? .semibold : .medium
    }
}

/// Trois grands boutons de même largeur, emplacement des étoiles, puis « Sans décision ».
/// Aucune de ces vues n'écrit autre chose que l'action de décision qu'on lui donne.
struct DecisionCommandBar: View {
    var active: PhotoDecision?
    var clearSelected: Bool
    var commandsEnabled: Bool
    var clearEnabled: Bool
    var perform: (DecisionAction) -> Void
    var rating: PhotoRating? = nil
    var ratingMixed = false
    var ratingCaption = "Sans note"
    var ratingEnabled = false
    var rate: (PhotoRating?) -> Void = { _ in }
    var clearHighlighted = false
    var releaseEnabled = false
    var release: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(DecisionAction.primaryChoices, id: \.self) { action in
                    DecisionChoiceCard(
                        action: action,
                        isActive: action.decision == active,
                        isEnabled: commandsEnabled,
                        perform: { perform(action) }
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            DecisionRatingRow(
                rating: rating, mixed: ratingMixed, caption: ratingCaption,
                enabled: ratingEnabled, clearHighlighted: clearHighlighted, rate: rate,
                releaseEnabled: releaseEnabled, release: release
            )
            DecisionClearCommand(
                isSelected: clearSelected,
                isEnabled: clearEnabled,
                perform: { perform(.clear) }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: DecisionCommandID.bar))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(DecisionCommandID.bar)
    }
}

/// Cinq étoiles et « Sans note ». Les boutons ne prennent pas le focus.
/// Le groupe lui-même n'est pas un bouton : ce sont les étoiles et l'effacement.
private struct DecisionRatingRow: View {
    var rating: PhotoRating?
    var mixed: Bool
    var caption: String
    var enabled: Bool
    var clearHighlighted: Bool
    var rate: (PhotoRating?) -> Void
    var releaseEnabled: Bool
    var release: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicType

    private var shown: PhotoRating? { mixed ? nil : rating }
    private var absenceIsTheChoice: Bool { enabled && !mixed && clearHighlighted }
    private var spoken: String { mixed ? caption : DecisionRatingCopy.state(shown?.value) }
    private var announced: String { mixed ? caption : DecisionRatingCopy.announced(shown?.value) }

    private var starSize: CGFloat {
        15 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.35)
    }

    private var captionSize: CGFloat {
        11 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.55)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                ForEach(1 ... DecisionRatingCopy.starCount, id: \.self) { rank in
                    starButton(rank)
                }
            }
            Text(caption)
                .font(.system(size: captionSize, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .background(LayoutMarker(name: DecisionCommandID.provenance, label: caption))
            clearButton
            if releaseEnabled {
                Button(action: release) {
                    Text(DecisionRatingCopy.releaseLabel)
                        .font(.system(size: captionSize, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .background(LayoutMarker(
                    name: DecisionCommandID.releaseRating,
                    label: DecisionRatingCopy.releaseLabel,
                    enabled: true
                ))
                .accessibilityIdentifier(DecisionCommandID.releaseRating)
                .accessibilityLabel(DecisionRatingCopy.releaseLabel)
                .help(DecisionRatingCopy.releaseHelp)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(LayoutMarker(
            name: DecisionCommandID.rating, label: spoken, value: announced, enabled: enabled
        ))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Theme.separator, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
        .accessibilityValue(announced)
        .accessibilityIdentifier(DecisionCommandID.rating)
        .help(DecisionRatingCopy.help)
        .opacity(enabled ? 1 : 0.45)
    }

    private func starButton(_ rank: Int) -> some View {
        let filled = !mixed && (shown?.value ?? 0) >= rank
        let selected = !mixed && shown?.value == rank
        return Button {
            if let stars = PhotoRating(rank) { rate(stars) }
        } label: {
            Image(systemName: filled ? "star.fill" : "star")
                .font(.system(size: starSize, weight: selected ? .bold : .regular))
                .foregroundStyle(filled ? Theme.copper : Theme.textTertiary)
                .frame(width: starSize + 6, height: starSize + 8)
                .overlay(alignment: .bottom) {
                    if selected {
                        Capsule().fill(Theme.textPrimary).frame(height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!enabled)
        .background(LayoutMarker(
            name: DecisionCommandID.star(rank),
            label: DecisionRatingCopy.starLabel(rank),
            value: selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.star(rank))
        .accessibilityLabel(DecisionRatingCopy.starLabel(rank))
        .accessibilityValue(selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(DecisionRatingCopy.starLabel(rank))
    }

    private var clearButton: some View {
        Button { rate(nil) } label: {
            Text("Sans note")
                .font(.system(size: captionSize, weight: absenceIsTheChoice ? .semibold : .regular))
                .foregroundStyle(absenceIsTheChoice ? Theme.textPrimary : Theme.textTertiary)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    if absenceIsTheChoice {
                        Capsule().fill(Theme.textPrimary).frame(width: 28, height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!enabled)
        .background(LayoutMarker(
            name: DecisionCommandID.clearRating,
            label: DecisionRatingCopy.clearLabel,
            value: absenceIsTheChoice ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.clearRating)
        .accessibilityLabel(DecisionRatingCopy.clearLabel)
        .accessibilityValue(absenceIsTheChoice ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(absenceIsTheChoice ? .isSelected : [])
        .help("Sans note (0)")
    }
}

private struct DecisionChoiceCard: View {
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

    /// Même réserve sur les trois cartes, pour que la barre active ne les décale pas.
    private var reservedMark: CGFloat {
        DecisionChoiceStyle.resolve(
            isActive: true,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        ).markHeight
    }

    private var typeScale: CGFloat { DecisionChoiceMetrics.scale(for: dynamicType) }
    private var labelSize: CGFloat { 12.5 * min(typeScale, 1.35) }
    private var iconSize: CGFloat { 20 * min(typeScale, 1.2) }
    private var shortcutSize: CGFloat { min(11, 9.5 * min(typeScale, 1.15)) }
    private var rowHeight: CGFloat { (72 + reservedMark) * min(typeScale, 1.25) }

    private var tint: Color {
        guard let decision = action.decision else { return Theme.textSecondary }
        return Theme.decisionTint(decision)
    }

    var body: some View {
        Button(action: perform) {
            VStack(spacing: 5) {
                Image(systemName: action.symbol)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(height: iconSize + 2)
                    .accessibilityHidden(true)
                Text(action.label)
                    .font(.system(
                        size: labelSize,
                        weight: DecisionChoiceMetrics.labelWeight(active: isActive, boldText: legibility == .bold)
                    ))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .allowsTightening(true)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 5)
            .padding(.top, 16)
            .padding(.bottom, 8 + reservedMark)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .top)
            .background { cardFill }
            .overlay { cardBorder }
            .overlay(alignment: .topTrailing) {
                Text(action.shortcut)
                    .font(.system(size: shortcutSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(hovered ? Theme.textPrimary : Theme.textTertiary)
                    .padding(6)
                    .accessibilityHidden(true)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .focusable(false)
        .onHover { hovered = $0 }
        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .top)
        .background(LayoutMarker(
            name: DecisionCommandID.choice(action),
            label: DecisionChoiceCopy.accessibilityLabel(for: action),
            value: isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .overlay(alignment: .bottom) { activeMark }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: action))
        .accessibilityValue(isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier(DecisionCommandID.choice(action))
        .help(DecisionChoiceCopy.help(for: action))
    }

    private var cardFill: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.card)
            if isActive {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(increasedContrast ? 0.4 : 0.26))
            } else if hovered && isEnabled {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            }
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(isActive ? tint : (increasedContrast ? Theme.textSecondary : Theme.separator), lineWidth: style.borderWidth)
    }

    @ViewBuilder
    private var activeMark: some View {
        if style.markHeight > 0 {
            ZStack {
                Capsule().fill(Theme.textPrimary)
                LayoutMarker(name: DecisionCommandID.activeMark)
            }
            .frame(maxWidth: .infinity)
            .frame(height: style.markHeight)
            .padding(.horizontal, 14)
            .padding(.bottom, 7)
            .accessibilityIdentifier(DecisionCommandID.activeMark)
        }
    }
}

/// Commande secondaire. Le U reste affiché : le raccourci ne dépend pas du survol.
private struct DecisionClearCommand: View {
    let isSelected: Bool
    let isEnabled: Bool
    let perform: () -> Void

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
            isActive: isSelected,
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

    private var labelSize: CGFloat {
        12 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.55)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: perform) {
                HStack(spacing: 8) {
                    Image(systemName: DecisionAction.clear.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .accessibilityHidden(true)
                    Text(DecisionAction.clear.label)
                        .font(.system(
                            size: labelSize,
                            weight: DecisionChoiceMetrics.labelWeight(active: isSelected, boldText: legibility == .bold)
                        ))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .allowsTightening(true)
                    Text(DecisionAction.clear.shortcut)
                        .font(.system(size: min(12, labelSize), weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Theme.textSecondary, lineWidth: increasedContrast ? 1.5 : 1)
                        )
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 6 + reservedMark)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSelected ? Theme.card : Color.clear)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(
                            isSelected ? Theme.textPrimary : (increasedContrast ? Theme.textSecondary : Theme.separator),
                            lineWidth: style.borderWidth
                        )
                }
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.72)
            .focusable(false)
            .background(LayoutMarker(
                name: DecisionCommandID.choice(.clear),
                label: DecisionChoiceCopy.accessibilityLabel(for: .clear),
                value: isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
                enabled: isEnabled
            ))
            .overlay(alignment: .bottom) {
                if style.markHeight > 0 {
                    ZStack {
                        Capsule().fill(Theme.textPrimary)
                        LayoutMarker(name: DecisionCommandID.activeMark)
                    }
                    .frame(width: 36, height: style.markHeight)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier(DecisionCommandID.activeMark)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: .clear))
            .accessibilityValue(isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(DecisionCommandID.choice(.clear))
            .help(DecisionChoiceCopy.help(for: .clear))
            Spacer(minLength: 0)
        }
    }
}
