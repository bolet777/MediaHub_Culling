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
    /// Interne au module : les extensions tiennent les transactions, `SemanticIndexStore` exécute le SQL.
    let pool: DatabasePool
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
        let configuration = SemanticIndexSchema.makeDatabaseConfiguration()
        pool = try SemanticIndexSchema.openDatabasePool(path: databaseURL.path, configuration: configuration)
        if initialBootstrap { SemanticIndexPathCoordination.shared.testingAfterInitialDatabasePoolOpen?() }
        try SemanticIndexSchema.migrator.migrate(pool)
        try pool.write { db in try SemanticIndexSchema.assertCatalogInstanceID(catalogInstanceID, in: db) }
        SemanticIndexOpenHandleRegistry.shared.didOpen(databaseURL: databaseURL)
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

    func requireOpen() throws {
        closedLock.lock()
        defer { closedLock.unlock() }
        if closed { throw SemanticIndexError.closed }
    }

    // MARK: - Cycle de vie (façade ; logique dans `SemanticIndexLifecycle`)

    /// Ouvre ou crée l'index pour le catalogue ; refuse si l'identité ne concorde pas.
    public static func open(
        catalog: Catalog, activeVectorSpace: SemanticVectorSpace = .prototypeV1
    ) throws -> SemanticIndexOpenResult {
        try SemanticIndexLifecycle.open(catalog: catalog, activeVectorSpace: activeVectorSpace)
    }

    /// Efface le fichier sémantique dont l'identité `ai_meta` est prouvée pour ce catalogue.
    ///
    /// Refuse si des sessions d'encodage sont actives (`SemanticIndexLiveCoordination`),
    /// si l'identité sur disque ne concorde pas, ou si d'autres handles restent ouverts.
    public static func erase(
        for catalog: Catalog,
        closing indexToClose: SemanticIndex? = nil
    ) throws -> SemanticIndexEraseOutcome {
        try SemanticIndexLifecycle.erase(for: catalog, closing: indexToClose)
    }

    /// Crée le fichier sémantique vide lié au catalogue.
    public static func create(
        catalog: Catalog, activeVectorSpace: SemanticVectorSpace = .prototypeV1
    ) throws -> SemanticIndex {
        try SemanticIndexLifecycle.create(catalog: catalog, activeVectorSpace: activeVectorSpace)
    }

    public static func openOrCreate(
        catalog: Catalog,
        activeVectorSpace: SemanticVectorSpace = .prototypeV1,
        recoverFromCorruption: Bool = true
    ) throws -> SemanticIndex {
        try SemanticIndexLifecycle.openOrCreate(
            catalog: catalog, activeVectorSpace: activeVectorSpace, recoverFromCorruption: recoverFromCorruption
        )
    }

    /// Précondition : `withOpeningAdmission` déjà active sur `url` (run d'indexation).
    public static func openOrCreateWhileOpeningAdmissionHeld(
        catalog: Catalog,
        instanceID: UUID,
        url: URL,
        activeVectorSpace: SemanticVectorSpace
    ) throws -> SemanticIndex {
        try SemanticIndexLifecycle.openOrCreateWhileOpeningAdmissionHeld(
            catalog: catalog, instanceID: instanceID, url: url, activeVectorSpace: activeVectorSpace
        )
    }

    /// Déplace le fichier sémantique illisible (identité prouvée) vers un nom de quarantaine unique.
    @discardableResult
    public static func quarantineCorruptSemanticFile(catalog: Catalog) throws -> URL {
        try SemanticIndexLifecycle.quarantineCorruptSemanticFile(catalog: catalog)
    }
}
