import CullingCore
import Foundation

public enum SemanticIndexOutcome: Sendable, Equatable {
    case completed(encoded: Int, skipped: Int)
    case cancelled(encoded: Int, skipped: Int)
    case indexFailed(encoded: Int, message: String)
}

/// Indexation sémantique hors fil principal, sur le même verrou que découverte / mots-clés.
public protocol SemanticIndexing: Sendable {
    func run(
        catalog: Catalog,
        library: Bibliotheque,
        libraryRoot: URL,
        vectorSpace: SemanticVectorSpace,
        encoder: SemanticImageEncoding,
        assetIDs: [Int64],
        publish: @Sendable (SemanticIndexingStatus) -> Void,
        progress: @Sendable (Int, Int) -> Void
    ) async -> SemanticIndexOutcome
}

public struct SemanticIndexer: SemanticIndexing {
    /// Essai uniquement : propage `simulateDiskFullOnNextWrite` sur l'index ouvert.
    public var testingSimulateDiskFull = false
    /// Essai uniquement : backoff raccourci pour les tests de retry.
    public var testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 3, minBackoffSeconds: 60)

    public init() {
        Self.wireSemanticIndexCoordinationIfNeeded()
    }

    public func run(
        catalog: Catalog,
        library: Bibliotheque,
        libraryRoot: URL,
        vectorSpace: SemanticVectorSpace,
        encoder: SemanticImageEncoding,
        assetIDs: [Int64],
        publish: @Sendable (SemanticIndexingStatus) -> Void = { _ in },
        progress: @Sendable (Int, Int) -> Void
    ) async -> SemanticIndexOutcome {
        guard encoder.space.id == vectorSpace.id else {
            return .indexFailed(encoded: 0, message: "encoder space mismatch")
        }
        guard encoder.isSimulated == vectorSpace.isSimulated else {
            return .indexFailed(encoded: 0, message: "encoder simulation mismatch")
        }

        let sessionID = UUID()
        defer { SemanticEncodingSessionRegistry.shared.unregister(sessionID) }

        let catalogInstanceID: UUID
        let index: SemanticIndex
        let assetOrder: [Int64]
        do {
            (catalogInstanceID, index, assetOrder) = try await FileActivitySerializer.shared.run {
                let instance = try catalog.catalogInstanceID()
                let databaseURL = SemanticIndexPaths.databaseURL(
                    catalogInstanceID: instance, in: catalog.catalogDirectory
                )
                let opened = try SemanticIndexPathCoordination.shared.withOpeningAdmission(
                    databaseURL: databaseURL
                ) {
                    let index = try SemanticIndex.openOrCreateWhileOpeningAdmissionHeld(
                        catalog: catalog,
                        instanceID: instance,
                        url: databaseURL,
                        activeVectorSpace: vectorSpace
                    )
                    try SemanticIndexPathCoordination.shared.withSessionAdmission(
                        databaseURL: databaseURL
                    ) {
                        SemanticEncodingSessionRegistry.shared.register(
                            sessionID,
                            semanticDatabasePath: SemanticIndexPaths.coordinationPathKey(for: databaseURL)
                        )
                    }
                    return index
                }
                opened.simulateDiskFullOnNextWrite = testingSimulateDiskFull
                let wanted = Set(assetIDs)
                let ordered = assetIDs.filter { wanted.contains($0) }
                return (instance, opened, ordered)
            }
        } catch {
            return .indexFailed(encoded: 0, message: String(describing: error))
        }
        defer { try? index.shutDown() }

        var encoded = 0
        var skipped = 0
        publish(.init(phase: .running(completed: 0, total: assetOrder.count)))
        progress(0, assetOrder.count)

        for (position, assetID) in assetOrder.enumerated() {
            if Task.isCancelled {
                publish(.init(phase: .idle))
                return .cancelled(encoded: encoded, skipped: skipped)
            }
            await BackgroundWorkAdmission.shared.waitForHigherPriorityWork { Task.isCancelled }

            enum Prepared: Sendable {
                case skipAbsent
                case skipServed
                case encode(SemanticEncodingCapture, Photo)
            }

            let prepared: Prepared
            do {
                prepared = try await FileActivitySerializer.shared.run {
                    guard let live = try catalog.photo(id: assetID) else { return .skipAbsent }
                    guard live.state == .present, live.libraryId == library.id else { return .skipAbsent }
                    if !SemanticImageEncodingFormats.admits(extension: live.fileExtension) {
                        try index.markUnsupported(
                            photo: live,
                            vectorSpaceID: vectorSpace.id,
                            reason: SemanticImageEncodingFormats.unsupportedReason(forExtension: live.fileExtension)
                        )
                        return .skipAbsent
                    }
                    try index.reconcileStoredBindingForIndexing(
                        assetID: live.id, vectorSpaceID: vectorSpace.id, photo: live
                    )
                    if let stored = try index.storedEmbedding(assetID: live.id, vectorSpaceID: vectorSpace.id) {
                        if stored.state == .unsupported {
                            if stored.sourceBinding.matches(photo: live) {
                                if SemanticImageEncodingFormats.shouldReencodeFormerEncoderRefusal(
                                    failureReason: stored.failureReason,
                                    extension: live.fileExtension
                                ) {
                                    try index.recordPending(photo: live, vectorSpaceID: vectorSpace.id)
                                } else {
                                    return .skipAbsent
                                }
                            }
                        }
                        if stored.state == .failed, stored.sourceBinding.matches(photo: live) {
                            let policy = testingRetryPolicy
                            if stored.attemptCount >= policy.maxAttempts {
                                try index.markUnsupported(
                                    photo: live,
                                    vectorSpaceID: vectorSpace.id,
                                    reason: "max-attempts-exceeded"
                                )
                                return .skipAbsent
                            }
                            let elapsed = Date().timeIntervalSince1970 - stored.updatedAt
                            if elapsed < policy.minBackoffSeconds { return .skipAbsent }
                        }
                    }
                    _ = try? index.markStaleIfBindingDrift(
                        assetID: live.id, vectorSpaceID: vectorSpace.id, photo: live
                    )
                    let serveContext = SemanticEmbeddingServeContext(
                        activeVectorSpaceID: vectorSpace.id,
                        visibleLibraryIDs: [library.id]
                    )
                    if (try? index.servedEmbedding(
                        assetID: live.id, context: serveContext, photoInCatalog: live
                    )) != nil {
                        return .skipServed
                    }
                    if !encoder.isSimulated {
                        let sourceURL = Self.sourceFileURL(libraryRoot: libraryRoot, photo: live)
                        guard FileManager.default.isReadableFile(atPath: sourceURL.path) else {
                            return .skipAbsent
                        }
                    }
                    let capture = try index.beginEncoding(
                        photo: live,
                        vectorSpaceID: vectorSpace.id,
                        catalogInstanceID: catalogInstanceID,
                        encodingSessionID: sessionID
                    )
                    return .encode(capture, live)
                }
            } catch {
                return .indexFailed(encoded: encoded, message: String(describing: error))
            }

            switch prepared {
            case .skipAbsent, .skipServed:
                skipped += 1
                progress(position + 1, assetOrder.count)
                publish(.init(phase: .running(completed: position + 1, total: assetOrder.count)))
                continue
            case .encode(let capture, let photoForEncode):
                publish(.init(phase: .encoding(
                    assetID: photoForEncode.id, completed: position, total: assetOrder.count
                )))
                if Task.isCancelled {
                    return await Self.cancelRunAfterCapture(
                        index: index, capture: capture, encoded: encoded, skipped: skipped, publish: publish
                    )
                }

                let vector: Data
                do {
                    let fileURL = try Self.sourceFileURLOrThrow(
                        libraryRoot: libraryRoot,
                        photo: photoForEncode,
                        requireReadable: !encoder.isSimulated
                    )
                    let slot = await SemanticHeavyEncodingLimiter.shared.acquire()
                    guard slot == .acquired else {
                        return await Self.cancelRunAfterCapture(
                            index: index, capture: capture, encoded: encoded, skipped: skipped, publish: publish
                        )
                    }
                    if Task.isCancelled {
                        await SemanticHeavyEncodingLimiter.shared.release()
                        return await Self.cancelRunAfterCapture(
                            index: index, capture: capture, encoded: encoded, skipped: skipped, publish: publish
                        )
                    }
                    do {
                        vector = try await Task.detached(priority: .utility) {
                            try encoder.encode(
                                photo: photoForEncode,
                                sourceFileURL: fileURL,
                                fingerprint: capture.binding.fingerprint
                            )
                        }.value
                    } catch {
                        await SemanticHeavyEncodingLimiter.shared.release()
                        throw error
                    }
                    await SemanticHeavyEncodingLimiter.shared.release()
                } catch {
                    if error is CancellationError {
                        return await Self.cancelRunAfterCapture(
                            index: index, capture: capture, encoded: encoded, skipped: skipped, publish: publish
                        )
                    }
                    _ = try? await FileActivitySerializer.shared.run {
                        _ = try index.commitFailed(capture: capture, reason: String(describing: error))
                    }
                    progress(position + 1, assetOrder.count)
                    publish(.init(phase: .running(completed: position + 1, total: assetOrder.count)))
                    continue
                }

                if Task.isCancelled {
                    _ = try? await FileActivitySerializer.shared.run {
                        _ = try index.commitValid(
                            capture: capture,
                            vector: vector,
                            expectedVectorByteCount: vectorSpace.vectorByteLength,
                            currentPhoto: try? catalog.photo(id: photoForEncode.id),
                            isCancelled: true
                        )
                    }
                    publish(.init(phase: .idle))
                    return .cancelled(encoded: encoded, skipped: skipped)
                }

                let outcome: SemanticEncodingCommitOutcome
                do {
                    outcome = try await FileActivitySerializer.shared.run {
                        let currentPhoto = try? catalog.photo(id: photoForEncode.id)
                        return try index.commitValid(
                            capture: capture,
                            vector: vector,
                            expectedVectorByteCount: vectorSpace.vectorByteLength,
                            currentPhoto: currentPhoto,
                            isCancelled: Task.isCancelled
                        )
                    }
                } catch {
                    return .indexFailed(encoded: encoded, message: String(describing: error))
                }

                switch outcome {
                case .committed:
                    encoded += 1
                case .diskFull:
                    return .indexFailed(encoded: encoded, message: "disk full")
                case .superseded, .cancelled, .sourceChanged, .photoRemoved, .vectorRejected,
                     .spaceInvalidated, .failedRecorded:
                    break
                }
                progress(position + 1, assetOrder.count)
                publish(.init(phase: .running(completed: position + 1, total: assetOrder.count)))
            }
        }
        publish(.init(phase: .idle))
        return .completed(encoded: encoded, skipped: skipped)
    }

    public static func sourceFileURL(libraryRoot: URL, photo: Photo) -> URL {
        libraryRoot.appendingPathComponent(photo.relativePath)
    }

    private static func sourceFileURLOrThrow(
        libraryRoot: URL,
        photo: Photo,
        requireReadable: Bool
    ) throws -> URL {
        let url = sourceFileURL(libraryRoot: libraryRoot, photo: photo)
        if requireReadable, !FileManager.default.isReadableFile(atPath: url.path) {
            throw NSError(domain: "SemanticIndexer", code: 1, userInfo: [NSLocalizedDescriptionKey: "unreadable source file"])
        }
        return url
    }

    private static func cancelRunAfterCapture(
        index: SemanticIndex,
        capture: SemanticEncodingCapture,
        encoded: Int,
        skipped: Int,
        publish: @Sendable (SemanticIndexingStatus) -> Void
    ) async -> SemanticIndexOutcome {
        _ = try? await FileActivitySerializer.shared.run {
            _ = try index.revertEncodingToPending(capture: capture)
        }
        publish(.init(phase: .idle))
        return .cancelled(encoded: encoded, skipped: skipped)
    }
}