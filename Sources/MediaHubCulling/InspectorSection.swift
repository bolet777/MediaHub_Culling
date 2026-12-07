import SwiftUI

/// Ligne commune des quatre sections : chevron et titre d'un côté, résumé au milieu, commande à droite.
struct InspectorLine<Summary: View, Trailing: View>: View {
    let title: String
    let marker: String
    var isOpen: Bool
    var toggle: () -> Void
    @ViewBuilder var summary: () -> Summary
    @ViewBuilder var trailing: () -> Trailing

    @FocusState private var disclosureFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Button(action: toggle) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 12, height: 12)
                            .accessibilityHidden(true)
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable()
                .focused($disclosureFocused)
                .frame(maxWidth: 168, minHeight: 32, alignment: .leading)
                .accessibilityLabel(title)
                .accessibilityValue(isOpen ? "ouvert" : "fermé")
                .accessibilityHint(isOpen ? "Replier la section" : "Déplier la section")
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Theme.copper, lineWidth: disclosureFocused ? 1.5 : 0)
                )
                .background(LayoutMarker(
                    name: "inspector-toggle-\(marker)",
                    label: title,
                    value: disclosureFocused ? "focalisé" : (isOpen ? "ouvert" : "fermé")
                ))

                summary()
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                trailing()
            }
            .frame(minHeight: 32)
            .background(LayoutMarker(
                name: "inspector-row-\(marker)",
                label: title,
                value: isOpen ? "ouvert" : "fermé"
            ))
            Rectangle().fill(Theme.separator).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
    }
}

/// Bouton compact (pastille « +N »). La zone fait au moins 28 pt. Le focus dessine un liseré cuivre.
struct InspectorTextHit: View {
    let title: String
    let accessibilityLabel: String
    let accessibilityHint: String
    let marker: String
    var action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(Theme.copper, lineWidth: focused ? 1.5 : 0)
        )
        .background(LayoutMarker(
            name: marker,
            label: accessibilityLabel,
            value: focused ? "focalisé" : title
        ))
    }
}
