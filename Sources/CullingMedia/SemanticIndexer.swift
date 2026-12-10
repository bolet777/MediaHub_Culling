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
        publish: @escaping @Sendable (SemanticIndexingStatus) -> Void,
        progress: @escaping @Sendable (Int, Int) -> Void
    ) async -> SemanticIndexOutcome
}

public struct SemanticIndexer: SemanticIndexing {
    /// Essai uniquement : propage `simulateDiskFullOnNextWrite` sur l'index ouvert.
    public var testingSimulateDiskFull = false
    /// Essai uniquement : backoff raccourci pour les tests de retry.
    public var testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 3, minBackoffSeconds: 60)
    /// Essai uniquement : force le nombre de workers (sinon politique production ou 1 si simulateur sans fabrique).
    public var testingWorkerCount: Int?
    /// Essai opt-in : décomposition des phases pipeline (slice 044 M7).
    public var pipelineMeasureCollector: SemanticIndexerPipelineMeasureCollector?
    /// Plafond workers dynamique (slice 044). Nil : pas de surveillance (tests déterministes).
    public var workerCapMonitoring: SystemConditionMonitoring?
    public var workerCapSkipAnalysisOnBattery = false
    /// Notification des décisions thermique / batterie (UI, pause coopérative).
    public var onWorkerCapDecision: (@Sendable (SemanticWorkerCapDecision) -> Void)?
    public var workerCapIgnoresSystemPause = false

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
        publish: @escaping @Sendable (SemanticIndexingStatus) -> Void,
        progress: @escaping @Sendable (Int, Int) -> Void
    ) async -> SemanticIndexOutcome {
        await run(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: vectorSpace,
            encoder: encoder,
            assetIDs: assetIDs,
            publish: publish,
            progress: progress,
            makeSupplementalEncoder: nil
        )
    }

    public func run(
        catalog: Catalog,
        library: Bibliotheque,
        libraryRoot: URL,
        vectorSpace: SemanticVectorSpace,
        encoder: SemanticImageEncoding,
        assetIDs: [Int64],
        publish: @escaping @Sendable (SemanticIndexingStatus) -> Void = { _ in },
        progress: @escaping @Sendable (Int, Int) -> Void,
        makeSupplementalEncoder: (@Sendable () throws -> any SemanticImageEncoding)? = nil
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

        let workerCount: Int
        do {
            workerCount = try Self.resolveWorkerCount(
                encoder: encoder,
                testingOverride: testingWorkerCount,
                makeSupplementalEncoder: makeSupplementalEncoder
            )
        } catch {
            return .indexFailed(encoded: 0, message: String(describing: error))
        }

        let encoders: [any SemanticImageEncoding]
        do {
            encoders = try Self.makeEncoderPool(
                primary: encoder,
                workerCount: workerCount,
                makeSupplementalEncoder: makeSupplementalEncoder
            )
        } catch {
            return .indexFailed(encoded: 0, message: String(describing: error))
        }

        let runState = SemanticIndexingRunState(total: assetOrder.count)
        await SemanticIndexingCooperativePause.shared.register { [runState] in
            await runState.signalCancel()
        }
        defer {
            Task { await SemanticIndexingCooperativePause.shared.unregister() }
        }

        publish(.init(phase: .running(completed: 0, total: assetOrder.count)))
        progress(0, assetOrder.count)

        let retryPolicy = testingRetryPolicy
        let context = SemanticIndexingWorkerContext(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: vectorSpace,
            catalogInstanceID: catalogInstanceID,
            sessionID: sessionID,
            index: index,
            encoders: encoders,
            retryPolicy: retryPolicy,
            pipelineMeasureCollector: pipelineMeasureCollector
        )

        await SemanticIndexingWorkerCapGate.shared.testing_reset(to: workerCount)
        let capMonitorTask: Task<Void, Never>?
        if let monitoring = workerCapMonitoring {
            let skipOnBattery = workerCapSkipAnalysisOnBattery
            let capDecisionHandler = onWorkerCapDecision
            capMonitorTask = Task {
                while !Task.isCancelled {
                    let snap = monitoring.snapshot()
                    let decision = SemanticWorkerCapPolicy.evaluate(
                        snapshot: snap,
                        skipAnalysisOnBattery: skipOnBattery,
                        baseCap: workerCount
                    )
                    capDecisionHandler?(decision)
                    await SemanticIndexingWorkerCapGate.shared.applyTarget(decision.maxWorkers)
                    if decision.shouldPause, !workerCapIgnoresSystemPause {
                        await runState.signalCancel()
                    }
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
        } else {
            capMonitorTask = nil
        }
        defer { capMonitorTask?.cancel() }

        await withTaskGroup(of: SemanticIndexingWorkerExit.self) { group in
            for workerIndex in 0..<workerCount {
                group.addTask(priority: .utility) {
                    await Self.workerLoop(
                        workerIndex: workerIndex,
                        assetOrder: assetOrder,
                        context: context,
                        runState: runState,
                        publish: publish,
                        progress: progress
                    )
                }
            }
            for await exit in group {
                if case let .indexFailed(message) = exit {
                    await runState.signalIndexFailure(message)
                }
            }
        }

        if let failure = await runState.indexFailureMessage() {
            return .indexFailed(
                encoded: await runState.encodedCount(),
                message: failure
            )
        }
        if await runState.wasCancelled() {
            publish(.init(phase: .idle))
            return .cancelled(
                encoded: await runState.encodedCount(),
                skipped: await runState.skippedCount()
            )
        }
        if await runState.diskFull() {
            return .indexFailed(
                encoded: await runState.encodedCount(),
                message: "disk full"
            )
        }

        let done = await runState.completedCount()
        progress(done, assetOrder.count)
        publish(.init(phase: .idle))
        return .completed(
            encoded: await runState.encodedCount(),
            skipped: await runState.skippedCount()
        )
    }

    public static func sourceFileURL(libraryRoot: URL, photo: Photo) -> URL {
        libraryRoot.appendingPathComponent(photo.relativePath)
    }

    static func sourceFileURLOrThrow(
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