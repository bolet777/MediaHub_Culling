import CullingCore

/// Clic sur une étoile (vignette ou inspecteur). Recliquer 1 alors que la cible est déjà à 1 retire la note.
enum ThumbnailStarClick {
    static func value(clicked rank: Int, current: Int?) -> PhotoRating? {
        if rank == 1, current == 1 { return nil }
        return PhotoRating(rank)
    }

    /// Rang affiché 1…5, ou `nil` pour sans note / mixte / à vérifier.
    static func currentStarValue(from rating: PhotoRating?) -> Int? {
        rating?.value
    }
}