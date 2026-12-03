import CullingCore
import SwiftUI

/// Textes des collections manuelles (`specs/005-manual-collections/contracts/`). Purs, donc
/// testables sans fenêtre.
enum ManualCollectionText {
    static let sectionTitle = "COLLECTIONS"
    static let emptyHelp = "Aucune collection. Sélectionnez une photo, puis « Ajouter à une collection… », ou créez-en une avec +."
    static let newCollectionAccessibility = "Nouvelle collection"
    static let createTitle = "Nouvelle collection"

    static let panelTitle = "Collections"
    static let inNoCollection = "Dans aucune collection."
    static let addMenu = "Ajouter à une collection…"
    static let newCollectionItem = "Nouvelle collection…"
    static let removeFromCollection = "Retirer de la collection"

    static let emptyCollectionTitle = "Cette collection est vide."
    static let emptyCollectionDetail = "Sélectionnez une photo dans la bibliothèque, puis « Ajouter à une collection… »."
    static let onlyMissingTitle = "Aucune photo de cette collection n'est dans la bibliothèque."

    static let forget = "Oublier"
    static let forgetAccessibility = "Oublier les photos introuvables de la collection"
    static let forgetMessage = "Seules ces appartenances sont supprimées. Aucune photo présente, aucune décision, aucun fichier n'est touché."
    static let forgetUnavailableAccessibility = "Oublier est indisponible : les photos introuvables attendent un rapprochement"

    /// Message de la confirmation d'oubli ; mentionne ce qui n'est **pas** concerné (slice 008).
    static func forgetMessage(awaitingRelocation awaiting: Int) -> String {
        guard awaiting > 0 else { return forgetMessage }
        return forgetMessage + " \(awaiting > 1 ? "\(number(awaiting)) photos en attente de rapprochement ne sont" : "1 photo en attente de rapprochement n'est") pas concernée\(awaiting > 1 ? "s" : "")."
    }

    /// Pourquoi « Oublier » est indisponible, ou ne porte que sur une partie des introuvables (slice 008). `nil`
    /// quand aucune des photos introuvables n'attend de rapprochement.
    static func awaitingRelocationNotice(awaiting: Int, forgettable: Int) -> String? {
        guard awaiting > 0 else { return nil }
        let who = awaiting > 1 ? "\(number(awaiting)) de ces photos attendent un rapprochement" : "1 de ces photos attend un rapprochement"
        let why = "Leur appartenance à la collection est ce qu'un rattachement doit leur rendre : elle n'est pas oubliable tant que la photo est en attente. Consultez « Rapprochements » pour la rattacher à un fichier."
        if forgettable == 0 { return "\(who). « Oublier » est indisponible. \(why)" }
        return "\(who). « Oublier » ne retire que \(forgettable > 1 ? "les \(number(forgettable)) autres" : "l'autre"). \(why)"
    }

    static let deletionMessage = "Seul le regroupement est supprimé. Les photos ne sont ni supprimées ni déplacées ; leurs décisions et leurs autres collections sont conservées."

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fr_FR")))
    }

    static func forgetTitle(_ missing: Int) -> String {
        "Oublier \(missing > 1 ? "\(number(missing)) photos introuvables" : "\(number(missing)) photo introuvable") ?"
    }

    /// « 3 » ; jamais provisoire (le nombre vient du catalogue, pas d'une lecture en cours).
    static func count(_ summary: ManualCollectionSummary) -> String { number(summary.presentCount) }

    /// « 1 photo introuvable », « 3 photos introuvables ».
    static func missingCount(_ missing: Int) -> String {
        missing > 1 ? "\(number(missing)) photos introuvables" : "\(number(missing)) photo introuvable"
    }

    /// « Collection À imprimer, 3 photos, 1 photo introuvable ».
    static func rowLabel(_ summary: ManualCollectionSummary) -> String {
        var text = "Collection \(summary.collection.name), \(Format.photoCount(summary.presentCount))"
        if summary.missingCount > 0 { text += ", \(missingCount(summary.missingCount))" }
        return text
    }

    /// « Collection : À imprimer · 3 photos sur 29 ».
    static func bar(name: String, shown: Int, total: Int) -> String {
        "Collection : \(name) · \(Format.photoCount(shown)) sur \(number(total))"
    }

    /// Message sous la barre, tant qu'il y a des membres introuvables. L'ancien chemin est celui
    /// copié à l'ajout : il nomme la photo, il ne la retrouve pas.
    static func missingNotice(_ missing: [MissingMember]) -> String? {
        guard let first = missing.first else { return nil }
        let tail = "L'application ne rapproche pas un fichier déplacé ou renommé sans preuve (même fichier sur un volume APFS, même taille, même date) : ajoutez le nouveau fichier à la main ou consultez « Rapprochements »."
        if missing.count == 1 {
            return "1 photo de cette collection n'est plus dans la bibliothèque (supprimée, déplacée ou renommée). Ancien chemin : \(first.relativePath). \(tail)"
        }
        let others = missing.count - 1
        return "\(number(missing.count)) photos de cette collection ne sont plus dans la bibliothèque (supprimées, déplacées ou renommées). Ancien chemin du premier : \(first.relativePath) et \(others > 1 ? "\(number(others)) autres" : "1 autre"). \(tail)"
    }

    static func membershipRowLabel(_ name: String) -> String { "Dans la collection \(name)" }
    static func removeAccessibility(_ name: String) -> String { "Retirer de la collection \(name)" }

    static func announcement(name: String, shown: Int, total: Int) -> String {
        "Collection \(name). \(Format.photoCount(shown)) sur \(number(total))."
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
            HStack(spacing: 4) {
                Text(ManualCollectionText.sectionTitle)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Button { model.beginCreatingManualCollection(addingSelectedPhoto: false) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.peach)
                        .frame(width: 22, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help(ManualCollectionText.newCollectionAccessibility)
                .accessibilityLabel(ManualCollectionText.newCollectionAccessibility)
            }
            .padding(.horizontal, 8)
            .padding(.top, 16)
            .padding(.bottom, 4)

            if model.manualCollections.isEmpty {
                Text(ManualCollectionText.emptyHelp)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
            } else {
                ForEach(model.manualCollections) { summary in
                    ManualCollectionRowView(
                        summary: summary,
                        isActive: summary.id == model.activeCollectionID && model.memberPhotoIDs != nil,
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
    let select: () -> Void
    let rename: () -> Void
    let delete: () -> Void

    private var content: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.stack")
                .font(.system(size: 12))
                .frame(width: 18)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            Text(summary.collection.name)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            if summary.missingCount > 0 {
                // Jamais la couleur seule : une icône, annoncée « n photos introuvables ».
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.peach)
                    .help(ManualCollectionText.missingCount(summary.missingCount))
            }
            Text(ManualCollectionText.count(summary))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 7).fill(isActive ? Theme.selectedRow : Color.clear))
        .contentShape(Rectangle())
    }

    var body: some View {
        Button(action: select) { content }
            .buttonStyle(.plain)
            .focusable(false)
            .help(summary.collection.name)
            .contextMenu {
                Button("Renommer…", action: rename)
                Button(CollectionText.deleteMenu, role: .destructive, action: delete)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ManualCollectionText.rowLabel(summary))
            .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : [.isButton])
            .accessibilityAction(named: "Renommer…", rename)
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
            .accessibilityLabel("Quitter la collection \(summary.collection.name)")
            Button { model.removeSelectedPhotoFromActiveCollection() } label: {
                Text(ManualCollectionText.removeFromCollection)
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .disabled(model.selectionCount >= 2 || model.selectedPhotoID == nil || !model.displayedPhotos.contains { $0.id == model.selectedPhotoID })
            .help(model.selectionCount >= 2 ? GroupActionText.removeNeedsOnePhoto : ManualCollectionText.removeFromCollection)
            .accessibilityLabel("Retirer la photo sélectionnée de la collection \(summary.collection.name)")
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
