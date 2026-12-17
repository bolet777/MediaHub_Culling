import CullingCore

// Slice 081 : jours de prise de vue pour le filtre de date (`specs/081-filtre-date/spec.md`, FR-006, FR-011).
// Extrait d'`AppModel` comme les coordinateurs de 076 et 077 : le modèle ne garde que l'abonnement et le passage des
// jours à la projection.

/// Ce que le filtre de date sait de la vue **avant** le critère de date (portée et autres critères appliqués).
struct CaptureDayStats: Equatable {
    /// Photos sans jour ni mois de dossier, exclues dès qu'un critère de date est posé (« pas encore lues »
    /// comprises).
    var undated: Int
    /// Parmi elles, celles que la passe de lecture n'a pas encore vues.
    var unread: Int
    /// Slice 083 : photos datées d'après leur dossier dont le mois est coupé par l'intervalle posé, donc exclues.
    var folderPartial: Int = 0
    /// Premier et dernier jour daté de la vue : ouverture de « Du » et de « Au » (décision Q1).
    var first: CaptureDay?
    var last: CaptureDay?

    /// `range` : l'intervalle posé, pour compter les mois de dossier qu'il coupe. Premier et dernier jour : EXIF
    /// seulement.
    static func measure(
        _ photos: [Photo], in snapshot: CaptureDaySnapshot, range: CaptureDayRange? = nil
    ) -> CaptureDayStats {
        var stats = CaptureDayStats(undated: 0, unread: 0, first: nil, last: nil)
        for photo in photos {
            guard let day = snapshot.days[photo.id] else {
                if let month = snapshot.folderMonths[photo.id] {
                    if let range, !range.covers(month) { stats.folderPartial += 1 }
                    continue
                }
                stats.undated += 1
                if !snapshot.readWithoutDay.contains(photo.id) { stats.unread += 1 }
                continue
            }
            if stats.first.map({ day < $0 }) ?? true { stats.first = day }
            if stats.last.map({ day > $0 }) ?? true { stats.last = day }
        }
        return stats
    }
}

/// Observation des jours de la bibliothèque, active **seulement** pendant qu'un critère de date est posé (filtre
/// appliqué, brouillon du panneau, portée d'une collection v3). Lecture hors du thread principal, livrée sur lui.
@MainActor
final class CaptureDayFilterSource {
    private(set) var snapshot: CaptureDaySnapshot?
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
        subscription = catalog.observeCaptureDays(inLibrary: libraryID) { [weak self] snapshot in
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
