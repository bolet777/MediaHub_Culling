import Foundation
import GRDB

public enum SemanticIndexError: Error, Equatable {
    case missingCatalogInstanceID
    case catalogInstanceMismatch
    case legacyFileWithoutInstanceID
    case unsupportedVectorSpace
    case vectorSpaceMetadataMismatch
    case diskFull
    case closed
    case corruptOrUnreadable
    case eraseRefusedActiveSessions(Set<UUID>)
    case eraseRefusedUnexpectedPath
    case eraseRefusedUnverifiedIdentity
    case eraseRefusedOpenHandles(Int)
    case closeFailed
    case fileMutationInProgress
    case databaseUnavailable
}

public enum SemanticEmbeddingState: String, Sendable, Equatable, Codable {
    case pending
    case inProgress
    case valid
    case stale
    case failed
    case unsupported
}

public struct SemanticSourceFingerprint: Sendable, Equatable, Codable {
    public var byteSize: Int64
    public var contentModificationTime: TimeInterval

    public init(byteSize: Int64, contentModificationTime: TimeInterval) {
        self.byteSize = byteSize
        self.contentModificationTime = contentModificationTime
    }

    public static func from(photo: Photo) -> SemanticSourceFingerprint {
        SemanticSourceFingerprint(
            byteSize: photo.byteSize,
            contentModificationTime: photo.modifiedAt.timeIntervalSince1970
        )
    }

    public func matches(photo: Photo) -> Bool {
        byteSize == photo.byteSize
            && abs(contentModificationTime - photo.modifiedAt.timeIntervalSince1970) < 0.000_001
    }
}

public struct SemanticStoredEmbedding: Sendable, Equatable {
    public var assetID: Int64
    public var vectorSpaceID: String
    public var state: SemanticEmbeddingState
    public var libraryId: Int64
    public var relativePath: String
    public var fingerprint: SemanticSourceFingerprint
    public var vector: Data?
    public var failureReason: String?
    public var attemptCount: Int
    public var encodingSequence: Int64
    public var updatedAt: TimeInterval

    public var sourceBinding: SemanticSourceBinding {
        SemanticSourceBinding(
            libraryId: libraryId, relativePath: relativePath, fingerprint: fingerprint
        )
    }
}

public enum SemanticIndexOpenResult: Sendable {
    case bound(SemanticIndex)
    case refused(SemanticIndexRefusalReason)
    case absent
}

public enum SemanticIndexRefusalReason: Sendable, Equatable {
    case catalogInstanceMismatch(expected: UUID, found: UUID?)
    case legacyFileWithoutCatalogInstanceID
    case vectorSpaceMetadataMismatch
    case fileMutationInProgress
    case databaseUnavailable
    case corruptOrUnreadable
}

public enum SemanticIndexEraseOutcome: Sendable, Equatable {
    case erased
    case absent
}

/// Fichier SQLite `ai_*` séparé du catalogue (slice 041).
public final class SemanticIndex: @unchecked Sendable {
    public let databaseURL: URL
    public let catalogInstanceID: UUID
    private let pool: DatabasePool
    private let closedLock = NSLock()
    private var closed = false

    /// Essai uniquement : simule un disque plein à la prochaine écriture.
    public var simulateDiskFullOnNextWrite = false
    /// Essai uniquement : `shutDown()` échoue avant fermeture GRDB.
    public var testingSimulateCloseFailure = false
    /// Essai uniquement : remplace l'ouverture GRDB du pool principal.
    public static var testingDatabasePoolOpener: ((String, Configuration) throws -> DatabasePool)?

    /// Ouverture handle : l'appelant doit tenir une `withOpeningAdmission` sur `databaseURL`.
    init(databaseURL: URL, catalogInstanceID: UUID, initialBootstrap: Bool = false) throws {
        try SemanticIndexPathCoordination.shared.requireOpeningAdmissionHeld(for: databaseURL)
        self.databaseURL = databaseURL
        self.catalogInstanceID = catalogInstanceID
        let configuration = Self.makeDatabaseConfiguration()
        pool = try Self.openDatabasePool(path: databaseURL.path, configuration: configuration)
        if initialBootstrap { SemanticIndexPathCoordination.shared.testingAfterInitialDatabasePoolOpen?() }
        try Self.migrator.migrate(pool)
        try pool.write { db in try Self.assertCatalogInstanceID(catalogInstanceID, in: db) }
        SemanticIndexOpenHandleRegistry.shared.didOpen(databaseURL: databaseURL)
    }

    /// `busyMode` global aux pools sémantiques : attente GRDB (secondes) sur `SQLITE_BUSY` uniquement
    /// pendant I/O fichier index (pas pendant encodage modèle, pas sur `catalog.sqlite`).
    private static func makeDatabaseConfiguration() -> Configuration {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        configuration.busyMode = .timeout(5)
        return configuration
    }

    private static func openDatabasePool(path: String, configuration: Configuration) throws -> DatabasePool {
        if let hook = testingDatabasePoolOpener {
            return try hook(path, configuration)
        }
        return try DatabasePool(path: path, configuration: configuration)
    }

    deinit {
        try? shutDownClosingOnce(reportingFailures: false)
    }

    /// Ferme le pool GRDB ; les lectures/écritures ultérieures sur cette instance échouent.
    public func shutDown() throws {
        try shutDownClosingOnce(reportingFailures: true)
    }

  /// Une seule fermeture effective et un seul `didClose` par handle, même si `shutDown()` est appelé en parallèle.
    private func shutDownClosingOnce(reportingFailures: Bool) throws {
        closedLock.lock()
        if closed {
            closedLock.unlock()
            return
        }
        closed = true
        closedLock.unlock()

        if reportingFailures, testingSimulateCloseFailure {
            closedLock.lock()
            closed = false
            closedLock.unlock()
            throw SemanticIndexError.closeFailed
        }

        do {
            try pool.close()
        } catch {
            if reportingFailures {
                closedLock.lock()
                closed = false
                closedLock.unlock()
                throw error
            }
            return
        }
        SemanticIndexOpenHandleRegistry.shared.didClose(databaseURL: databaseURL)
    }

    private func requireOpen() throws {
        closedLock.lock()
        defer { closedLock.unlock() }
        if closed { throw SemanticIndexError.closed }
    }

    /// Ouvre ou crée l'index pour le catalogue ; refuse si l'identité ne concorde pas.
    public static func open(
        catalog: Catalog, activeVectorSpace: SemanticVectorSpace = .prototypeV1
    ) throws -> SemanticIndexOpenResult {
        let instanceID = try catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instanceID, in: catalog.catalogDirectory
        )
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try SemanticIndexPathCoordination.shared.awaitInitialFileBootstrap(databaseURL: url)

        if !FileManager.default.fileExists(atPath: url.path) {
            return .absent
        }

        return try SemanticIndexPathCoordination.shared.withOpeningAdmission(databaseURL: url) {
            try openWhileOpeningAdmissionHeld(
                url: url, instanceID: instanceID, activeVectorSpace: activeVectorSpace
            )
        }
    }

    /// Précondition : `withOpeningAdmission` active sur `url`.
    static func openWhileOpeningAdmissionHeld(
        url: URL,
        instanceID: UUID,
        activeVectorSpace: SemanticVectorSpace
    ) throws -> SemanticIndexOpenResult {
        do {
            if let stored = try Self.readStoredCatalogInstanceID(at: url) {
                guard stored == instanceID else {
                    return .refused(.catalogInstanceMismatch(expected: instanceID, found: stored))
                }
            } else {
                return .refused(.legacyFileWithoutCatalogInstanceID)
            }

            let index = try SemanticIndex(databaseURL: url, catalogInstanceID: instanceID)
            do {
                try index.register(vectorSpace: activeVectorSpace)
                return .bound(index)
            } catch SemanticIndexError.vectorSpaceMetadataMismatch {
                try? index.shutDown()
                return .refused(.vectorSpaceMetadataMismatch)
            } catch SemanticIndexError.fileMutationInProgress {
                try? index.shutDown()
                return .refused(.fileMutationInProgress)
            } catch {
                try? index.shutDown()
                return .refused(Self.refusalReason(forOpenError: error))
            }
        } catch SemanticIndexError.fileMutationInProgress {
            return .refused(.fileMutationInProgress)
        } catch {
            return .refused(Self.refusalReason(forOpenError: error))
        }
    }

    static func refusalReason(forOpenError error: Error) -> SemanticIndexRefusalReason {
        if let indexError = error as? SemanticIndexError {
            switch indexError {
            case .fileMutationInProgress:
                return .fileMutationInProgress
            case .vectorSpaceMetadataMismatch:
                return .vectorSpaceMetadataMismatch
            case .databaseUnavailable:
                return .databaseUnavailable
            case .corruptOrUnreadable:
                return .corruptOrUnreadable
            default:
                return .databaseUnavailable
            }
        }
        if let dbError = error as? DatabaseError {
            switch dbError.resultCode {
            case .SQLITE_BUSY, .SQLITE_LOCKED:
                return .databaseUnavailable
            case .SQLITE_READONLY, .SQLITE_PERM, .SQLITE_CANTOPEN, .SQLITE_IOERR, .SQLITE_AUTH:
                return .databaseUnavailable
            case .SQLITE_CORRUPT, .SQLITE_NOTADB:
                return .corruptOrUnreadable
            default:
                return .databaseUnavailable
            }
        }
        return .databaseUnavailable
    }

    /// Efface le fichier sémantique dont l'identité `ai_meta` est prouvée pour ce catalogue.
    ///
    /// Refuse si des sessions d'encodage sont actives (`SemanticIndexLiveCoordination`),
    /// si l'identité sur disque ne concorde pas, ou si d'autres handles restent ouverts.
    public static func erase(
        for catalog: Catalog,
        closing indexToClose: SemanticIndex? = nil
    ) throws -> SemanticIndexEraseOutcome {
        let instanceID = try catalog.catalogInstanceID()
        if let indexToClose, indexToClose.catalogInstanceID != instanceID {
            throw SemanticIndexError.catalogInstanceMismatch
        }
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instanceID, in: catalog.catalogDirectory
        )
        let mutation = try SemanticIndexPathCoordination.shared.beginExclusiveFileMutation(databaseURL: url)
        defer { SemanticIndexPathCoordination.shared.endExclusiveFileMutation(mutation) }

        let path = SemanticIndexPaths.coordinationPathKey(for: url)
        var activeSessions = SemanticIndexLiveCoordination.activeEncodingSessionsForDatabasePath(path)
        if activeSessions.isEmpty {
            activeSessions = SemanticIndexLiveCoordination.activeEncodingSessions()
        }
        if !activeSessions.isEmpty {
            throw SemanticIndexError.eraseRefusedActiveSessions(activeSessions)
        }
        let expectedName = SemanticIndexPaths.filePrefix
            + instanceID.uuidString.lowercased()
            + SemanticIndexPaths.fileSuffix
        guard url.lastPathComponent == expectedName else {
            throw SemanticIndexError.eraseRefusedUnexpectedPath
        }

        guard FileManager.default.fileExists(atPath: url.path) else {
            let stray = SemanticIndexOpenHandleRegistry.shared.openCount(for: url)
            if stray > 0 {
                throw SemanticIndexError.eraseRefusedOpenHandles(stray)
            }
            return .absent
        }

        guard let stored = try readStoredCatalogInstanceID(at: url), stored == instanceID else {
            throw SemanticIndexError.eraseRefusedUnverifiedIdentity
        }

        let openCount = SemanticIndexOpenHandleRegistry.shared.openCount(for: url)
        if openCount > 1 {
            throw SemanticIndexError.eraseRefusedOpenHandles(openCount)
        }
        if openCount == 1 {
            guard let indexToClose else {
                throw SemanticIndexError.eraseRefusedOpenHandles(1)
            }
            guard SemanticIndexPaths.coordinationPathKey(for: indexToClose.databaseURL)
                == SemanticIndexPaths.coordinationPathKey(for: url)
            else {
                throw SemanticIndexError.eraseRefusedOpenHandles(1)
            }
            try indexToClose.invalidateCapturesForErase()
            do {
                try indexToClose.shutDown()
            } catch {
                throw error
            }
        }

        try Self.deleteSemanticSQLiteFiles(at: url)
        return .erased
    }

    private static func deleteSemanticSQLiteFiles(at databaseURL: URL) throws {
        let base = databaseURL.path
        for path in [base, base + "-wal", base + "-shm"] {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            try FileManager.default.removeItem(atPath: path)
        }
    }

    /// Crée le fichier sémantique vide lié au catalogue.
    public static func create(
        catalog: Catalog, activeVectorSpace: SemanticVectorSpace = .prototypeV1
    ) throws -> SemanticIndex {
        let instanceID = try catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instanceID, in: catalog.catalogDirectory
        )
        return try SemanticIndexPathCoordination.shared.withOpeningAdmission(databaseURL: url) {
            try createWhileOpeningAdmissionHeld(
                catalog: catalog,
                instanceID: instanceID,
                url: url,
                activeVectorSpace: activeVectorSpace
            )
        }
    }

    static func createWhileOpeningAdmissionHeld(
        catalog: Catalog,
        instanceID: UUID,
        url: URL,
        activeVectorSpace: SemanticVectorSpace
    ) throws -> SemanticIndex {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            if let stored = try readStoredCatalogInstanceID(at: url), stored == instanceID {
                let index = try SemanticIndex(databaseURL: url, catalogInstanceID: instanceID)
                try index.register(vectorSpace: activeVectorSpace)
                return index
            }
            throw SemanticIndexError.catalogInstanceMismatch
        }
        return try SemanticIndexPathCoordination.shared.withExclusiveInitialFileBootstrap(databaseURL: url) {
            if FileManager.default.fileExists(atPath: url.path) {
                let index = try SemanticIndex(databaseURL: url, catalogInstanceID: instanceID)
                try index.register(vectorSpace: activeVectorSpace)
                return index
            }
            SemanticIndexPathCoordination.shared.testingBeforeInitialDatabasePoolOpen?()
            let index = try SemanticIndex(databaseURL: url, catalogInstanceID: instanceID, initialBootstrap: true)
            try index.register(vectorSpace: activeVectorSpace)
            return index
        }
    }

    public static func openOrCreate(
        catalog: Catalog,
        activeVectorSpace: SemanticVectorSpace = .prototypeV1,
        recoverFromCorruption: Bool = true
    ) throws -> SemanticIndex {
        switch try open(catalog: catalog, activeVectorSpace: activeVectorSpace) {
        case let .bound(index):
            return index
        case .absent:
            return try create(catalog: catalog, activeVectorSpace: activeVectorSpace)
        case let .refused(reason):
            switch reason {
            case .legacyFileWithoutCatalogInstanceID:
                throw SemanticIndexError.legacyFileWithoutInstanceID
            case .catalogInstanceMismatch:
                throw SemanticIndexError.catalogInstanceMismatch
            case .vectorSpaceMetadataMismatch:
                throw SemanticIndexError.vectorSpaceMetadataMismatch
            case .fileMutationInProgress:
                throw SemanticIndexError.fileMutationInProgress
            case .databaseUnavailable:
                throw SemanticIndexError.databaseUnavailable
            case .corruptOrUnreadable:
                if recoverFromCorruption {
                    _ = try quarantineCorruptSemanticFile(catalog: catalog)
                    return try create(catalog: catalog, activeVectorSpace: activeVectorSpace)
                }
                throw SemanticIndexError.corruptOrUnreadable
            }
        }
    }

    /// Précondition : `withOpeningAdmission` déjà active sur `url` (run d'indexation).
    public static func openOrCreateWhileOpeningAdmissionHeld(
        catalog: Catalog,
        instanceID: UUID,
        url: URL,
        activeVectorSpace: SemanticVectorSpace
    ) throws -> SemanticIndex {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try SemanticIndexPathCoordination.shared.awaitInitialFileBootstrap(databaseURL: url)
        if !FileManager.default.fileExists(atPath: url.path) {
            return try createWhileOpeningAdmissionHeld(
                catalog: catalog,
                instanceID: instanceID,
                url: url,
                activeVectorSpace: activeVectorSpace
            )
        }
        switch try openWhileOpeningAdmissionHeld(
            url: url, instanceID: instanceID, activeVectorSpace: activeVectorSpace
        ) {
        case let .bound(index):
            return index
        case .absent:
            return try createWhileOpeningAdmissionHeld(
                catalog: catalog,
                instanceID: instanceID,
                url: url,
                activeVectorSpace: activeVectorSpace
            )
        case let .refused(reason):
            switch reason {
            case .legacyFileWithoutCatalogInstanceID:
                throw SemanticIndexError.legacyFileWithoutInstanceID
            case .catalogInstanceMismatch:
                throw SemanticIndexError.catalogInstanceMismatch
            case .vectorSpaceMetadataMismatch:
                throw SemanticIndexError.vectorSpaceMetadataMismatch
            case .fileMutationInProgress:
                throw SemanticIndexError.fileMutationInProgress
            case .databaseUnavailable:
                throw SemanticIndexError.databaseUnavailable
            case .corruptOrUnreadable:
                throw SemanticIndexError.corruptOrUnreadable
            }
        }
    }

    /// Déplace le fichier sémantique illisible (identité prouvée) vers un nom de quarantaine unique.
    @discardableResult
    public static func quarantineCorruptSemanticFile(catalog: Catalog) throws -> URL {
        let instanceID = try catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instanceID, in: catalog.catalogDirectory
        )
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SemanticIndexError.corruptOrUnreadable
        }
        let expectedURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instanceID, in: catalog.catalogDirectory
        )
        guard SemanticIndexPaths.coordinationPathKey(for: url)
            == SemanticIndexPaths.coordinationPathKey(for: expectedURL)
        else {
            throw SemanticIndexError.catalogInstanceMismatch
        }
        let mutation = try SemanticIndexPathCoordination.shared.beginExclusiveFileMutation(databaseURL: url)
        defer { SemanticIndexPathCoordination.shared.endExclusiveFileMutation(mutation) }

        if let stored = try? readStoredCatalogInstanceID(at: url), stored != instanceID {
            throw SemanticIndexError.catalogInstanceMismatch
        }

        let path = SemanticIndexPaths.coordinationPathKey(for: url)
        var activeSessions = SemanticIndexLiveCoordination.activeEncodingSessionsForDatabasePath(path)
        if activeSessions.isEmpty {
            activeSessions = SemanticIndexLiveCoordination.activeEncodingSessions()
        }
        if !activeSessions.isEmpty {
            throw SemanticIndexError.eraseRefusedActiveSessions(activeSessions)
        }
        let openCount = SemanticIndexOpenHandleRegistry.shared.openCount(for: url)
        if openCount > 0 {
            throw SemanticIndexError.eraseRefusedOpenHandles(openCount)
        }
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let quarantineURL = url.deletingLastPathComponent().appendingPathComponent(
            SemanticIndexPaths.filePrefix
                + instanceID.uuidString.lowercased()
                + "-quarantine-"
                + stamp
                + SemanticIndexPaths.fileSuffix
        )
        try moveSemanticSQLiteFiles(from: url, to: quarantineURL)
        return quarantineURL
    }

    private static func moveSemanticSQLiteFiles(from databaseURL: URL, to quarantineURL: URL) throws {
        let fromPaths = [
            databaseURL.path,
            databaseURL.path + "-wal",
            databaseURL.path + "-shm",
        ]
        let toPaths = [
            quarantineURL.path,
            quarantineURL.path + "-wal",
            quarantineURL.path + "-shm",
        ]
        for (from, to) in zip(fromPaths, toPaths) {
            guard FileManager.default.fileExists(atPath: from) else { continue }
            try FileManager.default.moveItem(atPath: from, toPath: to)
        }
    }

    /// Invalide jetons d'encodage et lignes `inProgress` avant effacement (instance ouverte).
    public func invalidateCapturesForErase() throws {
        try requireOpen()
        let now = Date().timeIntervalSince1970
        try pool.write { db in
            let spaceIDs = try String.fetchAll(db, sql: "SELECT id FROM ai_vector_space")
            for spaceID in spaceIDs {
                try Self.bumpEncodingEpoch(db: db, vectorSpaceID: spaceID)
            }
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                    encoding_session_id = NULL, updated_at = ?
                WHERE state = 'inProgress'
                """,
                arguments: [now]
            )
        }
    }

    public func register(vectorSpace: SemanticVectorSpace) throws {
        try pool.write { db in
            if let row = try Row.fetchOne(
                db, sql: "SELECT * FROM ai_vector_space WHERE id = ?", arguments: [vectorSpace.id]
            ) {
                let stored = Self.vectorSpace(from: row)
                guard stored == vectorSpace else { throw SemanticIndexError.vectorSpaceMetadataMismatch }
                return
            }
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
    }

    public func recordPending(photo: Photo, vectorSpaceID: String) throws {
        try pool.write { db in
            let seq = try Self.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try Self.upsertEmbedding(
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
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'inProgress', updated_at = ?
                WHERE asset_id = ? AND vector_space_id = ?
                """,
                arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
            )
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
            let seq = try Self.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try Self.upsertEmbedding(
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
            if let previous = try Self.fetchRow(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID),
               SemanticEmbeddingState(rawValue: previous["state"]) == .valid {
                return false
            }
            let previous = try Self.fetchRow(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            let attempts: Int = previous.map { row in row["attempt_count"] as Int } ?? 0
            let nextAttempts = attempts + 1
            let seq = try Self.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try Self.upsertEmbedding(
                db: db,
                assetID: photo.id,
                vectorSpaceID: vectorSpaceID,
                state: .failed,
                source: .from(photo: photo),
                vector: nil,
                failureReason: reason,
                attemptCount: nextAttempts,
                encodingSequence: seq
            )
            return true
        }
    }

    public func markStale(assetID: Int64, vectorSpaceID: String) throws {
        try pool.write { db in
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'stale', updated_at = ?
                WHERE asset_id = ? AND vector_space_id = ? AND state = 'valid'
                """,
                arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
            )
        }
    }

    public func storedEmbedding(assetID: Int64, vectorSpaceID: String) throws -> SemanticStoredEmbedding? {
        try pool.read { db in
            guard let row = try Self.fetchRow(db: db, assetID: assetID, vectorSpaceID: vectorSpaceID) else { return nil }
            return Self.embedding(from: row)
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
            let epoch = try Self.encodingEpoch(db: db, vectorSpaceID: vectorSpaceID)
            let row = try Row.fetchOne(
                db,
                sql: """
                SELECT COUNT(*) AS cnt, COALESCE(MAX(updated_at), 0) AS max_u
                FROM ai_embedding
                WHERE vector_space_id = ? AND library_id = ? AND state = 'valid'
                """,
                arguments: [vectorSpaceID, libraryID]
            )
            let count = (row?["cnt"] as Int?) ?? 0
            let maxUpdated = (row?["max_u"] as Double?) ?? 0
            return CorpusInvalidationToken(
                vectorSpaceID: vectorSpaceID,
                encodingEpoch: epoch,
                validCount: count,
                maxUpdatedAt: maxUpdated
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
            let page = try pool.read { db -> [SemanticStoredEmbedding] in
                let rows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT * FROM ai_embedding
                    WHERE vector_space_id = ? AND library_id = ? AND state = 'valid'
                    ORDER BY asset_id
                    LIMIT ? OFFSET ?
                    """,
                    arguments: [vectorSpace.id, libraryID, pageSize, offset]
                )
                return rows.map(Self.embedding(from:))
            }
            if page.isEmpty { break }
            try body(page)
            if page.count < pageSize { break }
            offset += page.count
        }
    }

    public func vectorSpaceDefinition(id: String) throws -> SemanticVectorSpace? {
        try pool.read { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT * FROM ai_vector_space WHERE id = ?", arguments: [id]
            ) else { return nil }
            return Self.vectorSpace(from: row)
        }
    }

    public func countEmbeddings(inState state: SemanticEmbeddingState, vectorSpaceID: String) throws -> Int {
        try pool.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM ai_embedding WHERE state = ? AND vector_space_id = ?",
                arguments: [state.rawValue, vectorSpaceID]
            ) ?? 0
        }
    }

    public func embeddingRows(vectorSpaceID: String) throws -> [SemanticStoredEmbedding] {
        try pool.read { db in
            try Row.fetchAll(
                db,
                sql: "SELECT * FROM ai_embedding WHERE vector_space_id = ? ORDER BY asset_id",
                arguments: [vectorSpaceID]
            ).map(Self.embedding(from:))
        }
    }

    // MARK: - Migrations

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("ai-v1-embedding") { db in
            try db.execute(sql: """
                CREATE TABLE ai_meta (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                );
                INSERT INTO ai_meta (key, value) VALUES ('schema_version', '1');

                CREATE TABLE ai_vector_space (
                    id TEXT PRIMARY KEY,
                    model_revision TEXT NOT NULL,
                    preprocess_recipe TEXT NOT NULL,
                    tokenizer_revision TEXT NOT NULL,
                    weight_precision TEXT NOT NULL,
                    dimension INTEGER NOT NULL,
                    normalization TEXT NOT NULL,
                    schema_version INTEGER NOT NULL,
                    model_bundle_fingerprint TEXT NOT NULL
                );

                CREATE TABLE ai_embedding (
                    asset_id INTEGER NOT NULL,
                    vector_space_id TEXT NOT NULL REFERENCES ai_vector_space(id),
                    state TEXT NOT NULL CHECK (state IN (
                        'pending', 'inProgress', 'valid', 'stale', 'failed', 'unsupported'
                    )),
                    byte_size INTEGER NOT NULL,
                    content_mtime REAL NOT NULL,
                    vector BLOB CHECK (
                        (state = 'valid' AND vector IS NOT NULL AND length(vector) > 0)
                        OR (state != 'valid')
                    ),
                    failure_reason TEXT,
                    attempt_count INTEGER NOT NULL DEFAULT 0,
                    updated_at REAL NOT NULL,
                    PRIMARY KEY (asset_id, vector_space_id)
                );
                CREATE INDEX ai_embedding_state ON ai_embedding(vector_space_id, state);
                """)
        }
        migrator.registerMigration("ai-v2-source-binding") { db in
            try db.execute(sql: """
                ALTER TABLE ai_embedding ADD COLUMN library_id INTEGER NOT NULL DEFAULT 0;
                ALTER TABLE ai_embedding ADD COLUMN rel_path TEXT NOT NULL DEFAULT '';
                """)
        }
        migrator.registerMigration("ai-v3-encoding-seq") { db in
            try db.execute(sql: """
                ALTER TABLE ai_embedding ADD COLUMN encoding_seq INTEGER NOT NULL DEFAULT 0;
                """)
        }
        migrator.registerMigration("ai-v4-space-encoding-epoch") { db in
            try db.execute(sql: """
                ALTER TABLE ai_vector_space ADD COLUMN encoding_epoch INTEGER NOT NULL DEFAULT 0;
                """)
        }
        migrator.registerMigration("ai-v5-encoding-session") { db in
            try db.execute(sql: """
                ALTER TABLE ai_embedding ADD COLUMN encoding_session_id TEXT;
                """)
        }
        return migrator
    }

    private static func assertCatalogInstanceID(_ expected: UUID, in db: Database) throws {
        let key = "catalog_instance_id"
        if let raw = try String.fetchOne(db, sql: "SELECT value FROM ai_meta WHERE key = ?", arguments: [key]),
           let found = UUID(uuidString: raw) {
            guard found == expected else { throw SemanticIndexError.catalogInstanceMismatch }
            return
        }
        try db.execute(
            sql: "INSERT INTO ai_meta (key, value) VALUES (?, ?)",
            arguments: [key, expected.uuidString]
        )
    }

    private static func readStoredCatalogInstanceID(at url: URL) throws -> UUID? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let configuration = makeDatabaseConfiguration()
        let pool = try openDatabasePool(path: url.path, configuration: configuration)
        defer { try? pool.close() }
        return try pool.read { db in
            guard try db.tableExists("ai_meta") else { return nil }
            guard let raw = try String.fetchOne(
                db, sql: "SELECT value FROM ai_meta WHERE key = ?", arguments: ["catalog_instance_id"]
            ) else { return nil }
            return UUID(uuidString: raw)
        }
    }

    private static func encodingSeq(db: Database, assetID: Int64, vectorSpaceID: String) throws -> Int64 {
        try Int64.fetchOne(
            db,
            sql: "SELECT encoding_seq FROM ai_embedding WHERE asset_id = ? AND vector_space_id = ?",
            arguments: [assetID, vectorSpaceID]
        ) ?? 0
    }

    private static func fetchRow(db: Database, assetID: Int64, vectorSpaceID: String) throws -> Row? {
        try Row.fetchOne(
            db,
            sql: "SELECT * FROM ai_embedding WHERE asset_id = ? AND vector_space_id = ?",
            arguments: [assetID, vectorSpaceID]
        )
    }

    private static func upsertEmbedding(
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

    private static func embedding(from row: Row) -> SemanticStoredEmbedding {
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

    private static func vectorSpaceRow(db: Database, id: String) throws -> SemanticVectorSpace? {
        guard let row = try Row.fetchOne(
            db, sql: "SELECT * FROM ai_vector_space WHERE id = ?", arguments: [id]
        ) else { return nil }
        return vectorSpace(from: row)
    }

    private static func vectorSpace(from row: Row) -> SemanticVectorSpace {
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
}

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
            try Self.bumpEncodingEpoch(db: db, vectorSpaceID: vectorSpaceID)
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'stale', updated_at = ?
                WHERE vector_space_id = ? AND state = 'valid'
                """,
                arguments: [now, vectorSpaceID]
            )
            let staleCount = db.changesCount
            try db.execute(
                sql: """
                UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                    encoding_session_id = NULL, updated_at = ?
                WHERE vector_space_id = ? AND state = 'inProgress'
                """,
                arguments: [now, vectorSpaceID]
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
            let epoch = try Self.encodingEpoch(db: db, vectorSpaceID: vectorSpaceID)
            let previous: Int64 = try Int64.fetchOne(
                db,
                sql: "SELECT encoding_seq FROM ai_embedding WHERE asset_id = ? AND vector_space_id = ?",
                arguments: [photo.id, vectorSpaceID]
            ) ?? 0
            let next = previous + 1
            var preservedAttempts = 0
            if let row = try Self.fetchRow(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID) {
                let stored = Self.embedding(from: row)
                if stored.sourceBinding.matches(photo: photo) {
                    preservedAttempts = stored.attemptCount
                }
            }
            try Self.upsertEmbedding(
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
            guard let row = try Self.fetchRow(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            else { return .superseded }
            let rowSeq: Int64 = row["encoding_seq"]
            guard rowSeq == capture.encodingSequence else { return .superseded }
            guard let space = try Self.vectorSpaceRow(db: db, id: capture.vectorSpaceID),
                  (try? SemanticVectorFP16.validate(vector, space: space)) != nil
            else { return .vectorRejected }
            guard (row["vector_space_id"] as String) == capture.vectorSpaceID else { return .superseded }

            let epoch = try Self.encodingEpoch(db: db, vectorSpaceID: capture.vectorSpaceID)
            guard epoch == capture.encodingEpoch else {
                try Self.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .spaceInvalidated
            }

            if isCancelled {
                try Self.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .cancelled
            }

            guard let currentPhoto else {
                if (row["state"] as String) == SemanticEmbeddingState.valid.rawValue {
                    try Self.markStaleInTransaction(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                }
                try Self.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .photoRemoved
            }

            guard capture.binding.matches(photo: currentPhoto) else {
                let stored = Self.embedding(from: row)
                if stored.state == .valid, !stored.sourceBinding.matches(photo: currentPhoto) {
                    try Self.markStaleInTransaction(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                }
                try Self.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .sourceChanged
            }

            try Self.upsertEmbedding(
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
            let seq = try Self.encodingSeq(db: db, assetID: photo.id, vectorSpaceID: vectorSpaceID)
            try Self.upsertEmbedding(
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
            guard let row = try Self.fetchRow(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            else { return .superseded }
            let rowSeq: Int64 = row["encoding_seq"]
            guard rowSeq == capture.encodingSequence else { return .superseded }
            if (row["state"] as String) == SemanticEmbeddingState.valid.rawValue {
                return .superseded
            }
            try Self.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            return .cancelled
        }
    }

    public func commitFailed(capture: SemanticEncodingCapture, reason: String) throws -> SemanticEncodingCommitOutcome {
        guard capture.catalogInstanceID == catalogInstanceID else { return .superseded }
        return try pool.write { db in
            guard let row = try Self.fetchRow(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
            else { return .superseded }
            let rowSeq: Int64 = row["encoding_seq"]
            guard rowSeq == capture.encodingSequence else { return .superseded }

            let epoch = try Self.encodingEpoch(db: db, vectorSpaceID: capture.vectorSpaceID)
            guard epoch == capture.encodingEpoch else {
                try Self.setPending(db: db, assetID: capture.assetID, vectorSpaceID: capture.vectorSpaceID)
                return .spaceInvalidated
            }

            if (row["state"] as String) == SemanticEmbeddingState.valid.rawValue {
                return .superseded
            }

            let attempts: Int = row["attempt_count"] as Int
            try Self.upsertEmbedding(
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

    private static func encodingEpoch(db: Database, vectorSpaceID: String) throws -> Int64 {
        try Int64.fetchOne(
            db,
            sql: "SELECT encoding_epoch FROM ai_vector_space WHERE id = ?",
            arguments: [vectorSpaceID]
        ) ?? 0
    }

    private static func bumpEncodingEpoch(db: Database, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_vector_space SET encoding_epoch = encoding_epoch + 1 WHERE id = ?
            """,
            arguments: [vectorSpaceID]
        )
    }

    private static func setPending(db: Database, assetID: Int64, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'pending', vector = NULL, failure_reason = NULL,
                encoding_session_id = NULL, updated_at = ?
            WHERE asset_id = ? AND vector_space_id = ?
            """,
            arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
        )
    }

    private static func markStaleInTransaction(db: Database, assetID: Int64, vectorSpaceID: String) throws {
        try db.execute(
            sql: """
            UPDATE ai_embedding SET state = 'stale', updated_at = ?
            WHERE asset_id = ? AND vector_space_id = ? AND state = 'valid'
            """,
            arguments: [Date().timeIntervalSince1970, assetID, vectorSpaceID]
        )
    }
}