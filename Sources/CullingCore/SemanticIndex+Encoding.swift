import Foundation
import GRDB

// MARK: - Encodage, invalidation et commit (slice 041)
extension SemanticIndex {
    public func markStaleIfBindingDrift(assetID: Int64, vectorSpaceID: String, photo: Photo) throws -> Bool {
        guard let stored = try storedEmbedding(assetID: assetID, vectorSpaceID: vectorSpaceID) else { return false }
        guard stored.state == .valid else { return false }
        guard !stored.sourceBinding.matches(photo: photo) else { return false }
        try markStale(assetID: assetID, vectorSpaceID: vectorSpaceID)
        return true
    }

    /// Avant encodage : une dérive de binding remet en jeu un ancien `failed`/`unsupported` (tentatives épuisées).
    public func reconcileStoredBindingForIndexing(assetID: Int64, vectorSpaceID: String, photo: Photo) throws {
        guard let stored = try storedEmbedding(assetID: assetID, vectorSpaceID: vectorSpaceID) else { return }
        guard !stored.sourceBinding.matches(photo: photo) else { return }
        switch stored.state {
        case .valid:
            try markStale(assetID: assetID, vectorSpaceID: vectorSpaceID)
        case .failed, .unsupported:
            try recordPending(photo: photo, vectorSpaceID: vectorSpaceID)
        case .inProgress, .pending, .stale:
            break
        }
    }

    /// Invalide l'espace : `valid` → `stale`, `inProgress` → `pending`, jeton d'epoch incrémenté.
    @discardableResult
    public func markAllStale(vectorSpaceID: String) throws -> Int {
        let now = Date().timeIntervalSince1970
        return try pool.write { db in
            try SemanticIndexStore.bumpEncodingEpoch(db: db, vectorSpaceID: vectorSpaceID)
            let staleCount = try SemanticIndexStore.markAllValidStale(db: db, vectorSpaceID: vectorSpaceID, now: now)
            _ = try SemanticIndexStore.resetInProgress(
                db: db, vectorSpaceID: vectorSpaceID, preservingSessionIDs: [], now: now
            )
            return staleCount
        }
    }

    public func beginEncoding(
        photo: Photo,
        vectorSpaceID: String,
        catalogInstanceID: UUID,
        encodingSessionID: UUID
    ) throws -> SemanticEncodingCapture {
        let binding = SemanticSourceBinding.from(photo: photo)
        let (sequence, epoch) = try pool.write { db -> (Int64, Int64) in
            let epoch = try SemanticIndexStore.encodingEpoch(db: db, vectorSpaceID: vectorSpaceID)
            let previous = try SemanticIndexStore.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            let next = previous + 1
            var preservedAttempts = 0
            if let row = try SemanticIndexStore.fetchRow(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID) {
                let stored = SemanticIndexStore.embedding(from: row)
                if stored.sourceBinding.matches(photo: photo) {
                    preservedAttempts = stored.attemptCount
                }
            }
            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: photo.id,
                vectorSpaceID: vectorSpaceID,
                state: .inProgress,
                source: binding,
                vector: nil,
                failureReason: nil,
                attemptCount: preservedAttempts,
                encodingSequence: next,
                encodingSessionID: encodingSessionID.uuidString
            )
            return (next, epoch)
        }
        return SemanticEncodingCapture(
            catalogInstanceID: catalogInstanceID,
            assetID: photo.id,
            binding: binding,
            vectorSpaceID: vectorSpaceID,
            encodingSequence: sequence,
            encodingEpoch: epoch
        )
    }

    public func commitValid(
        capture: SemanticEncodingCapture,
        vector: Data,
        expectedVectorByteCount: Int,
        currentPhoto: Photo?,
        isCancelled: Bool
    ) throws -> SemanticEncodingCommitOutcome {
        guard capture.catalogInstanceID == catalogInstanceID else { return .superseded }
        guard vector.count == expectedVectorByteCount else { return .vectorRejected }
        if simulateDiskFullOnNextWrite {
            simulateDiskFullOnNextWrite = false
            return .diskFull
        }
        return try pool.write { db in
            guard let row = try SemanticIndexStore.fetchRow(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            else { return .superseded }
            let rowSeq: Int64 = row["encoding_seq"]
            guard rowSeq == capture.encodingSequence else { return .superseded }
            guard let space = try SemanticIndexStore.vectorSpaceRow(db: db, id: capture.vectorSpaceID),
                  (try? SemanticVectorFP16.validate(vector, space: space)) != nil
            else { return .vectorRejected }
            guard (row["vector_space_id"] as String) == capture.vectorSpaceID else { return .superseded }

            let epoch = try SemanticIndexStore.encodingEpoch(db: db, vectorSpaceID: capture.vectorSpaceID)
            guard epoch == capture.encodingEpoch else {
                try SemanticIndexStore.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .spaceInvalidated
            }

            if isCancelled {
                try SemanticIndexStore.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .cancelled
            }

            guard let currentPhoto else {
                if (row["state"] as String) == SemanticEmbeddingState.valid.rawValue {
                    try SemanticIndexStore.markStaleInTransaction(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                }
                try SemanticIndexStore.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .photoRemoved
            }

            guard capture.binding.matches(photo: currentPhoto) else {
                let stored = SemanticIndexStore.embedding(from: row)
                if stored.state == .valid, !stored.sourceBinding.matches(photo: currentPhoto) {
                    try SemanticIndexStore.markStaleInTransaction(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                }
                try SemanticIndexStore.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .sourceChanged
            }

            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: capture.assetID,
                vectorSpaceID: capture.vectorSpaceID,
                state: .valid,
                source: capture.binding,
                vector: vector,
                failureReason: nil,
                attemptCount: 0,
                encodingSequence: capture.encodingSequence,
                encodingSessionID: nil
            )
            return .committed
        }
    }

    public func markUnsupported(photo: Photo, vectorSpaceID: String, reason: String) throws {
        try pool.write { db in
            let seq = try SemanticIndexStore.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: photo.id,
                vectorSpaceID: vectorSpaceID,
                state: .unsupported,
                source: .from(photo: photo),
                vector: nil,
                failureReason: reason,
                attemptCount: 0,
                encodingSequence: seq
            )
        }
    }

    /// Annulation ou abandon avant échec encodable : repasse en `pending` sans incrémenter `attempt_count`.
    public func revertEncodingToPending(capture: SemanticEncodingCapture) throws -> SemanticEncodingCommitOutcome {
        guard capture.catalogInstanceID == catalogInstanceID else { return .superseded }
        return try pool.write { db in
            guard let row = try SemanticIndexStore.fetchRow(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            else { return .superseded }
            let rowSeq: Int64 = row["encoding_seq"]
            guard rowSeq == capture.encodingSequence else { return .superseded }
            if (row["state"] as String) == SemanticEmbeddingState.valid.rawValue {
                return .superseded
            }
            try SemanticIndexStore.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            return .cancelled
        }
    }

    public func commitFailed(capture: SemanticEncodingCapture, reason: String) throws -> SemanticEncodingCommitOutcome {
        guard capture.catalogInstanceID == catalogInstanceID else { return .superseded }
        return try pool.write { db in
            guard let row = try SemanticIndexStore.fetchRow(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            else { return .superseded }
            let rowSeq: Int64 = row["encoding_seq"]
            guard rowSeq == capture.encodingSequence else { return .superseded }

            let epoch = try SemanticIndexStore.encodingEpoch(db: db, vectorSpaceID: capture.vectorSpaceID)
            guard epoch == capture.encodingEpoch else {
                try SemanticIndexStore.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .spaceInvalidated
            }

            if (row["state"] as String) == SemanticEmbeddingState.valid.rawValue {
                return .superseded
            }

            let attempts: Int = row["attempt_count"] as Int
            try SemanticIndexStore.upsertEmbedding(
                db: db,
                assetID: capture.assetID,
                vectorSpaceID: capture.vectorSpaceID,
                state: .failed,
                source: capture.binding,
                vector: nil,
                failureReason: reason,
                attemptCount: attempts + 1,
                encodingSequence: capture.encodingSequence,
                encodingSessionID: nil
            )
            return .failedRecorded
        }
    }
}
