import Foundation
import GRDB

// MARK: - Opérations : une transaction par appel, SQL dans `SemanticIndexStore` (slice 068)

extension SemanticIndex {
    /// Invalide jetons d'encodage et lignes `inProgress` avant effacement (instance ouverte).
    public func invalidateCapturesForErase() throws {
        try requireOpen()
        let now = Date().timeIntervalSince1970
        try pool.write { db in
            for spaceID in try SemanticIndexStore.vectorSpaceIDs(db: db) {
                try SemanticIndexStore.bumpEncodingEpoch(db: db, vectorSpaceID: spaceID)
            }
            try SemanticIndexStore.resetAllInProgress(db: db, now: now)
        }
    }

    public func register(vectorSpace: SemanticVectorSpace) throws {
        try pool.write { db in
            if let stored = try SemanticIndexStore.vectorSpaceRow(db: db, id: vectorSpace.id, insertingIfAbsent: vectorSpace) {
                guard stored == vectorSpace else { throw SemanticIndexError.vectorSpaceMetadataMismatch }
            }
        }
    }

    /// Reprise explicite : remet à `pending` les `inProgress` sans session vivante.
    @discardableResult
    public func recoverAbandonedInProgress(
        vectorSpaceID: String,
        preservingSessionIDs: Set<UUID>
    ) throws -> Int {
        try requireOpen()
        let now = Date().timeIntervalSince1970
        return try pool.write { db in
            try SemanticIndexStore.resetInProgress(
                db: db, vectorSpaceID: vectorSpaceID, preservingSessionIDs: preservingSessionIDs, now: now
            )
        }
    }

    public func recordPending(photo: Photo, vectorSpaceID: String) throws {
        try pool.write { db in
            let seq = try SemanticIndexStore.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: photo.id,
                vectorSpaceID: vectorSpaceID,
                state: .pending,
                source: .from(photo: photo),
                vector: nil,
                failureReason: nil,
                attemptCount: 0,
                encodingSequence: seq
            )
        }
    }

    public func markInProgress(assetID: Int64, vectorSpaceID: String) throws {
        try pool.write { db in
            try SemanticIndexStore.markInProgress(db: db, assetID: assetID, vectorSpaceID: vectorSpaceID)
        }
    }

    public func storeValid(photo: Photo, vectorSpaceID: String, vector: Data) throws {
        if simulateDiskFullOnNextWrite {
            simulateDiskFullOnNextWrite = false
            throw SemanticIndexError.diskFull
        }
        if let space = try? vectorSpaceDefinition(id: vectorSpaceID) {
            try SemanticVectorFP16.validate(vector, space: space)
        }
        try pool.write { db in
            let seq = try SemanticIndexStore.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: photo.id,
                vectorSpaceID: vectorSpaceID,
                state: .valid,
                source: .from(photo: photo),
                vector: vector,
                failureReason: nil,
                attemptCount: 0,
                encodingSequence: max(seq, 1)
            )
        }
    }

    /// Retourne `false` si un `valid` récent ne doit pas être remplacé par un échec tardif.
    @discardableResult
    public func storeFailed(photo: Photo, vectorSpaceID: String, reason: String) throws -> Bool {
        try pool.write { db in
            let previous = try SemanticIndexStore.fetchRow(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            if let previous, SemanticEmbeddingState(rawValue: previous["state"]) == .valid {
                return false
            }
            let attempts: Int = previous.map { row in row["attempt_count"] as Int } ?? 0
            let seq = try SemanticIndexStore.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: photo.id,
                vectorSpaceID: vectorSpaceID,
                state: .failed,
                source: .from(photo: photo),
                vector: nil,
                failureReason: reason,
                attemptCount: attempts + 1,
                encodingSequence: seq
            )
            return true
        }
    }

    public func markStale(assetID: Int64, vectorSpaceID: String) throws {
        try pool.write { db in
            try SemanticIndexStore.markStaleInTransaction(db: db, assetID: assetID, vectorSpaceID: vectorSpaceID)
        }
    }

    public func storedEmbedding(assetID: Int64, vectorSpaceID: String) throws -> SemanticStoredEmbedding? {
        try pool.read { db in
            try SemanticIndexStore.fetchRow(db: db, assetID: assetID, vectorSpaceID: vectorSpaceID)
                .map(SemanticIndexStore.embedding(from:))
        }
    }

    public struct ServedEmbeddingRecord: Sendable, Equatable {
        public var vector: Data
        public var sourceBinding: SemanticSourceBinding

        public init(vector: Data, sourceBinding: SemanticSourceBinding) {
            self.vector = vector
            self.sourceBinding = sourceBinding
        }
    }

    /// Lecture « servie » : vecteur et binding issus de la même ligne SQLite.
    public func servedEmbeddingRecord(
        assetID: Int64,
        context: SemanticEmbeddingServeContext,
        photoInCatalog: Photo?
    ) throws -> ServedEmbeddingRecord? {
        try requireOpen()
        guard let photo = photoInCatalog, photo.id == assetID else { return nil }
        guard photo.state == .present || photo.state == .unavailable else { return nil }
        guard context.visibleLibraryIDs.contains(photo.libraryId) else { return nil }
        let vectorSpaceID = context.activeVectorSpaceID
        guard let stored = try storedEmbedding(assetID: assetID, vectorSpaceID: vectorSpaceID) else { return nil }
        guard stored.state == .valid else { return nil }
        guard stored.sourceBinding.matches(photo: photo) else { return nil }
        guard let vector = stored.vector,
              let space = try? vectorSpaceDefinition(id: vectorSpaceID),
              (try? SemanticVectorFP16.validate(vector, space: space)) != nil
        else { return nil }
        return ServedEmbeddingRecord(vector: vector, sourceBinding: stored.sourceBinding)
    }

    /// Vecteur servi seulement si photo présente, bibliothèque visible, espace actif et binding concordent.
    public func servedEmbedding(
        assetID: Int64,
        context: SemanticEmbeddingServeContext,
        photoInCatalog: Photo?
    ) throws -> Data? {
        try servedEmbeddingRecord(assetID: assetID, context: context, photoInCatalog: photoInCatalog)?.vector
    }

    // MARK: - Corpus (slice 042, lecture paginée)

    public struct CorpusInvalidationToken: Sendable, Equatable {
        public var vectorSpaceID: String
        public var encodingEpoch: Int64
        public var validCount: Int
        public var maxUpdatedAt: TimeInterval

        public init(
            vectorSpaceID: String,
            encodingEpoch: Int64,
            validCount: Int,
            maxUpdatedAt: TimeInterval
        ) {
            self.vectorSpaceID = vectorSpaceID
            self.encodingEpoch = encodingEpoch
            self.validCount = validCount
            self.maxUpdatedAt = maxUpdatedAt
        }
    }

    /// Jeton d’invalidation du corpus pour une bibliothèque et un espace.
    public func corpusInvalidationToken(
        libraryID: Int64,
        vectorSpaceID: String
    ) throws -> CorpusInvalidationToken {
        try requireOpen()
        return try pool.read { db in
            let epoch = try SemanticIndexStore.encodingEpoch(db: db, vectorSpaceID: vectorSpaceID)
            let summary = try SemanticIndexStore.validCorpusSummary(db: db, libraryID: libraryID, vectorSpaceID: vectorSpaceID)
            return CorpusInvalidationToken(
                vectorSpaceID: vectorSpaceID,
                encodingEpoch: epoch,
                validCount: summary.count,
                maxUpdatedAt: summary.maxUpdatedAt
            )
        }
    }

    /// Pages de lignes `valid` pour une bibliothèque (taille de page typique 4 096).
    public func readValidEmbeddingPages(
        libraryID: Int64,
        vectorSpace: SemanticVectorSpace,
        pageSize: Int,
        body: (Array<SemanticStoredEmbedding>) throws -> Void
    ) throws {
        try requireOpen()
        precondition(pageSize > 0)
        var offset = 0
        while true {
            let page = try pool.read { db in
                try SemanticIndexStore.validEmbeddingPage(
                    db: db, libraryID: libraryID, vectorSpaceID: vectorSpace.id, limit: pageSize, offset: offset
                )
            }
            if page.isEmpty { break }
            try body(page)
            if page.count < pageSize { break }
            offset += page.count
        }
    }

    public func vectorSpaceDefinition(id: String) throws -> SemanticVectorSpace? {
        try pool.read { db in try SemanticIndexStore.vectorSpaceRow(db: db, id: id) }
    }

    public func countEmbeddings(inState state: SemanticEmbeddingState, vectorSpaceID: String) throws -> Int {
        try pool.read { db in try SemanticIndexStore.countEmbeddings(db: db, state: state, vectorSpaceID: vectorSpaceID) }
    }

    public func embeddingRows(vectorSpaceID: String) throws -> [SemanticStoredEmbedding] {
        try pool.read { db in try SemanticIndexStore.embeddingRows(db: db, vectorSpaceID: vectorSpaceID) }
    }
}
