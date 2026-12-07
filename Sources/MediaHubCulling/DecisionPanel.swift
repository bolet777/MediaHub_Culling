import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Bloc « Votre décision » de la zone d'aperçu (`contracts/decisions-photo.md`) :
/// l'état courant en toutes lettres, trois grands boutons, puis « Sans décision ».
/// « Rejeter » est une décision, pas une suppression : le symbole est une croix.
/// La zone « Note » note la photo. Un JPEG ou un HEIC pris en charge, dans un dossier déjà autorisé, est aussi écrit. Elle ne fait pas avancer.
struct DecisionPanel: View {
    @ObservedObject var model: AppModel

    private var current: PhotoDecision? { model.selectedDecision }
    private var hasSelection: Bool { model.selectedPhotoID != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Votre décision")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)

            if current != nil { stateLine }

            DecisionCommandBar(
                active: current,
                clearSelected: false,
                commandsEnabled: hasSelection,
                clearEnabled: hasSelection && current != nil,
                perform: { model.decide($0) },
                rating: model.selectedStarValue,
                ratingCaption: model.selectedNoteCaption,
                ratingEnabled: hasSelection,
                rate: { model.rate($0) },
                clearHighlighted: model.selectedClearHighlighted,
                releaseEnabled: model.canReleaseSelectedNote,
                release: { model.releaseNote() },
                showsFileWrite: hasSelection && model.selectionCount < 2,
                fileWrite: { model.writeSelectedFileRating() },
                fileRestore: { model.restoreSelectedFileRating() },
                fileGrantTitle: model.needsWriteGrant ? FileWriteCopy.grantButton : FileWriteCopy.activateButton,
                fileGrant: { model.needsWriteGrant ? model.grantWriteAccess() : model.activateNotesWriting() },
                compactRating: true,
                noteDifference: noteDifference,
                resolveWriteEnabled: model.canWriteSelectedFile && model.selectedWriteWouldReplaceFile(),
                storage: NotePanelPresentation.storage(
                    caption: model.selectedFileWriteCaption,
                    kind: selectedWriteRecord?.kind,
                    readAgrees: NotePanelPresentation.readAgrees(record: selectedWriteRecord, external: selectedExternal),
                    source: selectedExternal.source
                ),
                showWriteButton: NotePanelPresentation.showsManualWrite(
                    canWrite: model.canWriteSelectedFile,
                    kind: selectedWriteRecord?.kind,
                    failure: selectedWriteRecord?.failureReason,
                    hasDifference: noteDifference != nil
                ),
                showRestoreButton: model.canRestoreSelectedFile,
                showGrantButton: model.needsWriteGrant || model.showsNotesActivation
            )
            if noteDifference == nil, let conflict = model.ratingConflictText {
                Text(conflict)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("rating-conflict")
            }
            if let notice = model.pickNotice {
                PickNoticeView(notice: notice, model: model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: DecisionCommandID.panel))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(DecisionCommandID.panel)
    }

    /// Carte « Notes différentes », seulement quand la note de Culling n'est pas celle du fichier.
    private var noteDifference: NoteDifferenceContent? {
        guard let id = model.selectedPhotoID, model.selectionCount < 2 else { return nil }
        return NotePanelPresentation.difference(
            displayed: model.displayedNote(for: id),
            external: selectedExternal,
            conflict: model.ratingConflictText != nil,
            read: model.fileRatings[id]
        )
    }

    private var selectedWriteRecord: FileWriteRecord? {
        model.selectedPhotoID.flatMap { model.fileWrites[$0] }
    }

    private var selectedExternal: ExternalNote {
        guard let id = model.selectedPhotoID else { return .none }
        return model.fileRatings[id].map(ExternalRatingRules.external(from:)) ?? .none
    }

    private var stateLine: some View {
        HStack(spacing: 7) {
            Image(systemName: (current?.action ?? .clear).symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(current.map { Theme.decisionTint($0) } ?? Theme.textTertiary)
                .accessibilityHidden(true)
            Text(DecisionPanel.stateText(current))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(current == nil ? Theme.textSecondary : Theme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Décision de la photo : \(DecisionPanel.stateText(current))")
        .background(LayoutMarker(
            name: DecisionCommandID.state,
            label: "Décision de la photo : \(DecisionPanel.stateText(current))"
        ))
        .accessibilityIdentifier(DecisionCommandID.state)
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
}

/// Même case qu'auparavant, placée dans « Options ». Désactivée pendant une comparaison
/// ou une sélection multiple : la valeur enregistrée n'est pas touchée.
struct DecisionAdvanceToggle: View {
    @ObservedObject var model: AppModel

    private var advanceHelp: String {
        if model.selectionCount >= 2 { return GroupActionText.noAdvance }
        if model.isComparing { return CompareText.advanceDisabledHelp }
        return "Après « Conserver », « À revoir » ou « Rejeter », la photo suivante est sélectionnée. Jamais après « Sans décision ». Une note ne fait pas passer à la photo suivante."
    }

    var body: some View {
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
        .background(LayoutMarker(
            name: DecisionCommandID.advance,
            label: "Passer à la photo suivante après une décision"
        ))
        .accessibilityIdentifier(DecisionCommandID.advance)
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
            hint("1–5", "noter")
            hint("0", "sans note")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Theme.toolbar)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Raccourcis : flèches pour parcourir, Espace pour agrandir, P conserver, R à revoir, X rejeter, U sans décision, 1 à 5 noter, 0 sans note")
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

/// Avertissement de la décision de fichier, sous les boutons. Discret : pas de feuille.
private struct PickNoticeView: View {
    var notice: PickNotice
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(notice.text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if let primary = notice.primary {
                    Button(primary) { perform(primary: true) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                if let secondary = notice.secondary {
                    Button(secondary) { perform(primary: false) }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func perform(primary: Bool) {
        if primary {
            if notice.secondary != nil { model.keepLocalPick() }
            else { model.writeSelectedPick() }
        } else {
            model.adoptFilePick()
        }
    }
}
