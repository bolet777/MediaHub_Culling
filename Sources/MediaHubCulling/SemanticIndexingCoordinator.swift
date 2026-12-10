import CullingCore
import CullingMedia
import Foundation

/// Orchestration sémantique hors MainActor (vérif modèle, Core ML, reprise DB, indexation).
enum SemanticIndexingCoordinator {
    struct Callbacks: Sendable {
        var applyReadiness: @Sendable (SemanticModelReadiness) async -> Void
        var applyStatus: @Sendable (SemanticIndexingStatus) async -> Void
        var applyProgress: @Sendable (Int, Int) async -> Void
        var applyFinished: @Sendable (SemanticIndexOutcome) async -> Void
        var applyStartBlocked: @Sendable (String) async -> Void
        var currentSession: @Sendable (Int64) async -> FolderSession?
        var storeSession: @Sendable (FolderSession, Int64) async -> Void
    }

    nonisolated static func run(
        libraryID: Int64,
        catalog: Catalog,
        access: LibraryAccess,
        services: SemanticIndexingServices,
        callbacks: Callbacks
    ) async {
        let readiness: SemanticModelReadiness
        if services.configuration.activeVectorSpace.isSimulated {
            readiness = .ready
        } else {
            readiness = services.refreshedReadiness()
        }
        await callbacks.applyReadiness(readiness)
        guard case .ready = readiness else {
            await callbacks.applyStartBlocked(ContentSearchText.Analysis.modelUnavailable)
            await callbacks.applyStatus(SemanticIndexingStatus(phase: .idle))
            return
        }

        await BackgroundWorkAdmission.shared.waitForHigherPriorityWork { Task.isCancelled }
        guard !Task.isCancelled else {
            await callbacks.applyFinished(.cancelled(encoded: 0, skipped: 0))
            return
        }

        guard let library = try? catalog.library(id: libraryID) else {
            await callbacks.applyStartBlocked(ContentSearchText.Analysis.libraryOffline)
            await callbacks.applyStatus(SemanticIndexingStatus(phase: .idle))
            return
        }

        var session = await callbacks.currentSession(libraryID)
        if session == nil {
            session = try? access.reopen(library)
            if let session {
                await callbacks.storeSession(session, libraryID)
            }
        }
        guard let session, !Task.isCancelled else {
            if !Task.isCancelled {
                await callbacks.applyStartBlocked(ContentSearchText.Analysis.libraryAccessLost)
            }
            await callbacks.applyStatus(SemanticIndexingStatus(phase: .idle))
            return
        }

        let vectorSpace = services.configuration.activeVectorSpace
        do {
            if let index = try? SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: vectorSpace) {
                defer { try? index.shutDown() }
                _ = try SemanticIndexingRecovery.recoverAbandonedInProgress(index: index, vectorSpaceID: vectorSpace.id)
            }
        } catch {}

        let photos: [Photo]
        let pairs: [StoredCapturePair]
        do {
            photos = try catalog.photos(inLibrary: libraryID)
            pairs = try catalog.capturePairs(inLibrary: libraryID)
        } catch {
            await callbacks.applyStatus(SemanticIndexingStatus(phase: .idle))
            return
        }

        let assetIDs = SemanticAnalysisUnitResolver.encodingPhotoIDs(orderedPhotos: photos, pairs: pairs)
        var indexer = services.makeIndexer()
        let encoder: any SemanticImageEncoding
        do {
            encoder = try services.makeEncoder(catalog)
        } catch {
            await callbacks.applyStatus(SemanticIndexingStatus(phase: .idle))
            return
        }
        if var parallelIndexer = indexer as? SemanticIndexer, !encoder.isSimulated {
            parallelIndexer.workerCapMonitoring = services.makeWorkerCapMonitoring()
            parallelIndexer.workerCapSkipAnalysisOnBattery = services.skipAnalysisOnBatteryForWorkerCap()
            parallelIndexer.onWorkerCapDecision = services.onWorkerCapDecision
            parallelIndexer.workerCapIgnoresSystemPause = SemanticForceResumeHolder.shared.get()
            indexer = parallelIndexer
        }

        let outcome: SemanticIndexOutcome
        if let parallelIndexer = indexer as? SemanticIndexer {
            let supplemental: (@Sendable () throws -> any SemanticImageEncoding)?
            if encoder.isSimulated {
                supplemental = nil
            } else {
                supplemental = { try services.makeEncoder(catalog) }
            }
            outcome = await parallelIndexer.run(
                catalog: catalog,
                library: library,
                libraryRoot: session.url,
                vectorSpace: vectorSpace,
                encoder: encoder,
                assetIDs: assetIDs,
                publish: { status in
                    Task { await callbacks.applyStatus(status) }
                },
                progress: { done, total in
                    Task { await callbacks.applyProgress(done, total) }
                },
                makeSupplementalEncoder: supplemental
            )
        } else {
            outcome = await indexer.run(
                catalog: catalog,
                library: library,
                libraryRoot: session.url,
                vectorSpace: vectorSpace,
                encoder: encoder,
                assetIDs: assetIDs,
                publish: { status in
                    Task { await callbacks.applyStatus(status) }
                },
                progress: { done, total in
                    Task { await callbacks.applyProgress(done, total) }
                }
            )
        }

        await callbacks.applyFinished(outcome)
    }
}