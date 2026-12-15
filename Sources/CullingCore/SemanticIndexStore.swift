import Foundation
import GRDB

/// Instructions SQL de l'index sémantique, exécutées sur une connexion fournie. N'ouvre jamais de transaction et ne
/// connaît ni le pool ni le cycle de vie du fichier : `SemanticIndex` décide et tient la transaction (slice 068).
enum SemanticIndexStore {
    static func encodingSeq(db: Database, assetID: Int64, vectorSpaceID: String) throws -> Int64 {
        try Int64.fetchOne(
            db,
            sql: "SELECT encoding_seq FROM ai_embedding WHERE asset_id = ? AND vector_space_id = ?",
            arguments: [assetID, vectorSpaceID]
        ) ?? 0
    }

    static func fetchRow(db: Database, assetID: Int64, vectorSpaceID: String) throws -> Row? {
        try Row.fetchOne(
            db,
            sql: "SELECT * FROM ai_embedding WHERE asset_id = ? AND vector_space_id = ?",
            arguments: [assetID, vectorSpaceID]
        )
    }

    static func upsertEmbedding(
        db: Database,
        assetID: Int64,
        vectorSpaceID: String,
        state: SemanticEmbeddingState,
        source: SemanticSourceBinding,
        vector: Data?,
        failureReason: String?,
        attemptCount: Int,
        encodingSequence: Int64,
        encodingSessionID: String? = nil
    ) throws {
        let now = Date().timeIntervalSince1970
        try db.execute(sql: """
            INSERT INTO ai_embedding (
                asset_id, vector_space_id, state, library_id, rel_path,
                byte_size, content_mtime,
                vector, failure_reason, attempt_count, encoding_seq, encoding_session_id, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(asset_id, vector_space_id) DO UPDATE SET
                state = excluded.state,
                library_id = excluded.library_id,
                rel_path = excluded.rel_path,
                byte_size = excluded.byte_size,
                content_mtime = excluded.content_mtime,
                vector = excluded.vector,
                failure_reason = excluded.failure_reason,
                attempt_count = excluded.attempt_count,
                encoding_seq = excluded.encoding_seq,
                encoding_session_id = excluded.encoding_session_id,
                updated_at = excluded.updated_at
            """, arguments: [
                assetID,
                vectorSpaceID,
                state.rawValue,
                source.libraryId,
                source.relativePath,
                source.fingerprint.byteSize,
                source.fingerprint.contentModificationTime,
                vector,
                failureReason,
                attemptCount,
                encodingSequence,
                encodingSessionID,
                now,
            ])
    }

    static func embedding(from row: Row) -> SemanticStoredEmbedding {
        SemanticStoredEmbedding(
            assetID: row["asset_id"],
            vectorSpaceID: row["vector_space_id"],
            state: SemanticEmbeddingState(rawValue: row["state"]) ?? .failed,
            libraryId: row["library_id"],
            relativePath: row["rel_path"],
            fingerprint: SemanticSourceFingerprint(
                byteSize: row["byte_size"],
                contentModificationTime: row["content_mtime"]
            ),
            vector: row["vector"],
            failureReason: row["failure_reason"],
            attemptCount: row["attempt_count"],
            encodingSequence: row["encoding_seq"],
            updatedAt: row["updated_at"]
        )
    }

    static func vectorSpaceRow(db: Database, id: String) throws -> SemanticVectorSpace? {
        guard let row = try Row.fetchOne(
            db, sql: "SELECT * FROM ai_vector_space WHERE id = ?", arguments: [id]
        ) else { return nil }
        return vectorSpace(from: row)
    }

    static func vectorSpace(from row: Row) -> SemanticVectorSpace {
        let fingerprint: String = row["model_bundle_fingerprint"]
        return SemanticVectorSpace(
            id: row["id"],
            modelRevision: row["model_revision"],
            preprocessRecipe: row["preprocess_recipe"],
            tokenizerRevision: row["tokenizer_revision"],
            weightPrecision: row["weight_precision"],
            dimension: row["dimension"],
            normalization: row["normalization"],
            schemaVersion: row["schema_version"],
            modelBundleFingerprint: fingerprint,
            isSimulated: fingerprint.hasPrefix("test-mock")
        )
    }

    static func encodingEpoch(db: Database, vectorSpaceID: String) throws -> Int64 {
        try Int64.fetchOne(
            db,
            sql: "SELECT encoding_epoch FROM ai_vector_space WHERE id = ?",
            arguments: [vectorSpaceID]
        ) ?? 0
    }

    static func bumpEncodingEpoch(db: Database, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_vector_space SET encoding_epoch = encoding_epoch + 1 WHERE id = ?
            """,
            arguments: [vectorSpaceID]
        )
    }

    static func setPending(db: Database, assetID: Int64, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                encoding_session_id = NULL, updated_at = ?
            WHERE asset_id = ? AND vector_space_id = ?
            """,
            arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
        )
    }

    static func markStaleInTransaction(db: Database, assetID: Int64, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'stale', updated_at = ?
            WHERE asset_id = ? AND vector_space_id = ? AND state = 'valid'
            """,
            arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
        )
    }

    // MARK: - Instructions tirées des opérations (slice 068)

    static func vectorSpaceRow(db: Database, id: String, insertingIfAbsent vectorSpace: SemanticVectorSpace) throws -> SemanticVectorSpace? {
        if let stored = try vectorSpaceRow(db: db, id: id) { return stored }
        try db.execute(sql: """
            INSERT INTO ai_vector_space (
                id, model_revision, preprocess_recipe, tokenizer_revision,
                weight_precision, dimension, normalization, schema_version, model_bundle_fingerprint
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                vectorSpace.id,
                vectorSpace.modelRevision,
                vectorSpace.preprocessRecipe,
                vectorSpace.tokenizerRevision,
                vectorSpace.weightPrecision,
                vectorSpace.dimension,
                vectorSpace.normalization,
                vectorSpace.schemaVersion,
                vectorSpace.modelBundleFingerprint,
            ])
        return nil
    }

    static func vectorSpaceIDs(db: Database) throws -> [String] {
        try String.fetchAll(db, sql: "SELECT id FROM ai_vector_space")
    }

    /// Toutes les lignes `inProgress`, tous espaces confondus, repassent en `pending`.
    static func resetAllInProgress(db: Database, now: TimeInterval) throws {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                encoding_session_id = NULL, updated_at = ?
            WHERE state = 'inProgress'
            """,
            arguments: [now]
        )
    }

    /// Les lignes `inProgress` de l'espace repassent en `pending`, sauf celles des sessions préservées. Renvoie le nombre
    /// de lignes changées.
    static func resetInProgress(
        db: Database, vectorSpaceID: String, preservingSessionIDs: Set<UUID>, now: TimeInterval
    ) throws -> Int {
        let active = Array(preservingSessionIDs.map(\.uuidString))
        if active.isEmpty {
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                    encoding_session_id = NULL, updated_at = ?
                WHERE vector_space_id = ? AND state = 'inProgress'
                """,
                arguments: [now, vectorSpaceID]
            )
        } else {
            let placeholders = Array(repeating: "?", count: active.count).joined(separator: ", ")
            var arguments: [DatabaseValueConvertible] = [now, vectorSpaceID]
            arguments.append(contentsOf: active)
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                    encoding_session_id = NULL, updated_at = ?
                WHERE vector_space_id = ? AND state = 'inProgress'
                    AND (encoding_session_id IS NULL OR encoding_session_id NOT IN (\(placeholders)))
                """,
                arguments: StatementArguments(arguments)
            )
        }
        return db.changesCount
    }

    static func markInProgress(db: Database, assetID: Int64, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'inProgress', updated_at = ?
            WHERE asset_id = ? AND vector_space_id = ?
            """,
            arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
        )
    }

    /// Toutes les lignes `valid` de l'espace passent en `stale`. Renvoie le nombre de lignes changées.
    static func markAllValidStale(db: Database, vectorSpaceID: String, now: TimeInterval) throws -> Int {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'stale', updated_at = ?
            WHERE vector_space_id = ? AND state = 'valid'
            """,
            arguments: [now, vectorSpaceID]
        )
        return db.changesCount
    }

    static func validCorpusSummary(db: Database, libraryID: Int64, vectorSpaceID: String) throws -> (count: Int, maxUpdatedAt: Double) {
        let row = try Row.fetchOne(
            db,
            sql: """
            SELECT COUNT(*) AS cnt, COALESCE(MAX(updated_at), 0) AS max_u
            FROM ai_embedding
            WHERE vector_space_id = ? AND library_id = ? AND state = 'valid'
            """,
            arguments: [vectorSpaceID, libraryID]
        )
        return ((row?["cnt"] as Int?) ?? 0, (row?["max_u"] as Double?) ?? 0)
    }

    static func validEmbeddingPage(
        db: Database, libraryID: Int64, vectorSpaceID: String, limit: Int, offset: Int
    ) throws -> [SemanticStoredEmbedding] {
        try Row.fetchAll(
            db,
            sql: """
            SELECT * FROM ai_embedding
            WHERE vector_space_id = ? AND library_id = ? AND state = 'valid'
            ORDER BY asset_id
            LIMIT ? OFFSET ?
            """,
            arguments: [vectorSpaceID, libraryID, limit, offset]
        ).map(embedding(from:))
    }

    static func countEmbeddings(db: Database, state: SemanticEmbeddingState, vectorSpaceID: String) throws -> Int {
        try Int.fetchOne(
            db,
            sql: "SELECT COUNT(*) FROM ai_embedding WHERE state = ? AND vector_space_id = ?",
            arguments: [state.rawValue, vectorSpaceID]
        ) ?? 0
    }

    static func embeddingRows(db: Database, vectorSpaceID: String) throws -> [SemanticStoredEmbedding] {
        try Row.fetchAll(
            db,
            sql: "SELECT * FROM ai_embedding WHERE vector_space_id = ? ORDER BY asset_id",
            arguments: [vectorSpaceID]
        ).map(embedding(from:))
    }
}
