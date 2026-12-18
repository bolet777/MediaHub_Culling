import CullingCore

// Slice 087 : positions pour le filtre « Photos du même lieu » (`specs/087-photos-a-proximite/spec.md`, FR-006,
// FR-011). Même modèle que `CaptureDayFilterSource` (081) : `AppModel` ne garde que l'abonnement et le passage des
// positions à la projection.

/// Ce que le filtre de lieu sait de la vue **avant** le critère de lieu (portée et autres critères appliqués).
struct LocationStats: Equatable {
    /// Photos sans position, exclues dès que le critère est posé (« pas encore lues » comprises).
    var unlocated: Int
    /// Parmi elles, celles que la passe de lecture n'a pas encore vues.
    var unread: Int

    static func measure(_ photos: [Photo], in snapshot: LocationSnapshot) -> LocationStats {
        var stats = LocationStats(unlocated: 0, unread: 0)
        for photo in photos where snapshot.positions[photo.id] == nil {
            stats.unlocated += 1
            if !snapshot.readWithoutPosition.contains(photo.id) { stats.unread += 1 }
        }
        return stats
    }
}

/// Observation des positions de la bibliothèque, active **seulement** pendant qu'un critère de lieu est posé. Lecture
/// hors du thread principal, livrée sur lui.
@MainActor
final class LocationFilterSource {
    private(set) var snapshot: LocationSnapshot?
    private var subscription: CatalogSubscription?
    private var libraryID: Int64?

    var isObserving: Bool { subscription != nil }

    /// Démarre, garde ou arrête l'observation. `onChange` suit chaque instantané reçu.
    func update(
        active: Bool, catalog: Catalog?, libraryID: Int64?, onChange: @escaping @MainActor () -> Void
    ) {
        guard active, let catalog, let libraryID else {
            stop()
            return
        }
        if subscription != nil, self.libraryID == libraryID { return }
        stop()
        self.libraryID = libraryID
        subscription = catalog.observeLocations(inLibrary: libraryID) { [weak self] snapshot in
            guard let self, self.libraryID == libraryID, self.subscription != nil else { return }
            guard snapshot != self.snapshot else { return }
            self.snapshot = snapshot
            onChange()
        }
    }

    func stop() {
        subscription = nil
        snapshot = nil
        libraryID = nil
    }
}
