import CullingCore
import CullingMedia

/// Phrases exactes de `contracts/notation.md`, section 6. Pures.
enum RatingText {
    static func groupResult(
        stars: PhotoRating?, total: Int, changed: Int, already: Int, missing: Int
    ) -> String {
        if changed == 0, already == 0, missing == total, total > 0 {
            return total == 1
                ? L10n.text("RatingText.groupResult.allMissingOne")
                : L10n.text("RatingText.groupResult.allMissingMany", total)
        }
        if changed == 0 { return L10n.text("RatingText.groupResult.noneChanged") }
        var text = head(stars: stars, changed: changed)
        if already > 0 {
            if stars != nil {
                text += already == 1
                    ? L10n.text("RatingText.groupResult.suffix.wasAlreadyOne")
                    : L10n.text("RatingText.groupResult.suffix.wasAlreadyMany", already)
            } else {
                text += already == 1
                    ? L10n.text("RatingText.groupResult.suffix.wasAlreadyUnratedOne")
                    : L10n.text("RatingText.groupResult.suffix.wasAlreadyUnratedMany", already)
            }
        }
        if missing > 0 {
            text += missing == 1
                ? L10n.text("RatingText.groupResult.suffix.missingOne")
                : L10n.text("RatingText.groupResult.suffix.missingMany", missing)
        }
        return text
    }

    static func groupError(count: Int) -> String {
        count <= 1
            ? L10n.text("RatingText.groupError.one")
            : L10n.text("RatingText.groupError.many", count)
    }

    static func restored(count: Int, missing: Int) -> String {
        var text = L10n.plural("RatingText.restored", count: count)
        if missing > 0 {
            text += missing == 1
                ? L10n.text("RatingText.groupResult.suffix.missingOne")
                : L10n.text("RatingText.groupResult.suffix.missingMany", missing)
        }
        return text
    }

    static func undoActionName(stars: PhotoRating?, count: Int) -> String {
        let name = CoreModelL10n.groupRatingStateName(stars)
        return L10n.text("RatingText.undoActionName", name, Format.photoCount(count))
    }

    private static func head(stars: PhotoRating?, changed: Int) -> String {
        if let stars {
            let name = CoreModelL10n.groupRatingStateName(stars).lowercased()
            return changed == 1
                ? L10n.text("RatingText.groupResult.ratedOne", name)
                : L10n.text("RatingText.groupResult.ratedMany", changed, name)
        }
        return L10n.plural("RatingText.notesCleared", count: changed)
    }
}