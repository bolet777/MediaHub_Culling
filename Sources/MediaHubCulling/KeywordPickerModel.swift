import Combine
import CullingCore
import Foundation

/// Sélecteur d'ajout de mots-clés de l'inspecteur : ouvert ou non, requête, cibles figées à l'ouverture, avis.
/// Associe dans le catalogue seulement ; décider d'écrire dans les fichiers reste à l'app.
@MainActor
final class KeywordPickerModel: ObservableObject {
    /// Ce qu'une association a réellement posé, pour décider ensuite d'écrire dans les fichiers.
    struct Association {
        let libraryID: Int64
        let photoIDs: [Int64]
        let components: [String]
        let pathKey: String
        /// Photos qui n'avaient pas encore ce mot-clé dans Culling : ce qu'« Annuler » retire.
        var inserted: [Int64] = []
    }

    @Published private(set) var isOpen = false
    /// Champ de recherche, lié à la saisie.
    @Published var query = ""
    @Published private(set) var notice: String?
    /// Photos visées, figées à l'ouverture : changer de sélection ensuite ferme le menu (`AppModel.selection`).
    private(set) var targetIDs: [Int64] = []
    private var targetLibrary: Int64?

    func open(targets ids: [Int64], libraryID: Int64) {
        targetIDs = ids
        targetLibrary = libraryID
        query = ""
        notice = nil
        isOpen = true
    }

    func close() {
        isOpen = false
        query = ""
        targetIDs = []
        targetLibrary = nil
    }

    func setNotice(_ text: String?) {
        notice = text
    }

    func choices(in catalog: Catalog?) -> [LibraryKeyword] {
        guard let catalog, let library = targetLibrary else { return [] }
        // Slice 098 : un mot-clé posé dans Culling reste proposé après le retrait de sa dernière association.
        let all = (try? catalog.assignableKeywords(inLibrary: library)) ?? []
        return KeywordListSearch.filter(all, by: query)
    }

    func addKnown(pathKey: String, displayPath: String, components: [String], in catalog: Catalog?) -> Association? {
        guard let catalog, let library = targetLibrary else { return nil }
        let ids = targetIDs
        do {
            let outcome = try catalog.associateKeyword(
                pathKey: pathKey, displayPath: displayPath, photoIDs: ids, libraryID: library
            )
            notice = outcome.missing.isEmpty ? nil : AppShellText.keywordTargetMissing
            return Association(
                libraryID: library, photoIDs: outcome.associated, components: components, pathKey: pathKey,
                inserted: outcome.inserted
            )
        } catch {
            notice = AppShellText.keywordAssociationNotSaved
            return nil
        }
    }

    func create(from raw: String, in catalog: Catalog?) -> Association? {
        guard let catalog, let library = targetLibrary else { return nil }
        do {
            let outcome = try catalog.createAndAssociateKeyword(rawName: raw, photoIDs: targetIDs, libraryID: library)
            let components = outcome.displayPath.components(separatedBy: KeywordNormalization.componentSeparator)
            notice = outcome.missing.isEmpty ? nil : AppShellText.keywordTargetMissing
            return Association(
                libraryID: library, photoIDs: outcome.associated, components: components, pathKey: outcome.pathKey,
                inserted: outcome.inserted
            )
        } catch KeywordAssociationError.emptyName {
            notice = nil
            return nil
        } catch {
            notice = AppShellText.keywordAssociationNotSaved
            return nil
        }
    }
}
