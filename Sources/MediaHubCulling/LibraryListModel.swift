import Combine
import CullingCore
import Foundation

/// Chantier D2 : liste des bibliothèques du catalogue et nombre de photos de chacune, tenus à jour par deux
/// observations du catalogue. `AppModel` garde la bibliothèque affichée et tout ce qui suit un changement de liste.
@MainActor
final class LibraryListModel: ObservableObject {
    @Published private(set) var libraries: [Bibliotheque] = []
    @Published private(set) var photoCounts: [Int64: Int] = [:]
    private var librarySubscription: CatalogSubscription?
    private var countSubscription: CatalogSubscription?

    /// Observe les bibliothèques et leurs comptes, puis lit la liste tout de suite ; la rend.
    func observe(catalog: Catalog) -> [Bibliotheque] {
        librarySubscription = catalog.observeLibraries { [weak self] in self?.libraries = $0 }
        countSubscription = catalog.observePhotoCounts { [weak self] in self?.photoCounts = $0 }
        let known = (try? catalog.libraries()) ?? []
        libraries = known
        return known
    }

    /// Relit la liste après une écriture qui la change (accès, activation d'écriture). Sans catalogue ou en cas
    /// d'échec de lecture, la liste reste telle quelle.
    func reload(from catalog: Catalog?) {
        if let listed = try? catalog?.libraries() { libraries = listed }
    }

    func replace(with libraries: [Bibliotheque]) {
        self.libraries = libraries
    }

    func library(id: Int64?) -> Bibliotheque? {
        libraries.first { $0.id == id }
    }
}
