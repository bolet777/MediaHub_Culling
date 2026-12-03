import Foundation

/// Note personnelle d'une photo (`data-model.md`, section 1).
///
/// « Sans note » n'est pas une valeur de cette structure.
/// L'absence de ligne dans `cull_rating` ne prouve pas un effacement volontaire :
/// un effacement explicite est une ligne de `cull_rating_clear`. Il n'existe pas de note 0.
public struct PhotoRating: Hashable, Sendable, Equatable {
    /// Entier requis, seulement 1, 2, 3, 4 ou 5.
    public var value: Int

    public init?(_ value: Int) {
        guard (1 ... 5).contains(value) else { return nil }
        self.value = value
    }
}

/// Une note à écrire pour une photo. `nil` : « Sans note » (la ligne est supprimée).
public struct RatingChange: Equatable, Sendable {
    public var photoID: Int64
    public var stars: PhotoRating?

    public init(photoID: Int64, stars: PhotoRating?) {
        self.photoID = photoID
        self.stars = stars
    }
}

/// Note d'avant une écriture, relevée dans la transaction, pour les photos réellement changées.
/// Effacement explicite tel qu'il était avant une écriture de groupe.
public struct RatingClearMark: Equatable, Sendable {
    public var identity: String
    public var clearedAt: Double

    public init(identity: String, clearedAt: Double) {
        self.identity = identity
        self.clearedAt = clearedAt
    }
}

public struct PreviousRating: Equatable, Sendable {
    public var photoID: Int64
    public var stars: PhotoRating?
    public var clear: RatingClearMark?

    public init(photoID: Int64, stars: PhotoRating?, clear: RatingClearMark? = nil) {
        self.photoID = photoID
        self.stars = stars
        self.clear = clear
    }
}

/// Ce qu'a produit une écriture de note.
public enum RatingWriteResult: Sendable, Equatable {
    /// La ligne a été créée, remplacée ou supprimée.
    case changed
    /// L'état demandé était déjà l'état enregistré : rien n'a été écrit.
    case unchanged
    /// La photo n'existe pas (ou plus) dans `src_asset` : rien n'a été écrit.
    case photoNotFound
}

/// Bilan d'une écriture groupée. Les tableaux suivent l'ordre de l'entrée, doublons écartés.
public struct GroupRatingResult: Equatable, Sendable {
    public var changed: [Int64]
    public var unchanged: [Int64]
    public var missing: [Int64]
    public var previous: [PreviousRating]

    public init(changed: [Int64], unchanged: [Int64], missing: [Int64], previous: [PreviousRating]) {
        self.changed = changed
        self.unchanged = unchanged
        self.missing = missing
        self.previous = previous
    }
}
