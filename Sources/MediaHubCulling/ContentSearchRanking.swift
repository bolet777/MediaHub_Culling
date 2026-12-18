import CullingCore
import CullingMedia
import Foundation

/// Classement de la recherche par contenu (slice 094, extrait d'`AppModel`).
///
/// Possède le cache du corpus, le dernier jeton lu, les entrées déjà classées et le budget du classement
/// immédiat. Décide, à chaque recalcul de la grille, s'il faut ne rien faire, classer tout de suite sur le
/// fil principal (corpus en cache et entrées dans le budget) ou laisser le contrôleur classer en tâche de fond.
/// Les deux classements font exactement le même calcul (`compute`).
@MainActor
final class ContentSearchRanking {
    enum Route: Equatable {
        case none
        case synchronous
        case asynchronous
    }

    /// État du contrôleur, réduit à ce qui compte pour la décision.
    enum Phase: Equatable {
        /// Préparation ou classement en cours : on attend.
        case busy
        case showingResult
        case other

        init(_ state: ContentSearchState) {
            switch state {
            case .preparing, .searching: self = .busy
            case .result: self = .showingResult
            default: self = .other
            }
        }
    }

    enum Outcome {
        case unchanged
        case ranked(ContentSearchRankingOutput)
        case needsBackgroundRanking
    }

    /// Ce que le classement lit de la bibliothèque affichée, capturé en une fois sur le fil principal.
    struct Context: Sendable {
        var catalog: Catalog
        var catalogInstanceID: UUID
        var libraryID: Int64
        var space: SemanticVectorSpace
        var photos: [Photo]
        var pairs: [StoredCapturePair]
        var serveContext: SemanticEmbeddingServeContext
        var scanEntryLimit: Int
    }

    let corpusCache = ContentSearchCorpusCache()
    /// Dernière lecture du jeton d'invalidation (hors fil principal).
    private(set) var latestCorpusToken: SemanticIndex.CorpusInvalidationToken?
    /// Entrées déjà classées. Une republication identique ne relance pas le classement.
    private var rankedEntryIDs: Set<Int64>?
    /// Au-dessus de ce nombre d'entrées, le reclassement part hors du fil principal. Les tests peuvent le régler.
    ///
    /// 250 (slice 095) : le classement immédiat coûte environ 5 ms + 34 ms par 1 000 entrées sur le fil principal,
    /// soit 12 à 15 ms à 250 entrées ; la tâche de fond ajoute 8 à 13 ms de blocage (mesures du 2026-12-18,
    /// `ContentSearchRankingMeasureTests`). À 12 000, un changement de filtre bloquait jusqu'à 450 ms.
    var synchronousEntryBudget = 250

    func recordCorpusToken(_ token: SemanticIndex.CorpusInvalidationToken?) {
        latestCorpusToken = token
    }

    /// Oublie le corpus en cache, le jeton et les entrées classées.
    func forgetCorpus() {
        corpusCache.clear()
        latestCorpusToken = nil
        rankedEntryIDs = nil
    }

    // MARK: - Décision

    /// Décision pure. Les deux dernières entrées ne sont évaluées que si la décision en dépend.
    static func route(
        entryCount: Int,
        phase: Phase,
        alreadyRanked: @autoclosure () -> Bool,
        corpusIsCached: @autoclosure () -> Bool,
        budget: Int
    ) -> Route {
        switch phase {
        case .busy:
            return .none
        case .showingResult:
            if alreadyRanked() { return .none }
        case .other:
            break
        }
        guard corpusIsCached() else { return .asynchronous }
        return entryCount > budget ? .asynchronous : .synchronous
    }

    /// Mêmes entrées que le dernier classement, ou un sur-ensemble pendant une découverte.
    static func covers(previous: Set<Int64>?, identities: Set<Int64>, discoveryIsRunning: Bool) -> Bool {
        guard let previous else { return false }
        if previous == identities { return true }
        return discoveryIsRunning && previous.isSubset(of: identities)
    }

    /// À chaque recalcul de la grille. `context` n'est lu que si le jeton du corpus est connu.
    func reconcile(
        entries: [BrowseEntry],
        phase: Phase,
        discoveryIsRunning: Bool,
        vector: [Float],
        context makeContext: () -> Context?
    ) -> Outcome {
        var context: Context?
        var corpus: SemanticSearchCorpus?
        let route = Self.route(
            entryCount: entries.count,
            phase: phase,
            alreadyRanked: Self.covers(
                previous: rankedEntryIDs,
                identities: Set(entries.map(\.identity)),
                discoveryIsRunning: discoveryIsRunning
            ),
            corpusIsCached: {
                guard latestCorpusToken != nil else { return false }
                context = makeContext()
                corpus = context.flatMap(cachedCorpus(for:))
                return corpus != nil
            }(),
            budget: synchronousEntryBudget
        )
        switch route {
        case .none:
            return .unchanged
        case .asynchronous:
            return .needsBackgroundRanking
        case .synchronous:
            guard let context, let corpus,
                  let output = try? Self.compute(entries: entries, corpus: corpus, context: context, vector: vector)
            else { return .needsBackgroundRanking }
            rankedEntryIDs = Set(entries.map(\.identity))
            return .ranked(output)
        }
    }

    // MARK: - Classements

    func cachedCorpus(for context: Context) -> SemanticSearchCorpus? {
        guard let token = latestCorpusToken else { return nil }
        return corpusCache.corpusIfMatching(
            corpusCache.key(
                catalogInstanceID: context.catalogInstanceID,
                libraryID: context.libraryID,
                vectorSpaceID: context.space.id,
                token: token
            )
        )
    }

    /// Classement immédiat, sur le fil principal, avec le corpus en cache.
    func rankSynchronously(entries: [BrowseEntry], vector: [Float], context: Context) throws -> ContentSearchRankingOutput {
        guard let corpus = cachedCorpus(for: context) else { throw CancellationError() }
        let output = try Self.compute(entries: entries, corpus: corpus, context: context, vector: vector)
        rankedEntryIDs = Set(entries.map(\.identity))
        return output
    }

    /// Classement en tâche de fond : corpus lu ou construit pour ce jeton, calcul détaché.
    func rank(
        entries: [BrowseEntry],
        vector: [Float],
        context: Context,
        token: SemanticIndex.CorpusInvalidationToken
    ) async throws -> ContentSearchRankingOutput {
        let corpusStart = ContentSearchDebugTrace.begin("corpus")
        let corpus = try await corpusCache.corpus(
            catalog: context.catalog,
            libraryID: context.libraryID,
            space: context.space,
            token: token,
            catalogInstanceID: context.catalogInstanceID
        )
        ContentSearchDebugTrace.end("corpus", started: corpusStart)
        let rankStart = ContentSearchDebugTrace.begin("rank")
        let output = try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            return try Self.compute(entries: entries, corpus: corpus, context: context, vector: vector)
        }.value
        ContentSearchDebugTrace.end("rank", started: rankStart)
        rankedEntryIDs = Set(entries.map(\.identity))
        return output
    }

    /// Le calcul commun aux deux classements.
    nonisolated static func compute(
        entries: [BrowseEntry],
        corpus: SemanticSearchCorpus,
        context: Context,
        vector: [Float]
    ) throws -> ContentSearchRankingOutput {
        let index = try SemanticIndex.openOrCreate(catalog: context.catalog, activeVectorSpace: context.space)
        defer { try? index.shutDown() }
        let photosByID = Dictionary(uniqueKeysWithValues: context.photos.map { ($0.id, $0) })
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            pairs: context.pairs,
            queryVector: vector,
            context: context.serveContext,
            space: context.space,
            scanEntryLimit: context.scanEntryLimit
        )
        return ContentSearchRankingOutput(ranked: ranked, coverage: coverage)
    }

    // MARK: - Disponibilité

    /// Disponibilité du modèle pour la recherche par contenu, calculée ici seulement.
    static func readiness(
        isSimulated: Bool,
        availability: ContentSearchModelAvailability,
        whileImporting: SemanticModelReadiness
    ) -> SemanticModelReadiness {
        if isSimulated { return .ready }
        switch availability {
        case .ready: return .ready
        case .absent, .verifying: return .unconfigured
        case let .invalid(notice): return .unavailable(message: ContentSearchL10n.semanticNotice(notice))
        case .importing: return whileImporting
        }
    }
}
