import SwiftUI

/// Bande de vue (période, collection, personne, note, mot-clé) : carte, icône, texte existant, sortie en pastille.
struct ScopeBar<Accessory: View>: View {
    var systemImage: String
    var text: String
    var textAccessibility: String
    var help: String?
    var textMarker: String?
    var textMarkerLabel: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(HelpIfPresent(text: help))
                .accessibilityLabel(textAccessibility)
                .background(LayoutMarker(name: textMarker ?? "scope-bar-text", label: textMarkerLabel ?? text))
            accessory()
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.separator, lineWidth: 1))
    }
}

/// Bouton pour quitter la vue : le libellé existant, une flèche à la place de la croix.
struct ScopeExitButton: View {
    var title: String
    var accessibilityLabel: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 9, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .lineLimit(1)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .focusable(false)
        .fixedSize()
        .accessibilityLabel(accessibilityLabel)
        .background(LayoutMarker(name: "scope-exit", label: title))
    }
}

private struct HelpIfPresent: ViewModifier {
    var text: String?

    @ViewBuilder func body(content: Content) -> some View {
        if let text, !text.isEmpty {
            content.help(text)
        } else {
            content
        }
    }
}
