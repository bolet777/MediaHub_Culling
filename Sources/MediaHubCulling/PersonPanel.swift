import AppKit
import CullingCore
import SwiftUI

/// Bloc « Personnes » de la zone d'aperçu (slice 006, lecture seule), après « Mots-clés ». Il montre ce
/// que le catalogue contient pour la photo sélectionnée, jamais pour une autre : tant que la lecture
/// n'est pas arrivée, il dit « pas encore lues ». Chaque nom porte sa provenance et sa nature en toutes
/// lettres ; un nom est un bouton qui ouvre la vue de la personne.
struct PersonPanel: View {
    @ObservedObject var model: AppModel

    private var info: PhotoPeopleInfo { model.selectedPeopleInfo }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(PeopleText.panelTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            content
            if info.unnamedFaces > 0 {
                greyRow(PeopleText.unnamedFaces(info.unnamedFaces))
            }
            if info.invalidRegions > 0 {
                greyRow(PeopleText.invalidRegions(info.invalidRegions))
            }
            ForEach(Array(info.notices.enumerated()), id: \.offset) { _, notice in
                if PeopleText.isLimit(notice) {
                    limitRow(PeopleText.notice(notice))
                } else {
                    noticeRow(PeopleText.notice(notice))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var content: some View {
        switch info.state {
        case .pending, .noPerson, .unread:
            Text(PeopleText.status(info, indexing: model.keywordIndexing, discovering: model.discovery))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .withPeople:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(info.people) { person in
                    // Cliquer un nom ouvre la vue de cette personne. Le clavier reste à la grille.
                    Button {
                        model.selectPerson(nameKey: person.nameKey, displayName: person.displayName)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(person.displayName)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(person.provenanceText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .contextMenu {
                        Button("Copier le nom") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(person.displayName, forType: .string)
                        }
                    }
                    .help("\(person.displayName) : \(PeopleText.schemasText(person)). Afficher les photos de cette personne.")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(PeopleText.panelRowLabel(person))
                    .accessibilityHint("Affiche les photos de cette personne")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    private func greyRow(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func noticeRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Lecture potentiellement incomplète : à part, avec son propre pictogramme. Elle ne se mêle pas à
    /// la provenance de chaque nom.
    private func limitRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avertissement. \(text)")
    }
}
