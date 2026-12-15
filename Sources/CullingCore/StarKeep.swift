import Foundation

/// Règle produit : attribuer 1 à 5 étoiles peut conserver ; le rattrapage ne
/// reprend qu'une note certaine sur une photo sans décision.
public enum StarKeepRule {
    /// « Sans décision » ou « À revoir » deviennent « Conservée ».
    public static func keeps(_ decision: PhotoDecision?) -> Bool {
        decision == nil || decision == .maybe
    }

    /// Note effective de 1 à 5 déjà connue du catalogue.
    /// Une note locale de 1 à 5 compte même si le fichier contredit.
    /// Un effacement explicite, ou une lecture indéterminée sans note locale, ne compte pas.
    public static func knownStars(
        local: PhotoRating?, clearIdentity: String?, external: ExternalNote
    ) -> Int? {
        if let local { return local.value }
        if clearIdentity != nil { return nil }
        guard external.review == nil, !external.failed else { return nil }
        if case let .stars(value) = external.token, (1 ... 5).contains(value) {
            return value
        }
        return nil
    }
}

/// Note écrite par le geste, et décision d'avant si ce geste l'a changée.
public struct StarAssignment: Equatable, Sendable {
    public var rating: RatingWriteResult
    public var previousDecision: PreviousDecision?

    public init(rating: RatingWriteResult, previousDecision: PreviousDecision?) {
        self.rating = rating
        self.previousDecision = previousDecision
    }
}

/// Notes du groupe, et décisions réellement changées par ce geste.
public struct GroupStarAssignment: Equatable, Sendable {
    public var ratings: GroupRatingResult
    public var decisions: [PreviousDecision]

    public init(ratings: GroupRatingResult, decisions: [PreviousDecision]) {
        self.ratings = ratings
        self.decisions = decisions
    }
}

/// Photos dont la note ou la décision de ce geste a été rétablie.
public struct StarGestureRestore: Equatable, Sendable {
    public var ratings: GroupRatingResult
    public var decisionsRestored: [Int64]

    public init(ratings: GroupRatingResult, decisionsRestored: [Int64]) {
        self.ratings = ratings
        self.decisionsRestored = decisionsRestored
    }

    public var touchedCount: Int {
        Set(ratings.changed).union(decisionsRestored).count
    }
}

/// Décompte du rattrapage pour une bibliothèque encore visible.
public struct StarKeepLibraryCount: Equatable, Sendable {
    public var libraryID: Int64
    public var name: String
    public var photoCount: Int

    public init(libraryID: Int64, name: String, photoCount: Int) {
        self.libraryID = libraryID
        self.name = name
        self.photoCount = photoCount
    }
}
