import SwiftUI

/// Ligne commune des quatre sections : chevron, titre et compteur (gris, juste après le titre) à gauche, résumé
/// flexible au centre, bouton « + » dans une dernière colonne fixe contre la marge droite. La colonne du « + » est
/// **toujours réservée**, même vide : les « + » de toutes les sections restent alignés, ouvertes ou fermées.
struct InspectorLine<Summary: View, Counter: View, Trailing: View>: View {
    /// Largeur de la dernière colonne : la cible du « + » (28 pt, minimum de l'inspecteur).
    static var trailingColumnWidth: CGFloat { 28 }

    let title: String
    let marker: String
    var isOpen: Bool
    var toggle: () -> Void
    @ViewBuilder var summary: () -> Summary
    @ViewBuilder var counter: () -> Counter
    @ViewBuilder var trailing: () -> Trailing

    @FocusState private var disclosureFocused: Bool
    /// Vrai seulement quand le focus est arrivé par le clavier (Tab) : un clic ne dessine aucun cadre.
    @State private var keyboardFocused = false
    @State private var hovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                // Le titre et son compteur gardent leur largeur avant le résumé.
                HStack(alignment: .center, spacing: 6) {
                    titleButton
                    counter()
                }
                .layoutPriority(1)

                // Colonne centrale flexible, toujours présente : elle pousse le « + » contre la marge droite même
                // quand le résumé est vide (le fond clair garde la colonne quand `summary` est un `EmptyView`).
                ZStack(alignment: .leading) {
                    Color.clear
                    summary()
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 32, alignment: .leading)

                ZStack { trailing() }
                    .frame(width: Self.trailingColumnWidth, height: 28)
                    .background(LayoutMarker(name: "inspector-trailing-column-\(marker)", label: ""))
            }
            .frame(maxWidth: .infinity, minHeight: 32)
            // Toute la ligne déplie ou replie la section ; le bouton du titre et le « + » gardent leur propre geste.
            // Cette zone n'est pas annoncée : la commande accessible reste le bouton du titre.
            .contentShape(Rectangle())
            .onTapGesture(perform: pointerToggle)
            .onHover { hovered = $0 }
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.textPrimary.opacity(hovered ? 0.04 : 0))
                    .allowsHitTesting(false)
            )
            // Seul indicateur de focus de l'en-tête, visible uniquement pendant la navigation au clavier.
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Theme.copper, lineWidth: keyboardFocused ? 1.5 : 0)
                    .allowsHitTesting(false)
            )
            .background(LayoutMarker(
                name: "inspector-row-\(marker)",
                label: title,
                value: isOpen ? L10n.text("InspectorLine.ouvert") : L10n.text("InspectorLine.ferme")
            ))
            Rectangle().fill(Theme.separator).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
    }

    /// Un clic de souris bascule la section sans montrer de cadre de focus ; Espace ou Retour le gardent visible.
    private func pointerToggle() {
        if InspectorFocusPolicy.currentEventIsPointer() { keyboardFocused = false }
        toggle()
    }

    private var titleButton: some View {
        Button(action: pointerToggle) {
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
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        // Pas d'anneau système bleu : l'indicateur cuivre de la ligne le remplace, au clavier seulement.
        .focusEffectDisabled()
        .focused($disclosureFocused)
        .onChange(of: disclosureFocused) { _, focused in
            keyboardFocused = focused && !InspectorFocusPolicy.currentEventIsPointer()
        }
        .frame(minHeight: 32, alignment: .leading)
        .accessibilityLabel(title)
        .accessibilityValue(isOpen ? L10n.text("InspectorLine.ouvert") : L10n.text("InspectorLine.ferme"))
        .accessibilityHint(isOpen ? L10n.text("InspectorLine.replierSection") : L10n.text("InspectorLine.deplierSection"))
        .background(LayoutMarker(
            name: "inspector-toggle-\(marker)",
            label: title,
            value: keyboardFocused ? L10n.text("InspectorLine.focused") : (isOpen ? L10n.text("InspectorLine.ouvert") : L10n.text("InspectorLine.ferme"))
        ))
    }
}

/// Présentation commune du « + » des sections (Mots-clés, Collections) : même cible, même symbole, même couleur.
/// Le bouton et le menu l'utilisent tous deux, sans décalage propre à une section.
struct InspectorPlusLabel: View {
    static var side: CGFloat { InspectorLine<EmptyView, EmptyView, EmptyView>.trailingColumnWidth }

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Theme.textPrimary)
            .frame(width: Self.side, height: Self.side)
            .contentShape(Rectangle())
    }
}

/// « + » qui agit directement (Mots-clés).
struct InspectorPlusButton: View {
    let accessibilityLabel: String
    let help: String
    let marker: String
    var action: () -> Void

    var body: some View {
        Button(action: action) { InspectorPlusLabel() }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel)
            .help(help)
            .frame(width: InspectorPlusLabel.side, height: InspectorPlusLabel.side)
            .background(LayoutMarker(name: marker, label: accessibilityLabel))
    }
}

/// « + » qui ouvre un menu (Collections). Le style du menu est neutralisé : il dessine exactement le même symbole
/// que le bouton, à la même place.
struct InspectorPlusMenu<Content: View>: View {
    let accessibilityLabel: String
    let help: String
    let marker: String
    var identifier: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        Menu(content: content) { InspectorPlusLabel() }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel(accessibilityLabel)
            .modifier(OptionalIdentifier(identifier: identifier))
            .help(help)
            .frame(width: InspectorPlusLabel.side, height: InspectorPlusLabel.side)
            .background(LayoutMarker(name: marker, label: accessibilityLabel))
    }
}

private struct OptionalIdentifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier { content.accessibilityIdentifier(identifier) } else { content }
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
            value: focused ? L10n.text("InspectorTextHit.focused") : title
        ))
    }
}
