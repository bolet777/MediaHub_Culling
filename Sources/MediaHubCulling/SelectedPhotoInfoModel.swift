import Combine
import CullingCore

/// Mots-clés et personnes de la photo sélectionnée, lus dans le catalogue (chantier C1, extrait d'`AppModel`).
/// Chaque réponse est rangée avec la photo qu'elle décrit : une réponse lente pour une photo qui n'est plus
/// sélectionnée est ignorée, et rien n'est montré tant que le catalogue n'a pas répondu pour CETTE photo.
@MainActor
final class SelectedPhotoInfoModel: ObservableObject {
    /// Ce que le catalogue contient pour `keywordInfoPhotoID`, jamais pour une autre photo.
    @Published private var keywordInfo: PhotoKeywordInfo = .pending
    private var keywordInfoPhotoID: Int64?
    /// Ce que le catalogue contient pour les personnes de `peopleInfoPhotoID`, jamais pour une autre photo.
    @Published private var peopleInfo: PhotoPeopleInfo = .pending
    private var peopleInfoPhotoID: Int64?
    private var keywordSubscription: CatalogSubscription?
    private var peopleInfoSubscription: CatalogSubscription?

    /// Mots-clés de `photoID`, ou « pas encore lus » tant que le catalogue n'a pas répondu pour elle.
    func keywords(of photoID: Int64?) -> PhotoKeywordInfo {
        guard let photoID, keywordInfoPhotoID == photoID else { return .pending }
        return keywordInfo
    }

    /// Personnes de `photoID`, ou « pas encore lues » tant que le catalogue n'a pas répondu pour elle.
    func people(of photoID: Int64?) -> PhotoPeopleInfo {
        guard let photoID, peopleInfoPhotoID == photoID else { return .pending }
        return peopleInfo
    }

    /// Oublie la photo précédente et suit `photoID` dans le catalogue. `isSelected` dit, à l'arrivée de
    /// chaque réponse, si la photo est encore la sélection.
    func follow(_ photoID: Int64?, in catalog: Catalog?, isSelected: @escaping @MainActor (Int64) -> Bool) {
        keywordSubscription = nil
        keywordInfo = .pending
        keywordInfoPhotoID = nil
        peopleInfoSubscription = nil
        peopleInfo = .pending
        peopleInfoPhotoID = nil
        if let catalog, let id = photoID {
            peopleInfoSubscription = catalog.observePeopleInfo(forPhoto: id) { [weak self] info in
                guard let self, isSelected(id) else { return }
                self.peopleInfo = info
                self.peopleInfoPhotoID = id
            }
        }
        guard let catalog, let id = photoID else { return }
        keywordSubscription = catalog.observeKeywordInfo(forPhoto: id) { [weak self] info in
            guard let self, isSelected(id) else { return }
            self.keywordInfo = info
            self.keywordInfoPhotoID = id
        }
    }

    func stopObserving() {
        keywordSubscription = nil
        peopleInfoSubscription = nil
    }
}
