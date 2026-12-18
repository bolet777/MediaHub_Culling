import CullingCore
import Foundation

/// Comment passer de la liste de photos affichée par la grille à la nouvelle, **sans** calcul de différence
/// quadratique (slice 012, `data-model.md`, § 1).
///
/// - `unchanged` : rien à faire ;
/// - `cells` : retraits (indices de l'**ancienne** liste), insertions et rechargements (indices de la **nouvelle**) ;
///   n'est produit que si les photos communes gardent le **même ordre relatif** et si l'on ne retire ni n'insère
///   plus de `maximumIndividual` cellules ;
/// - `reload` : tout recharger (ordre changé, trop de changements, identifiant en double).
///
/// Le calcul est linéaire en `old.count + new.count` : ni `difference(from:)`, ni recherche linéaire dans une boucle.
public enum GridUpdatePlan: Equatable, Sendable {
    case unchanged
    case cells(removals: [Int], insertions: [Int], reloads: [Int])
    case reload

    public static func make(old: [Photo], new: [Photo], maximumIndividual: Int) -> GridUpdatePlan {
        if old == new { return .unchanged }
        // Slice 090 : mêmes identifiants dans le même ordre (cas d'une photo relue après une écriture) :
        // une seule passe, position par position. Même résultat que le calcul général ci-dessous.
        if old.count == new.count, old.elementsEqual(new, by: { $0.id == $1.id }) {
            var seen = Set<Int64>(minimumCapacity: old.count)
            for photo in old where !seen.insert(photo.id).inserted { return .reload }
            let reloads = new.indices.filter { old[$0] != new[$0] }
            return .cells(removals: [], insertions: [], reloads: reloads)
        }

        var oldIndex: [Int64: Int] = [:]
        oldIndex.reserveCapacity(old.count)
        for (index, photo) in old.enumerated() {
            if oldIndex.updateValue(index, forKey: photo.id) != nil { return .reload }
        }
        var newIndex: [Int64: Int] = [:]
        newIndex.reserveCapacity(new.count)
        for (index, photo) in new.enumerated() {
            if newIndex.updateValue(index, forKey: photo.id) != nil { return .reload }
        }

        var removals: [Int] = []
        var commonOld: [Int64] = []
        for (index, photo) in old.enumerated() {
            if newIndex[photo.id] == nil { removals.append(index) } else { commonOld.append(photo.id) }
        }
        var insertions: [Int] = []
        var reloads: [Int] = []
        var commonNew: [Int64] = []
        for (index, photo) in new.enumerated() {
            if let previous = oldIndex[photo.id] {
                commonNew.append(photo.id)
                if old[previous] != photo { reloads.append(index) }
            } else {
                insertions.append(index)
            }
        }
        guard commonOld == commonNew else { return .reload }
        guard removals.count + insertions.count <= maximumIndividual else { return .reload }
        return .cells(removals: removals, insertions: insertions, reloads: reloads)
    }
}
