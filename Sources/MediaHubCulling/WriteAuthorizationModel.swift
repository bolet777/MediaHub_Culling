import Combine
import CullingCore
import Foundation

/// Slice 091 : avis d'autorisation d'écriture et signets devenus inutilisables. Seulement l'état et ses règles :
/// le modèle n'ouvre aucun signet, n'écrit ni le catalogue ni un fichier. Le parcours d'autorisation reste à l'app.
@MainActor
final class WriteAuthorizationModel: ObservableObject {
    /// Une valeur est restée dans Culling faute d'autorisation. Jamais pour un type désactivé par son menu.
    @Published private(set) var notice: WriteNotice?
    /// Signet d'écriture présent, mais macOS ne l'ouvre plus. L'avis et le menu de la bibliothèque proposent de redésigner le dossier.
    private var invalidGrants: Set<Int64> = []

    func bookmarkUsable(_ library: Bibliotheque) -> Bool {
        library.writeBookmark != nil && !invalidGrants.contains(library.id)
    }

    func menuOffersAuthorization(_ library: Bibliotheque) -> Bool {
        WriteAuthorizationRules.menuOffered(library, bookmarkUsable: bookmarkUsable(library))
    }

    /// Pose l'avis du type, seulement si la règle le veut (jamais accordé, ou signet perdu).
    func raise(_ kind: LibraryWriteKinds, library: Bibliotheque) {
        guard WriteAuthorizationRules.needsNotice(
            setting: library.writeSetting(kind), bookmarkUsable: bookmarkUsable(library)
        ) else { return }
        notice = WriteNotice(kind: kind, libraryID: library.id)
    }

    /// Retire l'avis devenu sans objet : autre bibliothèque, type accordé ou désactivé.
    func refresh(libraries: [Bibliotheque], selectedLibraryID: Int64?) {
        guard let notice else { return }
        let stillNeeded = notice.libraryID == selectedLibraryID
            && libraries.first(where: { $0.id == notice.libraryID }).map {
                WriteAuthorizationRules.needsNotice(setting: $0.writeSetting(notice.kind), bookmarkUsable: bookmarkUsable($0))
            } == true
        if !stillNeeded { self.notice = nil }
    }

    /// Une autre bibliothèque s'affiche.
    func dismiss() {
        notice = nil
    }

    func grantFailed(libraryID: Int64) {
        invalidGrants.insert(libraryID)
    }

    func grantWorks(libraryID: Int64) {
        invalidGrants.remove(libraryID)
    }
}
