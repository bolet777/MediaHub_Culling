import CullingCore

// Slice 087 : intentions du filtre « Photos du même lieu » (`specs/087-photos-a-proximite/spec.md`, FR-004, FR-005).
// L'observation des positions est dans `LocationFilterSource` ; `AppModel` ne garde que l'abonnement et le passage des
// positions à la projection.
extension AppModel {
    var isObservingLocations: Bool { locationSource.isObserving }

    /// Le geste de l'inspecteur : centre = position **affichée** de la photo montrée (lue dans le catalogue), figée ;
    /// remplace un lieu déjà posé ; ne touche à aucun autre critère. Sans position affichée : rien.
    func showPhotosOfSameLocation(radius: NearbyRadius) {
        guard let photoID = preview.photoID, let center = preview.location?.position,
              let photo = photos.first(where: { $0.id == photoID }) else { return }
        let name = photo.relativePath.split(separator: "/").last.map(String.init) ?? photo.relativePath
        setNearbyFilter(NearbyArea(center: center, radius: radius, referenceName: name))
    }

    /// Menu de la chip : change le rayon, garde le centre.
    func setNearbyRadius(_ radius: NearbyRadius) {
        guard var area = filterBar.filters.nearby, area.radius != radius else { return }
        area.radius = radius
        setNearbyFilter(area)
    }

    /// « 312 photos sans position GPS, exclues (dont 58 pas encore lues) » : seulement quand le lieu est posé et que
    /// des photos de la vue n'ont pas de position.
    var nearbyExclusionText: String? {
        guard filterBar.filters.nearby != nil, let stats = locationStats else { return nil }
        return NearbyFilterText.exclusion(unlocated: stats.unlocated, unread: stats.unread)
    }
}
