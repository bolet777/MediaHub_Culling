import CullingCore
import CullingMedia

/// Phrases exactes de `contracts/notation.md`, section 6. Pures.
enum RatingText {
    static func groupResult(
        stars: PhotoRating?, total: Int, changed: Int, already: Int, missing: Int
    ) -> String {
        if changed == 0, already == 0, missing == total, total > 0 {
            return total == 1
                ? "Cette photo n'est plus dans la bibliothèque. Aucune note n'a été enregistrée."
                : "Aucune des \(total) photos n'existe plus. Aucune note n'a été enregistrée."
        }
        if changed == 0 { return "Aucune photo n'a changé de note." }
        var text = head(stars: stars, changed: changed)
        if already > 0 {
            if stars != nil {
                text += already == 1 ? " 1 l'était déjà." : " \(already) l'étaient déjà."
            } else {
                text += already == 1 ? " 1 était déjà sans note." : " \(already) étaient déjà sans note."
            }
        }
        if missing > 0 {
            text += missing == 1 ? " 1 n'existe plus." : " \(missing) n'existent plus."
        }
        return text
    }

    static func groupError(count: Int) -> String {
        count <= 1
            ? "La note n'a pas été enregistrée. La photo garde sa note précédente."
            : "La note n'a pas été enregistrée. Aucune des \(count) photos n'a été modifiée."
    }

    static func restored(count: Int, missing: Int) -> String {
        let noun = count <= 1 ? "photo" : "photos"
        var text = "Notes précédentes rétablies pour \(count) \(noun)."
        if missing > 0 {
            text += missing == 1 ? " 1 n'existe plus." : " \(missing) n'existent plus."
        }
        return text
    }

    static func undoActionName(stars: PhotoRating?, count: Int) -> String {
        let name = stars.map { GroupRatingSummary.stateName($0) } ?? "Sans note"
        return "\(name), \(count) \(count <= 1 ? "photo" : "photos")"
    }

    private static func head(stars: PhotoRating?, changed: Int) -> String {
        if let stars {
            let name = GroupRatingSummary.stateName(stars).lowercased()
            return changed == 1 ? "1 photo notée \(name)." : "\(changed) photos notées \(name)."
        }
        return changed == 1 ? "Notes retirées pour 1 photo." : "Notes retirées pour \(changed) photos."
    }
}
