import AppKit
import CullingCore
import SwiftUI

/// Bloc « Votre décision » de la zone d'aperçu (`contracts/decisions-photo.md`) :
/// l'état courant en toutes lettres et quatre boutons avec leur raccourci.
/// « Rejeter » est une décision, pas une suppression : le symbole est une croix.
struct DecisionPanel: View {
    @ObservedObject var model: AppModel

    private var current: PhotoDecision? { model.selectedDecision }
    private var hasSelection: Bool { model.selectedPhotoID != nil }
    private var advanceHelp: String {
        if model.selectionCount >= 2 { return GroupActionText.noAdvance }
        if model.isComparing { return CompareText.advanceDisabledHelp }
        return "Après « Conserver », « À revoir » ou « Rejeter », la photo suivante est sélectionnée. Jamais après « Sans décision »."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Votre décision")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            stateLine

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                ForEach(DecisionAction.allCases, id: \.self) { action in
                    DecisionButton(action: action, isActive: isActive(action), isEnabled: isEnabled(action)) {
                        model.decide(action)
                    }
                }
            }

            advanceToggle
        }
    }

    /// Option explicite, désactivée par défaut (FR-017). Elle n'est pas dans
    /// l'ordre de focus clavier, comme les boutons : un clic ne doit pas retirer
    /// le clavier à la grille. Le réglage rend d'ailleurs le focus à la grille.
    private var advanceToggle: some View {
        // Slice 010 : pendant la comparaison l'option est grisée ET n'agit pas (`AppModel.decide`) ; sa valeur
        // enregistrée n'est pas touchée et reprend son effet au retour à la grille.
        VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: Binding(
                get: { model.advanceAfterDecision },
                set: { model.setAdvanceAfterDecision($0) }
            )) {
                Text("Passer à la photo suivante après une décision")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)
            .focusable(false)
            .disabled(model.isComparing || model.selectionCount >= 2)
            .help(advanceHelp)
            if model.isComparing || model.selectionCount >= 2 {
                Text(model.selectionCount >= 2 ? GroupActionText.noAdvance : CompareText.advanceDisabled)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.top, 2)
    }

    private var stateLine: some View {
        HStack(spacing: 7) {
            Image(systemName: (current?.action ?? .clear).symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(current == nil ? Theme.textTertiary : Theme.peach)
            Text(DecisionPanel.stateText(current))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(current == nil ? Theme.textSecondary : Theme.textPrimary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Décision de la photo : \(DecisionPanel.stateText(current))")
    }

    /// Texte de l'état : « Sans décision » ne se confond jamais avec « À revoir ».
    static func stateText(_ decision: PhotoDecision?) -> String {
        switch decision {
        case nil: return "Sans décision"
        case .keep?: return "Conservée"
        case .maybe?: return "À revoir"
        case .reject?: return "Rejetée"
        }
    }

    /// Le bouton de la décision active est en évidence. « Sans décision » ne
    /// l'est jamais : c'est l'absence de décision, pas une décision.
    private func isActive(_ action: DecisionAction) -> Bool {
        guard let decision = action.decision else { return false }
        return decision == current
    }

    /// Inactifs sans photo sélectionnée ; « Sans décision » seulement si la
    /// photo porte une décision.
    private func isEnabled(_ action: DecisionAction) -> Bool {
        guard hasSelection else { return false }
        return action == .clear ? current != nil : true
    }
}

private struct DecisionButton: View {
    let action: DecisionAction
    let isActive: Bool
    let isEnabled: Bool
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            HStack(spacing: 6) {
                Image(systemName: action.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14)
                Text(action.label)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 2)
                Text(action.shortcut)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isActive ? Color(hex: 0x2B1810).opacity(0.7) : Theme.textTertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(isActive ? Color(hex: 0x2B1810).opacity(0.4) : Theme.separator, lineWidth: 1)
                    )
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? Color(hex: 0x2B1810) : Theme.textPrimary)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isActive ? Theme.peach : Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isActive ? Theme.peach : Theme.separator, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel("\(action.label), raccourci \(action.shortcut)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help("\(action.label) (\(action.shortcut))")
    }
}

/// Pas de `.fixedSize(vertical: true)` sur le texte d'une bannière : elle occupe
/// toute la largeur de la fenêtre, et ce modificateur ferait exiger à la fenêtre
/// des milliers de points de haut (`KeywordLayoutTests`).
///
/// Message d'échec d'enregistrement d'une décision (FR-019). Une bannière dans
/// la fenêtre, pas une alerte : elle ne retient ni la fenêtre ni le clavier, les
/// raccourcis et les flèches continuent d'agir. Le texte est lu tel quel par
/// VoiceOver et annoncé à son apparition ; la croix la ferme.
struct DecisionErrorBanner: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let message = model.decisionError {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.peach)
                    .accessibilityHidden(true)
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .accessibilityLabel("Erreur. \(message)")
                Spacer(minLength: 8)
                Button { model.dismissDecisionError() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel("Fermer le message d'erreur")
                .help("Fermer")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .overlay(alignment: .top) { Rectangle().fill(Theme.copper.opacity(0.6)).frame(height: 1) }
            .onAppear { Self.announce(message) }
            .onChange(of: message) { _, new in Self.announce(new) }
        }
    }

    /// Annonce vocale, sans prendre le focus.
    private static func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}

/// Rappel des raccourcis, en bas de la fenêtre. Ni filtre, ni compteur, ni étoile.
struct ShortcutHint: View {
    var body: some View {
        HStack(spacing: 16) {
            hint("← ↑ ↓ →", "parcourir")
            hint("Espace", "agrandir")
            ForEach(DecisionAction.allCases, id: \.self) { action in
                hint(action.shortcut, action.label.lowercased())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Theme.toolbar)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Raccourcis : flèches pour parcourir, Espace pour agrandir, P conserver, R à revoir, X rejeter, U sans décision")
    }

    private func hint(_ key: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Text(key)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.separator, lineWidth: 1))
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

/// Message d'échec de la lecture des mots-clés : même forme que la bannière de
/// décision (non modale, lue par VoiceOver, fermée par la croix). Elle ne dit
/// rien des décisions, qui ne sont jamais touchées par cette lecture.
struct KeywordErrorBanner: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let message = model.keywordError {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.peach)
                    .accessibilityHidden(true)
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .accessibilityLabel("Erreur. \(message)")
                Spacer(minLength: 8)
                Button { model.dismissKeywordError() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel("Fermer le message d'erreur")
                .help("Fermer")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .overlay(alignment: .top) { Rectangle().fill(Theme.copper.opacity(0.6)).frame(height: 1) }
        }
    }
}
