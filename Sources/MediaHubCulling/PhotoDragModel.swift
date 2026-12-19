import Combine
import CullingCore
import CullingMedia

/// État d'un glissement de photos vers une collection (chantier C6, extrait d'`AppModel`) : les photos figées
/// au départ, leur nombre et la surbrillance de la ligne survolée. N'écrit jamais rien : le dépôt (qui écrit
/// des appartenances dans le catalogue) et le refus restent dans `AppModel`.
@MainActor
final class PhotoDragModel: ObservableObject {
    /// Nombre de photos du glissement en cours. `nil` : aucun glissement. La barre s'en sert pour laisser passer les clics.
    @Published private(set) var count: Int?
    /// Collection sous le pointeur pendant le glissement.
    @Published private(set) var cue: PhotoDropCue?
    /// Photos figées au départ du glissement. L'annulation ne les écrit pas.
    private(set) var payload: PhotoDrag.Payload?

    func chrome(manualID: Int64) -> PhotoDropChrome {
        if case let .accept(id) = cue, id == manualID { return .accept }
        return .none
    }

    func chrome(smartID: Int64) -> PhotoDropChrome {
        if case let .refuseSmart(id) = cue, id == smartID { return .refuse }
        return .none
    }

    /// Fige les photos transportées (déjà développées par l'appelant). N'écrit rien.
    func begin(_ frozen: PhotoDrag.Payload) {
        payload = frozen
        count = frozen.photoIDs.count
        cue = nil
    }

    /// Fin du glissement sans dépôt, ou après le dépôt. N'écrit rien.
    func finish() {
        guard payload != nil || count != nil || cue != nil else { return }
        payload = nil
        count = nil
        cue = nil
    }

    func clearTarget() {
        guard cue != nil else { return }
        cue = nil
    }

    /// Surbrillance selon la ligne sous le pointeur. `acceptsManual` dit si une collection manuelle peut
    /// recevoir les photos figées (même bibliothèque, celle qui est affichée).
    func setTarget(_ target: PhotoDropTarget, acceptsManual: (_ collectionID: Int64, _ payload: PhotoDrag.Payload) -> Bool) {
        guard let payload else {
            cue = nil
            return
        }
        switch target {
        case let .manual(id):
            cue = acceptsManual(id, payload) ? .accept(id) : .refuseIncompatible
        case let .smart(id):
            cue = .refuseSmart(id)
        case .none:
            cue = .refuseIncompatible
        }
    }
}
