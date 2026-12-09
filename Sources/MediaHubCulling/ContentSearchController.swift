import CullingCore
import CullingMedia
import Foundation

/// Découpage injectable (double dans les tests).
public protocol ContentQueryTokenizing: Sendable {
    func encode(_ text: String) throws -> TokenizedQuery
}

/// Travail de classement hors fil principal, sur le catalogue courant.
struct ContentSearchRankingInput: Sendable {
    var queryVector: [Float]
    var generation: UInt64
}

struct ContentSearchRankingOutput: Sendable {
    var ranked: [RankedEntry]
    var coverage: CoverageReport
}

typealias ContentSearchRankingWork = @Sendable (ContentSearchRankingInput) async throws -> ContentSearchRankingOutput

@MainActor
final class ContentSearchController: ObservableObject {
    struct Dependencies {
        var tokenizer: ContentQueryTokenizing
        var textEncoder: SemanticTextEncoding
        var vectorSpace: SemanticVectorSpace
        /// Préparation du modèle de texte (chargement) ; annulable via annulation de la tâche.
        var prepareTextEncoder: @Sendable () async throws -> Void
        var rank: ContentSearchRankingWork
    }

    @Published private(set) var state: ContentSearchState = .inactive

    private(set) var activeQueryText: String?
    private(set) var cachedQueryVector: [Float]?
    private(set) var latestGeneration: UInt64 = 0
  private(set) var publishedGeneration: UInt64 = 0
    private(set) var rankedEntries: [RankedEntry] = []
    private(set) var lastCoverage: CoverageReport?
    private(set) var activeQueryTruncated = false

    var isActive: Bool { activeQueryText != nil }

    var onRankingPublished: (() -> Void)?
    /// Appelé seulement après une validation initiale ou un « Actualiser » explicite (pas après reclassement filtre/vue).
    var onCorpusSnapshotPublished: (() -> Void)?

    private let dependencies: Dependencies
    private var workScope: WorkScope?
    private var runToken: UInt64 = 0

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    func validate(description raw: String, readiness: SemanticModelReadiness, libraryOnline: Bool) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        cancelWork(keepingSession: true)
        switch readiness {
        case .unconfigured:
            state = .refused(.noModel)
            return
        case let .unavailable(message):
            state = .refused(.modelInvalid(message))
            return
        case .ready:
            break
        }
        guard libraryOnline else {
            state = .refused(.libraryOffline)
            return
        }

        latestGeneration &+= 1
        let generation = latestGeneration
        runToken = generation
        activeQueryText = trimmed
        activeQueryTruncated = false
        state = .preparing

        let scope = WorkScope()
        workScope = scope
        let deps = dependencies
        scope.launch(priority: .userInitiated) { [weak self] in
            do {
                let prepStart = ContentSearchDebugTrace.begin("prepareTextEncoder")
                try await deps.prepareTextEncoder()
                ContentSearchDebugTrace.end("prepareTextEncoder", started: prepStart)
                try Task.checkCancellation()
                let tokStart = ContentSearchDebugTrace.begin("tokenize")
                let tokenized = try deps.tokenizer.encode(trimmed)
                ContentSearchDebugTrace.end("tokenize", started: tokStart)
                guard !tokenized.isEmpty else {
                    await self?.publishFailure(generation: generation, message: ContentSearchText.encodeFailure)
                    return
                }
                await self?.setSearching(generation: generation)
                let encStart = ContentSearchDebugTrace.begin("encodeText")
                let vector = try await deps.textEncoder.encode(ids: tokenized.ids)
                ContentSearchDebugTrace.end("encodeText", started: encStart)
                try SemanticTextVectorValidation.validate(vector, dimension: deps.vectorSpace.dimension)
                try Task.checkCancellation()
                let rankStart = ContentSearchDebugTrace.begin("rankPipeline")
                let ranked = try await deps.rank(
                    ContentSearchRankingInput(queryVector: vector, generation: generation)
                )
                ContentSearchDebugTrace.end("rankPipeline", started: rankStart)
                let pubStart = ContentSearchDebugTrace.begin("publish")
                await self?.publishSuccess(
                    generation: generation,
                    text: trimmed,
                    truncated: tokenized.truncated,
                    vector: vector,
                    output: ranked,
                    freezeCorpusSnapshot: true
                )
                ContentSearchDebugTrace.end("publish", started: pubStart)
            } catch is CancellationError {
                await self?.discardStaleRun(generation: generation)
            } catch {
                await self?.publishFailure(generation: generation, message: ContentSearchText.readableFailure(error))
            }
        }
    }

    /// Met à jour le compteur « photos analysées depuis » sans modifier le classement figé.
    func setNewlyAnalyzedSinceQuery(_ count: Int) {
        guard case let .result(query, coverage, _) = state else { return }
        state = .result(query: query, coverage: coverage, newlyAnalyzedSinceQuery: max(0, count))
    }

    /// Reclasse après « Actualiser » : même vecteur, corpus reconstruit, compteur remis à zéro.
    func refreshFromCorpusUpdate(readiness: SemanticModelReadiness, libraryOnline: Bool) {
        guard let vector = cachedQueryVector, let text = activeQueryText else { return }
        guard case .ready = readiness, libraryOnline else { return }
        latestGeneration &+= 1
        let generation = latestGeneration
        runToken = generation
        state = .searching
        let deps = dependencies
        let scope = WorkScope()
        workScope = scope
        scope.launch(priority: .userInitiated) { [weak self] in
            do {
                let output = try await deps.rank(
                    ContentSearchRankingInput(queryVector: vector, generation: generation)
                )
                await self?.publishSuccess(
                    generation: generation,
                    text: text,
                    truncated: self?.activeQueryTruncated ?? false,
                    vector: vector,
                    output: output,
                    newlyAnalyzedSinceQuery: 0,
                    freezeCorpusSnapshot: true
                )
            } catch is CancellationError {
                await self?.discardStaleRun(generation: generation)
            } catch {
                await self?.publishFailure(generation: generation, message: ContentSearchText.readableFailure(error))
            }
        }
    }

    /// Reclasse avec le vecteur en cache (changement de vue ou de filtre).
    func refreshRanking(readiness: SemanticModelReadiness, libraryOnline: Bool) {
        guard let vector = cachedQueryVector, let text = activeQueryText else { return }
        guard case .ready = readiness, libraryOnline else { return }
        latestGeneration &+= 1
        let generation = latestGeneration
        runToken = generation
        state = .searching
        let deps = dependencies
        let scope = WorkScope()
        workScope = scope
        scope.launch(priority: .userInitiated) { [weak self] in
            do {
                let output = try await deps.rank(
                    ContentSearchRankingInput(queryVector: vector, generation: generation)
                )
                await self?.publishSuccess(
                    generation: generation,
                    text: text,
                    truncated: false,
                    vector: vector,
                    output: output,
                    newlyAnalyzedSinceQuery: 0
                )
            } catch is CancellationError {
                await self?.discardStaleRun(generation: generation)
            } catch {
                await self?.publishFailure(generation: generation, message: ContentSearchText.readableFailure(error))
            }
        }
    }

    func removeActiveSearch() {
        cancelWork(keepingSession: false)
        activeQueryText = nil
        activeQueryTruncated = false
        cachedQueryVector = nil
        rankedEntries = []
        lastCoverage = nil
        state = .inactive
    }

    func libraryWillChange() {
        removeActiveSearch()
    }

    func cancelWork(keepingSession: Bool) {
        workScope?.cancelAll()
        workScope = nil
        if !keepingSession {
            runToken = 0
        }
    }

    private func setSearching(generation: UInt64) {
        guard generation == runToken || generation == latestGeneration else { return }
        state = .searching
    }

    func publishSuccess(
        generation: UInt64,
        text: String,
        truncated: Bool,
        vector: [Float],
        output: ContentSearchRankingOutput,
        newlyAnalyzedSinceQuery: Int = 0,
        freezeCorpusSnapshot: Bool = false
    ) {
        guard generation == latestGeneration else { return }
        guard generation > publishedGeneration else { return }
        publishedGeneration = generation
        cachedQueryVector = vector
        rankedEntries = output.ranked
        lastCoverage = output.coverage
        let query = ContentQuery(text: text, truncated: truncated, generation: generation)
        activeQueryTruncated = truncated
        state = .result(
            query: query,
            coverage: output.coverage,
            newlyAnalyzedSinceQuery: newlyAnalyzedSinceQuery
        )
        if freezeCorpusSnapshot {
            onCorpusSnapshotPublished?()
        }
        onRankingPublished?()
    }

    func applySynchronousRanking(_ output: ContentSearchRankingOutput) {
        guard isActive, let text = activeQueryText else { return }
        rankedEntries = output.ranked
        lastCoverage = output.coverage
        let query = ContentQuery(text: text, truncated: activeQueryTruncated, generation: latestGeneration)
        state = .result(query: query, coverage: output.coverage, newlyAnalyzedSinceQuery: 0)
    }

    private func publishFailure(generation: UInt64, message: String) {
        guard generation == latestGeneration else { return }
        state = .failed(message)
    }

    private func discardStaleRun(generation: UInt64) {
        guard generation != latestGeneration else { return }
    }
}