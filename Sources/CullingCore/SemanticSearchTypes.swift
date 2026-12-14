import Foundation

/// Nombre maximal d’entrées classées affichées (FR-006).
public enum SearchCut {
    public static let limit = 200
}

/// Nombre maximal de résultats d’une recherche par photo (slice 059, FR-010).
///
/// Cette coupe est distincte de `SearchCut` afin que la recherche par contenu
/// conserve son défaut historique de 200 entrées.
public enum SimilarPhotoSearchCut {
    public static let limit = 30
}

/// Plafond de la matrice résidente de vecteurs servis (FR-019).
public enum SearchCorpusLimit {
    public static let rows = 130_000
}

/// Raison pour laquelle une entrée présentée n’est pas éligible au classement.
public enum IneligibleReason: String, Sendable, Hashable, Codable, CaseIterable {
    case pending
    case inProgress
    case failed
    case unsupported
    case stale
    case notIndexed
    case coveredByJPEG
    case coupleMemberWithoutOwnVector
    case missingPhoto
    case hiddenLibrary
    case otherSpace
    /// Vecteur valide de l’espace v1, sans vecteur valide v2.
    case legacyRecipe
}

/// Bilan de couverture sur les entrées présentées avant coupe (FR-014).
public struct CoverageReport: Sendable, Equatable {
    /// Entrées présentées (T).
    public var entriesInView: Int
    /// Entrées éligibles (E).
    public var eligible: Int
    /// Entrées montrées : `min(E, SearchCut.limit)`.
    public var shown: Int
    /// Comptes par raison d’inéligibilité (hors T pour `coveredByJPEG` si non entrée).
    public var ineligible: [IneligibleReason: Int]

    public init(
        entriesInView: Int,
        eligible: Int,
        shown: Int,
        ineligible: [IneligibleReason: Int] = [:]
    ) {
        self.entriesInView = entriesInView
        self.eligible = eligible
        self.shown = shown
        self.ineligible = ineligible
    }

    /// Invariant : E + Σ ineligible = T.
    public var satisfiesInvariant: Bool {
        let sum = ineligible.values.reduce(0, +)
        return eligible + sum == entriesInView
    }

    public static func shownCount(eligible: Int, limit: Int = SearchCut.limit) -> Int {
        min(eligible, max(0, limit))
    }
}

/// Description validée et son vecteur de requête (mémoire seulement).
public struct ContentQuery: Sendable, Equatable {
  public var text: String
  public var truncated: Bool
  public var generation: UInt64

  public init(text: String, truncated: Bool, generation: UInt64) {
      self.text = text
      self.truncated = truncated
      self.generation = generation
  }
}

/// Raison d’un refus de lancer ou d’afficher une recherche.
public enum ContentSearchRefusal: Sendable, Equatable {
    case noModel
    case modelInvalid(String)
    case modelUnavailable
    case tooLarge
    case libraryOffline
    case nothingAnalyzedInView
}

/// Entrée classée (score interne, jamais publié vers l’interface).
public struct RankedEntry: Sendable, Equatable {
    public enum Provenance: String, Sendable, Codable {
        case own
        case jpegOfCouple
    }

    public var entryIdentity: Int64
    public var analyzedFileID: Int64
    public var rank: Int
    public var provenance: Provenance
    public var score: Float

    public init(
        entryIdentity: Int64,
        analyzedFileID: Int64,
        rank: Int,
        provenance: Provenance,
        score: Float
    ) {
        self.entryIdentity = entryIdentity
        self.analyzedFileID = analyzedFileID
        self.rank = rank
        self.provenance = provenance
        self.score = score
    }
}

/// Verdict proximité en tête ([slice 046](../../specs/046-rien-ne-ressort/data-model.md)).
public enum ContentMatchStrength: Equatable, Sendable {
    case clear
    case weak
}

/// État observable de la recherche par contenu (mémoire, non persisté).
public enum ContentSearchState: Sendable, Equatable {
    case inactive
    case preparing
    case searching
    case result(
        query: ContentQuery,
        coverage: CoverageReport,
        matchStrength: ContentMatchStrength,
        newlyAnalyzedSinceQuery: Int,
        showDespiteWeakMatch: Bool
    )
    case refused(ContentSearchRefusal)
    case failed(String)
}