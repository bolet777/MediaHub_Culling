import CullingCore
import CullingMedia
import Foundation

/// Référence immuable capturée depuis la vignette cliquée (slice 059).
struct SimilarPhotoReference: Sendable, Equatable {
    let entryIdentity: Int64
    let analyzedAssetID: Int64
    let libraryID: Int64
    let displayFileName: String
    let vectorSpaceID: String
    let sourceBinding: SemanticSourceBinding
    let vector: [Float]
    let provenance: RankedEntry.Provenance

    init(
        entryIdentity: Int64,
        analyzedAssetID: Int64,
        libraryID: Int64,
        displayFileName: String,
        vectorSpaceID: String,
        sourceBinding: SemanticSourceBinding,
        vector: [Float],
        provenance: RankedEntry.Provenance
    ) {
        precondition(!vectorSpaceID.isEmpty)
        precondition(!vector.isEmpty && vector.allSatisfy(\.isFinite))
        precondition(sourceBinding.libraryId == libraryID)
        self.entryIdentity = entryIdentity
        self.analyzedAssetID = analyzedAssetID
        self.libraryID = libraryID
        self.displayFileName = displayFileName
        self.vectorSpaceID = vectorSpaceID
        self.sourceBinding = sourceBinding
        self.vector = vector
        self.provenance = provenance
    }
}

/// Identité capturée au clic droit, avant toute résolution de vecteur.
struct SimilarPhotoReferenceRequest: Sendable, Equatable {
    let entryIdentity: Int64
    let libraryID: Int64
    let displayFileName: String
}

enum SimilarPhotoReferenceUnavailableReason: Sendable, Equatable {
    case notAnalyzed
    case invalidVector
    case otherSpace
    case staleSource
    case unsupported
}

enum SimilarPhotoReferenceResolution: Sendable, Equatable {
    case available(SimilarPhotoReference)
    case needsAnalysis(SimilarPhotoReferenceUnavailableReason)
}

enum SimilarPhotoSessionSort: Sendable, Equatable {
    case proximity
    case pathAscending
    case pathDescending
}

enum SimilarPhotoSearchFailure: Sendable, Equatable {
    case invalidResolvedReference
    case referenceResolutionFailed
    case rankingFailed
}

/// État structuré ; les textes visibles appartiennent exclusivement à l’UI.
enum SimilarPhotoSearchState: Sendable, Equatable {
    case inactive
    case resolvingReference(request: SimilarPhotoReferenceRequest, generation: UInt64)
    case searching(reference: SimilarPhotoReference, generation: UInt64)
    case result(reference: SimilarPhotoReference, coverage: CoverageReport, generation: UInt64)
    case referenceNeedsAnalysis(
        request: SimilarPhotoReferenceRequest,
        reason: SimilarPhotoReferenceUnavailableReason,
        generation: UInt64
    )
    case noComparableCandidate(reference: SimilarPhotoReference, coverage: CoverageReport, generation: UInt64)
    case failed(SimilarPhotoSearchFailure, generation: UInt64)
}

/// Session éphémère. Le vecteur de `reference` ne peut pas être remplacé lors
/// d’un reclassement : une nouvelle référence exige une nouvelle session.
struct SimilarPhotoSearchSession {
    let reference: SimilarPhotoReference
    let generation: UInt64
    var sessionSort: SimilarPhotoSessionSort
    var state: SimilarPhotoSearchState
    var workScope: WorkScope?
}

struct SimilarPhotoRankingInput: Sendable, Equatable {
    let reference: SimilarPhotoReference
    let generation: UInt64
}

struct SimilarPhotoCandidateSnapshot: Sendable {
    let libraryID: Int64
    let generation: UInt64
    let entries: [BrowseEntry]
    let photosByID: [Int64: Photo]
    let pairs: [StoredCapturePair]
    let serveContext: SemanticEmbeddingServeContext
}

struct SimilarPhotoRankingOutput: Sendable, Equatable {
    var ranked: [RankedEntry]
    var coverage: CoverageReport
}

typealias SimilarPhotoRankingWork =
    @Sendable (SimilarPhotoRankingInput) async throws -> SimilarPhotoRankingOutput
