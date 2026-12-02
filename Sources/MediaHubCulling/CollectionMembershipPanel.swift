import CullingCore
import SwiftUI

/// Bloc « Collections » du panneau de droite : les collections manuelles qui contiennent la
/// photo sélectionnée, « Retirer », et le menu « Ajouter à une collection… ». Il ne change ni la
/// sélection ni la vue ; le clavier reste à la grille (les boutons ne prennent pas le focus).
/// Règle de disposition : noms tronqués sur une ligne, aucun `.fixedSize(horizontal: false, …)`.
struct CollectionMembershipPanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ManualCollectionText.panelTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            let containing = model.selectedPhotoCollections
            if containing.isEmpty {
                Text(ManualCollectionText.inNoCollection)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(containing) { summary in row(summary) }
                }
            }

            addMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func row(_ summary: ManualCollectionSummary) -> some View {
        let name = summary.collection.name
        return HStack(spacing: 8) {
            Image(systemName: "rectangle.stack")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            Text(name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(name)
            Spacer(minLength: 4)
            Button { model.removeSelectedPhoto(fromCollection: summary.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(ManualCollectionText.removeAccessibility(name))
            .accessibilityLabel(ManualCollectionText.removeAccessibility(name))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ManualCollectionText.membershipRowLabel(name))
    }

    private var addMenu: some View {
        Menu {
            ForEach(model.manualCollectionChoices) { summary in
                let already = model.membershipCollectionIDs.contains(summary.id)
                Button {
                    model.addSelectedPhoto(toCollection: summary.id)
                } label: {
                    if already {
                        Label(summary.collection.name, systemImage: "checkmark")
                    } else {
                        Text(summary.collection.name)
                    }
                }
                .disabled(already)
            }
            if !model.manualCollectionChoices.isEmpty { Divider() }
            Button(ManualCollectionText.newCollectionItem) {
                model.beginCreatingManualCollection(addingSelectedPhoto: true)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                Text(ManualCollectionText.addMenu).lineLimit(1)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .focusable(false)
        .accessibilityLabel(ManualCollectionText.addMenu)
        .help("Ajouter la photo sélectionnée à une collection de la bibliothèque")
    }
}
