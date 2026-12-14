import CullingCore
import CullingMedia
import Foundation

/// Contrôleur image→image injectable. Il ne connaît ni tokenizer, ni
/// encodeur de texte, ni politique de correspondance faible.
@MainActor
final class SimilarPhotoSearchController: ObservableObject {
    struct Dependencies {
        var resolveReference:
            @Sendable (SimilarPhotoReferenceRequest) async throws -> SimilarPhotoReferenceResolution
        var rank: SimilarPhotoRankingWork
    }

    @Published private(set) var state: SimilarPhotoSearchState = .inactive

    private(set) var session: SimilarPhotoSearchSession?
    private(set) var requestedReference: SimilarPhotoReferenceRequest?
    private(set) var latestGeneration: UInt64 = 0
    private(set) var publishedGeneration: UInt64 = 0
    private(set) var rankedEntries: [RankedEntry] = []
    private(set) var lastCoverage: CoverageReport?

    var isActive: Bool {
        if case .inactive = state { return false }
        return true
    }

    private let dependencies: Dependencies
    private var resolvingWorkScope: WorkScope?
    private var activeLibraryID: Int64?

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    /// Démarre depuis l’identité de la vignette cliquée. Une sélection
    /// éventuelle n’entre pas dans cette API.
    func start(reference request: SimilarPhotoReferenceRequest) {
        cancelCurrentWork()
        latestGeneration &+= 1
        let generation = latestGeneration
        activeLibraryID = request.libraryID
        requestedReference = request
        rankedEntries = []
        lastCoverage = nil
        session = nil
        state = .resolvingReference(request: request, generation: generation)

        let scope = WorkScope()
        resolvingWorkScope = scope
        let dependencies = dependencies
        scope.launch(priority: .high) { [weak self] in
            do {
                let resolution = try await dependencies.resolveReference(request)
                try Task.checkCancellation()
                guard let reference = await self?.accept(
                    resolution: resolution,
                    request: request,
                    generation: generation,
                    workScope: scope
                ) else { return }
                try Task.checkCancellation()
                do {
                    let output = try await dependencies.rank(
                        SimilarPhotoRankingInput(reference: reference, generation: generation)
                    )
                    await self?.publish(output: output, generation: generation)
                } catch is CancellationError {
                    return
                } catch {
                    await self?.publishFailure(.rankingFailed, generation: generation)
                }
            } catch is CancellationError {
                return
            } catch {
                await self?.publishFailure(.referenceResolutionFailed, generation: generation)
            }
        }
    }

    /// Reclasse le périmètre courant avec la référence et le vecteur figés.
    func refreshRanking() {
        guard let current = session, activeLibraryID == current.reference.libraryID else { return }
        cancelCurrentWork()
        latestGeneration &+= 1
        let generation = latestGeneration
        let reference = current.reference
        let scope = WorkScope()
        state = .searching(reference: reference, generation: generation)
        session = SimilarPhotoSearchSession(
            reference: reference,
            generation: generation,
            sessionSort: current.sessionSort,
            state: state,
            workScope: scope
        )
        let rank = dependencies.rank
        scope.launch(priority: .high) { [weak self] in
            do {
                let output = try await rank(
                    SimilarPhotoRankingInput(reference: reference, generation: generation)
                )
                await self?.publish(output: output, generation: generation)
            } catch is CancellationError {
                return
            } catch {
                await self?.publishFailure(.rankingFailed, generation: generation)
            }
        }
    }

    func removeActiveSearch() {
        cancelCurrentWork()
        latestGeneration &+= 1
        activeLibraryID = nil
        requestedReference = nil
        session = nil
        rankedEntries = []
        lastCoverage = nil
        state = .inactive
    }

    func libraryWillChange() {
        removeActiveSearch()
    }

    func setSessionSort(_ sort: SimilarPhotoSessionSort) {
        session?.sessionSort = sort
    }

    private func accept(
        resolution: SimilarPhotoReferenceResolution,
        request: SimilarPhotoReferenceRequest,
        generation: UInt64,
        workScope: WorkScope
    ) -> SimilarPhotoReference? {
        guard generation == latestGeneration, activeLibraryID == request.libraryID else { return nil }
        switch resolution {
        case let .needsAnalysis(reason):
            state = .referenceNeedsAnalysis(request: request, reason: reason, generation: generation)
            return nil
        case let .available(reference):
            guard reference.entryIdentity == request.entryIdentity,
                  reference.libraryID == request.libraryID,
                  reference.displayFileName == request.displayFileName,
                  reference.sourceBinding.libraryId == request.libraryID
            else {
                publishFailure(.invalidResolvedReference, generation: generation)
                return nil
            }
            state = .searching(reference: reference, generation: generation)
            session = SimilarPhotoSearchSession(
                reference: reference,
                generation: generation,
                sessionSort: .proximity,
                state: state,
                workScope: workScope
            )
            resolvingWorkScope = nil
            return reference
        }
    }

    private func publish(output: SimilarPhotoRankingOutput, generation: UInt64) {
        guard generation == latestGeneration,
              generation > publishedGeneration,
              let current = session,
              current.generation == generation,
              activeLibraryID == current.reference.libraryID
        else { return }

        publishedGeneration = generation
        let ranked = Array(output.ranked.prefix(SimilarPhotoSearchCut.limit))
        var coverage = output.coverage
        coverage.shown = CoverageReport.shownCount(
            eligible: coverage.eligible,
            limit: SimilarPhotoSearchCut.limit
        )
        rankedEntries = ranked
        lastCoverage = coverage

        if coverage.eligible == 0 {
            state = .noComparableCandidate(
                reference: current.reference,
                coverage: coverage,
                generation: generation
            )
        } else {
            state = .result(reference: current.reference, coverage: coverage, generation: generation)
        }
        session?.state = state
        session?.workScope = nil
    }

    private func publishFailure(_ failure: SimilarPhotoSearchFailure, generation: UInt64) {
        guard generation == latestGeneration else { return }
        state = .failed(failure, generation: generation)
        session?.state = state
        session?.workScope = nil
    }

    private func cancelCurrentWork() {
        resolvingWorkScope?.cancelAll()
        resolvingWorkScope = nil
        session?.workScope?.cancelAll()
        session?.workScope = nil
    }
}
