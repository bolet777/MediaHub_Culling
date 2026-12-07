import CullingCore
import SwiftUI

/// Sélecteur d'ajout. Il reste ouvert entre plusieurs choix. `SelecteurMotsCles.isOpen`, `SelecteurMotsCles.query`.
struct KeywordAssociationPicker: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("L'ajout est enregistré dans Culling et n'est pas déjà inscrit dans les fichiers.")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Rechercher un mot-clé", text: $model.keywordPickerQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .focused($focused)
                .onExitCommand { model.closeKeywordPicker() }
                .accessibilityLabel("Rechercher un mot-clé")
            let choices = model.keywordPickerChoices()
            let coverages = model.keywordTargetCoverages()
            if choices.isEmpty, !NomSaisi(model.keywordPickerQuery).cleaned.isEmpty {
                Button {
                    model.createKeyword(from: model.keywordPickerQuery)
                } label: {
                    Text("Créer « \(NomSaisi(model.keywordPickerQuery).cleaned) »")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Créer « \(NomSaisi(model.keywordPickerQuery).cleaned) »")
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
                            Text("toute la sélection")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        } else if coverages[keyword.pathKey] == .partial {
                            Text("une partie")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(keyword, coverages: coverages))
            }
            if let notice = model.keywordNotice {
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
        .background(LayoutMarker(name: "inspector-keyword-picker", label: "Ajouter un mot-clé"))
    }

    private func label(_ keyword: LibraryKeyword, coverages: [String: KeywordCoverage]) -> String {
        switch coverages[keyword.pathKey] {
        case .common: return "\(keyword.displayText), déjà associé à toute la sélection"
        case .partial: return "\(keyword.displayText), associé à une partie de la sélection"
        case nil: return keyword.displayText
        }
    }
}
