import CullingCore
import SwiftUI

/// Sélecteur d'ajout. Il reste ouvert entre plusieurs choix. `SelecteurMotsCles.isOpen`, `SelecteurMotsCles.query`.
struct KeywordAssociationPicker: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.text("KeywordAssociationPicker.ajoutEstEnregistreDansCullingN"))
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            TextField(L10n.text("KeywordAssociationPicker.rechercherMotCle"), text: Binding(
                get: { model.keywordPicker.query }, set: { model.keywordPicker.query = $0 }
            ))
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .focused($focused)
                .onExitCommand { model.keywordPicker.close() }
                .accessibilityLabel(L10n.text("KeywordAssociationPicker.rechercherMotCle"))
            let choices = model.keywordPickerChoices()
            let coverages = model.keywordTargetCoverages()
            if choices.isEmpty, !NomSaisi(model.keywordPicker.query).cleaned.isEmpty {
                Button {
                    model.createKeyword(from: model.keywordPicker.query)
                } label: {
                    Text(L10n.text("KeywordAssociationPicker.creer", NomSaisi(model.keywordPicker.query).cleaned))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text("KeywordAssociationPicker.creer", NomSaisi(model.keywordPicker.query).cleaned))
            }
            ForEach(choices) { keyword in
                Button {
                    model.addKnownKeyword(
                        pathKey: keyword.pathKey, displayPath: keyword.components.joined(separator: KeywordNormalization.componentSeparator),
                        components: keyword.components
                    )
                } label: {
                    HStack {
                        Text(keyword.displayText)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        if coverages[keyword.pathKey] == .common {
                            Text(L10n.text("KeywordAssociationPicker.touteSelection"))
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        } else if coverages[keyword.pathKey] == .partial {
                            Text(L10n.text("KeywordAssociationPicker.partie"))
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(keyword, coverages: coverages))
            }
            if let notice = model.keywordPicker.notice {
                Text(notice)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(notice)
            }
        }
        .padding(8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.separator, lineWidth: 1))
        .onAppear { focused = true }
        .background(LayoutMarker(name: "inspector-keyword-picker", label: L10n.text("KeywordAssociationPicker.ajouterMotCle")))
    }

    private func label(_ keyword: LibraryKeyword, coverages: [String: KeywordCoverage]) -> String {
        switch coverages[keyword.pathKey] {
        case .common: return L10n.text("KeywordAssociationPicker.dejaAssocieTouteSelection", keyword.displayText)
        case .partial: return L10n.text("KeywordAssociationPicker.associePartieSelection", keyword.displayText)
        case nil: return keyword.displayText
        }
    }
}
