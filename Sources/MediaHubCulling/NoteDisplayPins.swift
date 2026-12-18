import CullingCore
import Foundation

/// Slice 089 : note qu'un geste vient d'enregistrer, montrée avant la relecture de toute la bibliothèque.
///
/// Ce n'est pas une copie optimiste : la valeur épinglée est relue dans le catalogue, par clé, juste
/// après l'écriture. L'épingle protège seulement l'intention de Culling (`ratings`, `ratingClears`)
/// contre une relecture commencée avant le geste : GRDB relit en parallèle, et un instantané pris
/// avant l'écriture peut arriver après. Elle tombe dès qu'une relecture publie la même intention,
/// ou après `lifetime` : passé ce délai, la relecture fait foi.
struct NoteDisplayPins {
    struct Pin: Equatable {
        var rating: PhotoRating?
        var clearIdentity: String?
        var pinnedAt: Date
    }

    static let lifetime: TimeInterval = 2

    private(set) var pins: [Int64: Pin] = [:]

    var isEmpty: Bool { pins.isEmpty }

    mutating func pin(_ photoID: Int64, from committed: NoteSourcesSnapshot, at date: Date) {
        pins[photoID] = Pin(
            rating: committed.ratings[photoID], clearIdentity: committed.clears[photoID], pinnedAt: date
        )
    }

    /// Garde l'intention épinglée dans un instantané qui ne la contient pas encore. Retire les
    /// épingles que l'instantané confirme et celles qui ont dépassé leur durée.
    mutating func protect(_ snapshot: inout NoteSourcesSnapshot, now: Date) {
        for (photoID, pin) in pins {
            let confirmed = snapshot.ratings[photoID] == pin.rating
                && snapshot.clears[photoID] == pin.clearIdentity
            if confirmed || now.timeIntervalSince(pin.pinnedAt) > Self.lifetime {
                pins[photoID] = nil
                continue
            }
            snapshot.ratings[photoID] = pin.rating
            snapshot.clears[photoID] = pin.clearIdentity
        }
    }

    mutating func removeAll() {
        pins.removeAll()
    }
}
