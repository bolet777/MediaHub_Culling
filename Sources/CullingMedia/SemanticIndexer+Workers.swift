import CullingCore
import Foundation

enum SemanticIndexingWorkerExit: Sendable {
    case normal
    case indexFailed(String)
}

struct SemanticIndexingWorkerContext: @unchecked Sendable {
    let catalog: Catalog
    let library: Bibliotheque
    let libraryRoot: URL
    let vectorSpace: SemanticVectorSpace
    let catalogInstanceID: UUID
    let sessionID: UUID
    let index: SemanticIndex
    let encoders: [any SemanticImageEncoding]
    let retryPolicy: SemanticIndexingRetryPolicy

    func encoder(forWorker workerIndex: Int) -> any SemanticImageEncoding {
        encoders[workerIndex % encoders.count]
    }
}

actor SemanticIndexingRunState {
    private let total: Int
    private var nextPosition = 0
    private var encoded = 0
    private var skipped = 0
    private var completed = 0
    private var cancelled = false
    private var sawDiskFull = false
    private var failureMessage: String?

    init(total: Int) {
        self.total = total
    }

    func claimNextAsset(from order: [Int64]) -> (position: Int, assetID: Int64)? {
        if cancelled || failureMessage != nil || sawDiskFull { return nil }
        guard nextPosition < order.count else { return nil }
        let position = nextPosition
        let id = order[position]
        nextPosition += 1
        return (position, id)
    }

    func recordSkipped(completedPosition: Int) -> (completed: Int, encoded: Int, skipped: Int) {
        skipped += 1
        completed = max(completed, completedPosition + 1)
        return (completed, encoded, skipped)
    }

    func recordEncoded(completedPosition: Int) -> (completed: Int, encoded: Int, skipped: Int) {
        encoded += 1
        completed = max(completed, completedPosition + 1)
        return (completed, encoded, skipped)
    }

    func recordProcessedWithoutCommit(completedPosition: Int) -> (completed: Int, encoded: Int, skipped: Int) {
        completed = max(completed, completedPosition + 1)
        return (completed, encoded, skipped)
    }

    func signalCancel() {
        cancelled = true
    }

    func signalDiskFull() {
        sawDiskFull = true
    }

    func signalIndexFailure(_ message: String) {
        failureMessage = message
    }

    func wasCancelled() -> Bool { cancelled }
    func diskFull() -> Bool { sawDiskFull }
    func indexFailureMessage() -> String? { failureMessage }
    func encodedCount() -> Int { encoded }
    func skippedCount() -> Int { skipped }
    func completedCount() -> Int { completed }
}

extension SemanticIndexer {
    static func resolveWorkerCount(
        encoder: SemanticImageEncoding,
        testingOverride: Int?,
        makeSupplementalEncoder: (@Sendable () throws -> any SemanticImageEncoding)?
    ) throws -> Int {
        if let testingOverride {
            guard testingOverride >= 1 else {
                throw NSError(domain: "SemanticIndexer", code: 2, userInfo: nil)
            }
            return testingOverride
        }
        if encoder.isSimulated {
            return max(1, SemanticEncodingConcurrency.productionWorkerCount())
        }
        if makeSupplementalEncoder == nil {
            return 1
        }
        return SemanticEncodingConcurrency.productionWorkerCount()
    }

    static func makeEncoderPool(
        primary: any SemanticImageEncoding,
        workerCount: Int,
        makeSupplementalEncoder: (@Sendable () throws -> any SemanticImageEncoding)?
    ) throws -> [any SemanticImageEncoding] {
        guard workerCount >= 1 else { return [primary] }
        var pool: [any SemanticImageEncoding] = [primary]
        if workerCount == 1 { return pool }
        if primary.isSimulated {
            while pool.count < workerCount {
                pool.append(primary)
            }
            return pool
        }
        guard let makeSupplementalEncoder else {
            return [primary]
        }
        while pool.count < workerCount {
            pool.append(try makeSupplementalEncoder())
        }
        return pool
    }

    static func workerLoop(
        workerIndex: Int,
        assetOrder: [Int64],
        context: SemanticIndexingWorkerContext,
        runState: SemanticIndexingRunState,
        publish: @Sendable (SemanticIndexingStatus) -> Void,
        progress: @Sendable (Int, Int) -> Void
    ) async -> SemanticIndexingWorkerExit {
        let encoder = context.encoder(forWorker: workerIndex)
        while let claim = await runState.claimNextAsset(from: assetOrder) {
            if Task.isCancelled {
                await runState.signalCancel()
                return .normal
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
                    guard let live = try context.catalog.photo(id: claim.assetID) else { return .skipAbsent }
                    guard live.state == .present, live.libraryId == context.library.id else { return .skipAbsent }
                    if !SemanticImageEncodingFormats.admits(extension: live.fileExtension) {
                        try context.index.markUnsupported(
                            photo: live,
                            vectorSpaceID: context.vectorSpace.id,
                            reason: SemanticImageEncodingFormats.unsupportedReason(forExtension: live.fileExtension)
                        )
                        return .skipAbsent
                    }
                    try context.index.reconcileStoredBindingForIndexing(
                        assetID: live.id, vectorSpaceID: context.vectorSpace.id, photo: live
                    )
                    if let stored = try context.index.storedEmbedding(assetID: live.id, vectorSpaceID: context.vectorSpace.id) {
                        if stored.state == .unsupported {
                            if stored.sourceBinding.matches(photo: live) {
                                if SemanticImageEncodingFormats.shouldReencodeFormerEncoderRefusal(
                                    failureReason: stored.failureReason,
                                    extension: live.fileExtension
                                ) {
                                    try context.index.recordPending(photo: live, vectorSpaceID: context.vectorSpace.id)
                                } else {
                                    return .skipAbsent
                                }
                            }
                        }
                        if stored.state == .failed, stored.sourceBinding.matches(photo: live) {
                            let policy = context.retryPolicy
                            if stored.attemptCount >= policy.maxAttempts {
                                try context.index.markUnsupported(
                                    photo: live,
                                    vectorSpaceID: context.vectorSpace.id,
                                    reason: "max-attempts-exceeded"
                                )
                                return .skipAbsent
                            }
                            let elapsed = Date().timeIntervalSince1970 - stored.updatedAt
                            if elapsed < policy.minBackoffSeconds { return .skipAbsent }
                        }
                    }
                    _ = try? context.index.markStaleIfBindingDrift(
                        assetID: live.id, vectorSpaceID: context.vectorSpace.id, photo: live
                    )
                    let serveContext = SemanticEmbeddingServeContext(
                        activeVectorSpaceID: context.vectorSpace.id,
                        visibleLibraryIDs: [context.library.id]
                    )
                    if (try? context.index.servedEmbedding(
                        assetID: live.id, context: serveContext, photoInCatalog: live
                    )) != nil {
                        return .skipServed
                    }
                    if !encoder.isSimulated {
                        let sourceURL = sourceFileURL(libraryRoot: context.libraryRoot, photo: live)
                        guard FileManager.default.isReadableFile(atPath: sourceURL.path) else {
                            return .skipAbsent
                        }
                    }
                    let capture = try context.index.beginEncoding(
                        photo: live,
                        vectorSpaceID: context.vectorSpace.id,
                        catalogInstanceID: context.catalogInstanceID,
                        encodingSessionID: context.sessionID
                    )
                    return .encode(capture, live)
                }
            } catch {
                return .indexFailed(String(describing: error))
            }

            switch prepared {
            case .skipAbsent, .skipServed:
                let counts = await runState.recordSkipped(completedPosition: claim.position)
                progress(counts.completed, assetOrder.count)
                publish(.init(phase: .running(completed: counts.completed, total: assetOrder.count)))
                continue
            case .encode(let capture, let photoForEncode):
                publish(.init(phase: .encoding(
                    assetID: photoForEncode.id,
                    completed: claim.position,
                    total: assetOrder.count
                )))
                if Task.isCancelled {
                    _ = try? await FileActivitySerializer.shared.run {
                        _ = try context.index.revertEncodingToPending(capture: capture)
                    }
                    await runState.signalCancel()
                    return .normal
                }

                let vector: Data
                do {
                    let fileURL = try SemanticIndexer.sourceFileURLOrThrow(
                        libraryRoot: context.libraryRoot,
                        photo: photoForEncode,
                        requireReadable: !encoder.isSimulated
                    )
                    let slot = await SemanticHeavyEncodingLimiter.shared.acquire()
                    guard slot == .acquired else {
                        _ = try? await FileActivitySerializer.shared.run {
                            _ = try context.index.revertEncodingToPending(capture: capture)
                        }
                        await runState.signalCancel()
                        return .normal
                    }
                    if Task.isCancelled {
                        await SemanticHeavyEncodingLimiter.shared.release()
                        _ = try? await FileActivitySerializer.shared.run {
                            _ = try context.index.revertEncodingToPending(capture: capture)
                        }
                        await runState.signalCancel()
                        return .normal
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
                        _ = try? await FileActivitySerializer.shared.run {
                            _ = try context.index.revertEncodingToPending(capture: capture)
                        }
                        await runState.signalCancel()
                        return .normal
                    }
                    _ = try? await FileActivitySerializer.shared.run {
                        _ = try context.index.commitFailed(capture: capture, reason: String(describing: error))
                    }
                    let counts = await runState.recordProcessedWithoutCommit(completedPosition: claim.position)
                    progress(counts.completed, assetOrder.count)
                    publish(.init(phase: .running(completed: counts.completed, total: assetOrder.count)))
                    continue
                }

                if Task.isCancelled {
                    _ = try? await FileActivitySerializer.shared.run {
                        _ = try context.index.commitValid(
                            capture: capture,
                            vector: vector,
                            expectedVectorByteCount: context.vectorSpace.vectorByteLength,
                            currentPhoto: try? context.catalog.photo(id: photoForEncode.id),
                            isCancelled: true
                        )
                    }
                    await runState.signalCancel()
                    return .normal
                }

                let outcome: SemanticEncodingCommitOutcome
                do {
                    outcome = try await FileActivitySerializer.shared.run {
                        let currentPhoto = try? context.catalog.photo(id: photoForEncode.id)
                        return try context.index.commitValid(
                            capture: capture,
                            vector: vector,
                            expectedVectorByteCount: context.vectorSpace.vectorByteLength,
                            currentPhoto: currentPhoto,
                            isCancelled: Task.isCancelled
                        )
                    }
                } catch {
                    return .indexFailed(String(describing: error))
                }

                switch outcome {
                case .committed:
                    let counts = await runState.recordEncoded(completedPosition: claim.position)
                    progress(counts.completed, assetOrder.count)
                    publish(.init(phase: .running(completed: counts.completed, total: assetOrder.count)))
                case .diskFull:
                    await runState.signalDiskFull()
                    return .normal
                case .superseded, .cancelled, .sourceChanged, .photoRemoved, .vectorRejected,
                     .spaceInvalidated, .failedRecorded:
                    let dropped = await runState.recordProcessedWithoutCommit(completedPosition: claim.position)
                    progress(dropped.completed, assetOrder.count)
                    publish(.init(phase: .running(completed: dropped.completed, total: assetOrder.count)))
                }
            }
        }
        return .normal
    }
}