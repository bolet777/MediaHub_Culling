import CullingCore
import SwiftUI

/// Textes des collections manuelles (`specs/005-manual-collections/contracts/`). Purs, donc
/// testables sans fenêtre.
enum ManualCollectionText {
    static var sectionTitle: String { L10n.text("ManualCollectionText.sectionTitle") }
    /// Section vide, une fois la liste connue. L'aide à la création est l'infobulle du bouton « + ».
    static var emptyState: String { L10n.text("ManualCollectionText.emptyState") }
    static var createHelp: String { L10n.text("ManualCollectionText.createHelp") }
    static var newCollectionAccessibility: String { L10n.text("ManualCollectionText.newCollectionAccessibility") }
    static var createTitle: String { L10n.text("ManualCollectionText.createTitle") }

    static let panelTitle = "Collections"
    static var inNoCollection: String { L10n.text("ManualCollectionText.inNoCollection") }
    static var addMenu: String { L10n.text("ManualCollectionText.addMenu") }
    static var newCollectionItem: String { L10n.text("ManualCollectionText.newCollectionItem") }
    static var removeFromCollection: String { L10n.text("ManualCollectionText.removeFromCollection") }

    static var emptyCollectionTitle: String { L10n.text("ManualCollectionText.emptyCollectionTitle") }
    static var emptyCollectionDetail: String { L10n.text("ManualCollectionText.emptyCollectionDetail") }
    static var onlyMissingTitle: String { L10n.text("ManualCollectionText.onlyMissingTitle") }

    static var forget: String { L10n.text("ManualCollectionText.forget") }
    static var forgetAccessibility: String { L10n.text("ManualCollectionText.forgetAccessibility") }
    static var forgetMessage: String { L10n.text("ManualCollectionText.forgetMessage") }
    static var forgetUnavailableAccessibility: String { L10n.text("ManualCollectionText.forgetUnavailableAccessibility") }

    /// Message de la confirmation d'oubli ; mentionne ce qui n'est **pas** concerné (slice 008).
    static func forgetMessage(awaitingRelocation awaiting: Int) -> String {
        guard awaiting > 0 else { return forgetMessage }
        return L10n.plural("ManualCollectionText.forgetMessage.awaiting", count: awaiting, arguments: L10n.number(awaiting))
    }

    /// Pourquoi « Oublier » est indisponible, ou ne porte que sur une partie des introuvables (slice 008). `nil`
    /// quand aucune des photos introuvables n'attend de rapprochement.
    static func awaitingRelocationNotice(awaiting: Int, forgettable: Int) -> String? {
        guard awaiting > 0 else { return nil }
        if forgettable == 0 {
            return L10n.plural("ManualCollectionText.awaitingRelocationNotice.unavailable", count: awaiting, arguments: L10n.number(awaiting))
        }
        if forgettable == 1 {
            return L10n.plural("ManualCollectionText.awaitingRelocationNotice.oneOther", count: awaiting, arguments: L10n.number(awaiting))
        }
        return L10n.plural("ManualCollectionText.awaitingRelocationNotice.manyOthers", count: awaiting, arguments: L10n.number(awaiting), number(forgettable))
    }

    static var deletionMessage: String { L10n.text("ManualCollectionText.deletionMessage") }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    static func forgetTitle(_ missing: Int) -> String {
        L10n.plural("ManualCollectionText.forgetTitle", count: missing, arguments: L10n.number(missing))
    }

    /// « 3 » ; jamais provisoire (le nombre vient du catalogue, pas d'une lecture en cours).
    static func count(_ summary: ManualCollectionSummary) -> String { number(summary.presentCount) }

    /// « 1 photo introuvable », « 3 photos introuvables ».
    static func missingCount(_ missing: Int) -> String {
        L10n.plural("ManualCollectionText.missingCount", count: missing, arguments: L10n.number(missing))
    }

    /// « Collection À imprimer, 3 photos, 1 photo introuvable ».
    static func rowLabel(_ summary: ManualCollectionSummary) -> String {
        let name = summary.collection.name
        let present = Format.photoCount(summary.presentCount)
        guard summary.missingCount > 0 else {
            return L10n.text("ManualCollectionText.rowLabel", name, present)
        }
        return L10n.plural("ManualCollectionText.rowLabel.withMissing", count: summary.missingCount, arguments: L10n.number(summary.missingCount), name, present)
    }

    /// « Collection : À imprimer · 3 photos sur 29 ».
    static func bar(name: String, shown: Int, total: Int) -> String {
        L10n.text("ManualCollectionText.collectionSur", name, Format.photoCount(shown), number(total))
    }

    /// Message sous la barre, tant qu'il y a des membres introuvables. L'ancien chemin est celui
    /// copié à l'ajout : il nomme la photo, il ne la retrouve pas.
    static func missingNotice(_ missing: [MissingMember]) -> String? {
        guard let first = missing.first else { return nil }
        if missing.count == 1 {
            return L10n.text("ManualCollectionText.missingNotice.one", first.relativePath)
        }
        let others = missing.count - 1
        return L10n.plural("ManualCollectionText.missingNotice.many", count: others, arguments: L10n.number(others), number(missing.count), first.relativePath)
    }

    static func membershipRowLabel(_ name: String) -> String { L10n.text("ManualCollectionText.membershipRowLabel", name) }
    static func removeAccessibility(_ name: String) -> String { L10n.text("ManualCollectionText.removeAccessibility", name) }

    static func announcement(name: String, shown: Int, total: Int) -> String {
        L10n.text("ManualCollectionText.collectionSur2", name, Format.photoCount(shown), number(total))
    }
}

// MARK: - Barre latérale

/// Section « Collections » (manuelles) de la bibliothèque affichée, au-dessus des collections
/// intelligentes. Règle de disposition (régression de la slice 003) : aucun
/// `.fixedSize(horizontal: false, vertical: true)` ; les noms sont tronqués sur une ligne.
struct ManualCollectionSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SidebarSectionHeader(title: ManualCollectionText.sectionTitle) {
                SidebarPlusButton(
                    help: ManualCollectionText.createHelp,
                    label: ManualCollectionText.newCollectionAccessibility
                ) {
                    model.beginCreatingManualCollection(addingSelectedPhoto: false)
                }
            }

            if model.manualCollections.isEmpty {
                SidebarEmptyLine(text: ManualCollectionText.emptyState, marker: "sidebar-empty-manual")
            } else {
                ForEach(model.manualCollections) { summary in
                    ManualCollectionRowView(
                        summary: summary,
                        isActive: summary.id == model.activeCollectionID && model.memberPhotoIDs != nil,
                        dropChrome: model.photoDropChrome(manualID: summary.id),
                        select: { model.selectManualCollection(id: summary.id) },
                        rename: { model.beginRenamingCollection(id: summary.id) },
                        delete: { model.requestCollectionDeletion(id: summary.id) }
                    )
                }
            }
        }
    }
}

struct ManualCollectionRowView: View {
    let summary: ManualCollectionSummary
    let isActive: Bool
    var dropChrome: PhotoDropChrome = .none
    let select: () -> Void
    let rename: () -> Void
    let delete: () -> Void

    private var content: some View {
        HStack(spacing: SidebarMetrics.iconGap) {
            SidebarIcon(systemName: SidebarSymbol.collection)
            Text(summary.collection.name)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .background(LayoutMarker(name: "sidebar-name", label: summary.collection.name))
            Spacer(minLength: 4)
            if summary.missingCount > 0 {
                // Jamais la couleur seule : une icône, annoncée « n photos introuvables ».
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.peach)
                    .help(ManualCollectionText.missingCount(summary.missingCount))
            }
            SidebarCount(text: ManualCollectionText.count(summary))
        }
        .sidebarRowSurface(selected: isActive)
        .photoDropChrome(dropChrome)
        .background(LayoutMarker(
            name: "sidebar-manual-row", label: summary.collection.name, value: isActive ? "selected" : ""
        ))
        .background(LayoutMarker(
            name: "sidebar-drop-state", label: summary.collection.name,
            value: dropChrome == .accept ? "accept" : (dropChrome == .refuse ? "refuse" : "")
        ))
    }

    var body: some View {
        Button(action: select) { content }
            .buttonStyle(.plain)
            .focusable(false)
            .help(summary.collection.name)
            .contextMenu {
                Button(L10n.text("ManualCollectionRowView.renommer"), action: rename)
                Button(CollectionText.deleteMenu, role: .destructive, action: delete)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ManualCollectionText.rowLabel(summary))
            .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : [.isButton])
            .accessibilityAction(named: L10n.text("ManualCollectionRowView.renommer"), rename)
            .accessibilityAction(named: CollectionText.deleteMenu, delete)
    }
}

// MARK: - Collection affichée : barre et message

/// Barre de la collection manuelle affichée, et message des photos introuvables.
struct ManualCollectionBar: View {
    @ObservedObject var model: AppModel
    let summary: ManualCollectionSummary

    var body: some View {
        let text = ManualCollectionText.bar(
            name: summary.collection.name, shown: model.displayedPhotoCount, total: model.libraryPhotoCount
        )
        HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .accessibilityLabel(text)
            Button { model.leaveCollection() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                    Text(CollectionText.leave)
                }
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .accessibilityLabel(L10n.text("ManualCollectionBar.quitterCollection", summary.collection.name))
            Button { model.removeSelectedPhotoFromActiveCollection() } label: {
                Text(ManualCollectionText.removeFromCollection)
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .disabled(model.selectionCount >= 2 || model.selectedPhotoID == nil || !model.displayedPhotos.contains { $0.id == model.selectedPhotoID })
            .help(model.selectionCount >= 2
                  ? GroupActionText.removeNeedsOnePhoto
                  : (model.actionTargetPhotoIDs().count >= 2
                     ? CoreModelL10n.capturePair(.removeCouple)
                     : ManualCollectionText.removeFromCollection))
            .accessibilityLabel(L10n.text("ManualCollectionBar.retirerPhotoSelectionneeCollection", summary.collection.name))
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(Theme.selectedRow.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }
}

/// Message sous la barre : photos introuvables, ancien chemin, bouton « Oublier ». Aucun
/// `.fixedSize` ; le texte passe à la ligne tout seul, tronqué à trois lignes, complet en infobulle.
struct MissingMembersNotice: View {
    @ObservedObject var model: AppModel
    let summary: ManualCollectionSummary

    var body: some View {
        if let text = ManualCollectionText.missingNotice(summary.missing) {
          VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.copper)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .help(text)
                Spacer(minLength: 4)
                Button { model.requestForgetMissingMembers() } label: {
                    Text(ManualCollectionText.forget)
                }
                .buttonStyle(QuietButtonStyle())
                .focusable(false)
                .disabled(summary.forgettableCount == 0)
                .accessibilityLabel(
                    summary.forgettableCount == 0
                        ? ManualCollectionText.forgetUnavailableAccessibility : ManualCollectionText.forgetAccessibility
                )
            }
            .accessibilityElement(children: .contain)
            if let reason = ManualCollectionText.awaitingRelocationNotice(
                awaiting: summary.awaitingRelocationCount, forgettable: summary.forgettableCount
            ) {
                Text(reason)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
        }
    }
}
