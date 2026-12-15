import Foundation
import GRDB

/// Cycle de vie du fichier d'index : ouverture (identité prouvée avant le handle), création initiale, ouverture ou
/// création, effacement, quarantaine, classification des refus. Les méthodes statiques publiques de `SemanticIndex`
/// relaient celles-ci (slice 068).
enum SemanticIndexLifecycle {
    /// Ouvre ou crée l'index pour le catalogue ; refuse si l'identité ne concorde pas.
    static func open(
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
            if let stored = try SemanticIndexSchema.readStoredCatalogInstanceID(at: url) {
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
    static func erase(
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

        guard let stored = try SemanticIndexSchema.readStoredCatalogInstanceID(at: url), stored == instanceID else {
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
    static func create(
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
            if let stored = try SemanticIndexSchema.readStoredCatalogInstanceID(at: url), stored == instanceID {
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

    static func openOrCreate(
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
    static func openOrCreateWhileOpeningAdmissionHeld(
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
    static func quarantineCorruptSemanticFile(catalog: Catalog) throws -> URL {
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

        if let stored = try? SemanticIndexSchema.readStoredCatalogInstanceID(at: url), stored != instanceID {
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
}
