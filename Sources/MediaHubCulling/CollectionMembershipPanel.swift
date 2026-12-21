import CullingCore
import SwiftUI

/// Bloc « Collections » : compteur, menu « + », retraits. Le menu est celui d'une seule photo.
/// Une collection intelligente n'y entre pas. Pas de seconde ligne « Ajouter à une collection… ».
struct CollectionMembershipPanel: View {
    @ObservedObject var model: AppModel
    @Binding var isOpen: Bool
    /// Sélection multiple (`InspectorContext.usesGroupCollections`) : « + » d'ajout de la sélection, sans compteur ni
    /// retrait. Un couple groupé n'est pas un groupe ici : il montre les collections de la photo (identité JPEG).
    /// Limite connue : une collection qui ne contient que le DNG du couple n'y figure pas
    /// (`specs/040-inspecteur-droit-simplifie/contracts/organisation.md`, « Couple groupé »).
    var isGroup = false

    private var count: CompteurCollections {
        CompteurCollections(manualMemberships: model.selectedPhotoCollections.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InspectorLine(title: ManualCollectionText.panelTitle, marker: "collections", isOpen: isOpen, toggle: { isOpen.toggle() }) {
                EmptyView()
            } counter: {
                if !isGroup {
                    Text(L10n.number(count.count))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                        .background(LayoutMarker(
                            name: "inspector-count-collections",
                            label: "\(count.count)",
                            value: "\(count.count)"
                        ))
                }
            } trailing: {
                if isGroup { groupAddMenu } else { addMenu }
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 4) {
                    let containing = model.selectedPhotoCollections
                    if isGroup {
                        Text(GroupActionText.removeNeedsOnePhoto)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .background(LayoutMarker(name: "inspector-open-collections", label: GroupActionText.removeNeedsOnePhoto))
                    } else if containing.isEmpty {
                        Text(ManualCollectionText.inNoCollection)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textSecondary)
                            .background(LayoutMarker(name: "inspector-open-collections", label: ManualCollectionText.inNoCollection))
                    } else {
                        ForEach(containing) { summary in row(summary) }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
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
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(ManualCollectionText.removeAccessibility(name))
            .accessibilityLabel(ManualCollectionText.removeAccessibility(name))
        }
        .background(LayoutMarker(name: "inspector-collection-row", label: name))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ManualCollectionText.membershipRowLabel(name))
    }

    /// Ajoute toute la sélection, comme l'ancien menu du panneau de groupe (`GroupCollectionModel`).
    private var groupAddMenu: some View {
        InspectorPlusMenu(
            accessibilityLabel: GroupActionText.addMenu, help: GroupActionText.addMenu,
            marker: "inspector-add", identifier: "group-add-menu"
        ) {
            if model.manualCollectionChoices.isEmpty {
                Button(GroupActionText.noManualCollection) {}
                    .disabled(true)
            } else {
                ForEach(model.manualCollectionChoices) { summary in
                    Button(summary.collection.name) {
                        model.inspectorFocus.perform { model.addSelection(toCollection: summary.id) }
                    }
                }
            }
        }
    }

    private var addMenu: some View {
        InspectorPlusMenu(
            accessibilityLabel: L10n.text("CollectionMembershipPanel.ajouterCollection"),
            help: L10n.text("CollectionMembershipPanel.ajouterPhotoSelectionneeCollectionBibliotheque"),
            marker: "inspector-add"
        ) {
            ForEach(model.manualCollectionChoices) { summary in
                let already = model.collectionLists.membershipCollectionIDs.contains(summary.id)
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
        }
    }
}
