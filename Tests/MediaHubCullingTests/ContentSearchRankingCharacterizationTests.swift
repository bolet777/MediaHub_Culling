import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Caractérisation du classement de la recherche par contenu avant son extraction d'`AppModel` (slice 094).
/// Ces tests décrivent le trajet pris (rien, synchrone, asynchrone) et le résultat visible ; ils ne doivent pas
/// changer pendant l'extraction. Seule la façon d'abaisser le budget pourra changer.
@MainActor
final class ContentSearchRankingCharacterizationTests: XCTestCase {
    // MARK: - Synchrone ou asynchrone

    func testBelowBudgetWithCachedCorpusRerankSynchronously() async throws {
        let host = try await RankingHost.make(photoCount: 6)
        defer { host.close() }
        try await host.searchWithThreeKept()
        host.resetObservations()

        host.model.toggleDecisionFilter(.keep)

        XCTAssertEqual(host.model.displayedPhotos.count, 3)
        XCTAssertEqual(host.asyncRanks.count, 0, "aucun classement asynchrone sous le budget")
        XCTAssertFalse(host.sawSearching, "le reclassement synchrone ne passe pas par « recherche en cours »")
        XCTAssertEqual(host.rankedIdentities, Set(host.model.displayedPhotos.map(\.id)))
        guard case .result = host.model.contentSearch else { return XCTFail("résultat attendu") }
    }

    func testAboveBudgetRerankAsynchronously() async throws {
        let host = try await RankingHost.make(photoCount: 6)
        defer { host.close() }
        try await host.searchWithThreeKept()
        host.model.contentSearchState.contentSearchRanking.synchronousEntryBudget = 2
        host.resetObservations()

        host.model.toggleDecisionFilter(.keep)

        XCTAssertTrue(host.sawSearching, "au-dessus du budget, l'état passe par « recherche en cours »")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        try await RankingHost.waitUntil { host.model.displayedPhotos.count == 3 }
        XCTAssertEqual(host.asyncRanks.count, 1)
        XCTAssertEqual(host.rankedIdentities, Set(host.model.displayedPhotos.map(\.id)))
    }

    func testAtBudgetStillRanksSynchronously() async throws {
        let host = try await RankingHost.make(photoCount: 6)
        defer { host.close() }
        try await host.searchWithThreeKept()
        host.model.contentSearchState.contentSearchRanking.synchronousEntryBudget = 3
        host.resetObservations()

        host.model.toggleDecisionFilter(.keep)

        XCTAssertEqual(host.model.displayedPhotos.count, 3)
        XCTAssertEqual(host.asyncRanks.count, 0, "le budget est inclusif")
        XCTAssertFalse(host.sawSearching)
    }

    func testForgottenCorpusRerankAsynchronouslyEvenBelowBudget() async throws {
        let host = try await RankingHost.make(photoCount: 6)
        defer { host.close() }
        try await host.searchWithThreeKept()
        host.model.contentSearchClearCorpusRuntimeState()
        host.resetObservations()

        host.model.toggleDecisionFilter(.keep)

        XCTAssertTrue(host.sawSearching)
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        try await RankingHost.waitUntil { host.model.displayedPhotos.count == 3 }
        XCTAssertEqual(host.asyncRanks.count, 1)
    }

    func testSameEntriesDoNotRerank() async throws {
        let host = try await RankingHost.make(photoCount: 6)
        defer { host.close() }
        try await host.searchWithThreeKept()
        let order = host.model.displayedPhotos.map(\.id)
        host.resetObservations()

        host.model.recomputeDisplayedPhotos()

        XCTAssertEqual(host.asyncRanks.count, 0)
        XCTAssertFalse(host.sawSearching)
        XCTAssertTrue(host.states.isEmpty, "aucune publication d'état")
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), order)
    }

    // MARK: - Budget par défaut (slice 095)

    func testDefaultBudgetSendsAFilterLeavingMoreThan250EntriesToTheBackground() async throws {
        let host = try await RankingHost.make(photoCount: 1, syntheticCount: 449, ranking: .everything)
        defer { host.close() }
        try await host.keep(count: 300)
        try await host.searchAll()
        host.resetObservations()

        host.model.toggleDecisionFilter(.keep)

        XCTAssertTrue(host.sawSearching, "plus de 250 entrées : tâche de fond")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        XCTAssertEqual(host.asyncRanks.count, 1)
    }

    func testDefaultBudgetRanksAFilterLeaving250EntriesOrFewerImmediately() async throws {
        let host = try await RankingHost.make(photoCount: 1, syntheticCount: 449, ranking: .everything)
        defer { host.close() }
        try await host.keep(count: 200)
        try await host.searchAll()
        host.resetObservations()

        host.model.toggleDecisionFilter(.keep)

        XCTAssertFalse(host.sawSearching, "250 entrées ou moins : immédiat")
        XCTAssertEqual(host.asyncRanks.count, 0)
        guard case .result = host.model.contentSearch else { return XCTFail("résultat attendu") }
    }

    // MARK: - Équivalence

    func testImmediateAndBackgroundRankingGiveTheSameResultForTheSameEntries() async throws {
        let host = try await RankingHost.make(photoCount: 8)
        defer { host.close() }
        try await host.searchAll()
        let vector = try XCTUnwrap(host.model.contentSearchController?.cachedQueryVector)
        let entries = try host.model.buildBrowseSnapshotForContentSearch().entries
        XCTAssertEqual(entries.count, 8)

        let immediate = try host.model.rankContentSearchSynchronously(entries: entries, vector: vector)
        let background = try await host.model.rankContentSearch(
            input: ContentSearchRankingInput(queryVector: vector, generation: 0)
        )

        XCTAssertFalse(immediate.ranked.isEmpty)
        XCTAssertEqual(immediate.ranked.map(\.entryIdentity), background.ranked.map(\.entryIdentity), "même ordre")
        XCTAssertEqual(immediate.ranked, background.ranked, "mêmes rangs, provenances et scores")
        XCTAssertEqual(immediate.coverage, background.coverage)
    }

    // MARK: - « 200 de plus »

    func testShowMoreBeyondRankedEntriesRerankAsynchronouslyAndKeepsTheWindow() async throws {
        let host = try await RankingHost.make(photoCount: 1, syntheticCount: 450, ranking: .upToScanLimit)
        defer { host.close() }
        try await host.searchAll()
        XCTAssertEqual(host.model.contentSearchController?.rankedEntries.count, SearchCut.limit)
        XCTAssertEqual(host.model.displayedPhotos.count, SearchCut.limit)
        host.resetObservations()

        host.model.showMoreContentSearchResults()

        XCTAssertTrue(host.sawSearching)
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        try await RankingHost.waitUntil { host.model.displayedPhotos.count == 2 * SearchCut.limit }
        XCTAssertEqual(host.asyncRanks.count, 1)
        XCTAssertEqual(host.scanLimits.last, 2 * SearchCut.limit, "la limite de parcours suit la fenêtre")
        XCTAssertEqual(host.model.contentSearchController?.displayWindow.visibleCount, 2 * SearchCut.limit)
        XCTAssertEqual(host.model.contentSearchController?.preserveWeakMatchPresentationOnNextPublish, false)
    }

    func testShowMoreWithinRankedEntriesOnlyRecomputesTheGrid() async throws {
        let host = try await RankingHost.make(photoCount: 1, syntheticCount: 450, ranking: .everything)
        defer { host.close() }
        try await host.searchAll()
        XCTAssertEqual(host.model.contentSearchController?.rankedEntries.count, 451)
        XCTAssertEqual(host.model.displayedPhotos.count, SearchCut.limit)
        host.resetObservations()

        host.model.showMoreContentSearchResults()

        XCTAssertEqual(host.model.displayedPhotos.count, 2 * SearchCut.limit, "la grille s'élargit tout de suite")
        XCTAssertEqual(host.asyncRanks.count, 0)
        XCTAssertFalse(host.sawSearching)

        host.model.showMoreContentSearchResults()
        XCTAssertEqual(host.model.displayedPhotos.count, 451)
        XCTAssertEqual(host.model.contentSearchController?.displayWindow.visibleCount, 451)

        host.resetObservations()
        host.model.showMoreContentSearchResults()
        XCTAssertEqual(host.model.displayedPhotos.count, 451, "tout est visible : rien ne change")
        XCTAssertEqual(host.asyncRanks.count, 0)
        XCTAssertTrue(host.states.isEmpty)
    }
}

// MARK: - Hôte

@MainActor
private final class RankingHost {
    enum Ranking {
        /// Classement réel.
        case real
        /// Toutes les entrées présentées sont éligibles ; on en classe autant que la limite de parcours.
        case upToScanLimit
        /// Toutes les entrées présentées sont éligibles et classées, quelle que soit la limite.
        case everything
    }

    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }

    let support: URL
    let library: TemporaryLibrary
    let model: AppModel
    private(set) var asyncRanks = Counter()
    private(set) var scanLimits: [Int] = []
    private(set) var states: [ContentSearchState] = []
    private var stateWatch: AnyCancellable?

    final class Counter {
        var count = 0
    }

    private init(support: URL, library: TemporaryLibrary, model: AppModel) {
        self.support = support
        self.library = library
        self.model = model
    }

    static func make(photoCount: Int, syntheticCount: Int = 0, ranking: Ranking = .real) async throws -> RankingHost {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-search-ranking-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "content-search-ranking-lib")
        let preferences = UserDefaults(suiteName: "content-search-ranking-\(UUID().uuidString)")!
        for index in 0..<photoCount {
            try library.addImage(
                String(format: "2024/01/img-%02d.jpg", index + 1),
                format: .jpeg,
                shade: Double(index) / 10
            )
        }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        let host = RankingHost(support: support, library: library, model: model)
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitUntil { model.photos.count == photoCount && model.libraryRun.activeRun == nil }
        try await ContentSearchTestSupport.indexLibrary(model)
        if syntheticCount > 0 {
            let catalog = try XCTUnwrap(model.catalog)
            let libraryID = try XCTUnwrap(model.selectedLibraryID)
            let synthetic = (0..<syntheticCount).map { index in
                DiscoveredPhoto(
                    relativePath: String(format: "synthetic/p%04d.jpg", index), fileExtension: "jpg",
                    byteSize: 1_000, modifiedAt: Date(timeIntervalSince1970: 1_600_000_000 + Double(index)),
                    state: .present
                )
            }
            _ = try catalog.upsertPhotos(synthetic, inLibrary: libraryID)
            try await waitUntil(timeout: 30) { model.photos.count == photoCount + syntheticCount }
        }
        host.attach(ranking: ranking)
        return host
    }

    private func attach(ranking: Ranking) {
        let counter = asyncRanks
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: PassThroughTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { [weak self] input in
                    try await Task { @MainActor in
                        guard let self else { throw CancellationError() }
                        counter.count += 1
                        let scanLimit = self.model.contentSearchController?.scanEntryLimit ?? SearchCut.limit
                        self.scanLimits.append(scanLimit)
                        let real = try await self.model.rankContentSearch(input: input)
                        let fixed = real.ranked.map {
                            RankedEntry(
                                entryIdentity: $0.entryIdentity, analyzedFileID: $0.analyzedFileID, rank: $0.rank,
                                provenance: $0.provenance, score: 0.5
                            )
                        }
                        switch ranking {
                        case .real:
                            return ContentSearchRankingOutput(ranked: fixed, coverage: real.coverage)
                        case .upToScanLimit, .everything:
                            let entries = try self.model.buildBrowseSnapshotForContentSearch().entries
                            let kept = ranking == .everything ? entries : Array(entries.prefix(scanLimit))
                            let ranked = kept.enumerated().map { offset, entry in
                                RankedEntry(
                                    entryIdentity: entry.identity, analyzedFileID: entry.identity, rank: offset + 1,
                                    provenance: .own, score: 0.5
                                )
                            }
                            return ContentSearchRankingOutput(
                                ranked: ranked,
                                coverage: CoverageReport(
                                    entriesInView: entries.count, eligible: entries.count,
                                    shown: min(entries.count, SearchCut.limit)
                                )
                            )
                        }
                    }.value
                }
            )
        )
        model.replaceContentSearchControllerForTests(controller)
        model.applySemanticModelReadiness(.ready)
        model.applyContentSearchModelAvailability(.ready)
        stateWatch = controller.$state.dropFirst().sink { [weak self] state in
            self?.states.append(state)
        }
    }

    /// Trois photos sur six reçoivent « garder », puis une recherche aboutit sur toute la vue.
    /// Les `count` premières photos (par chemin) reçoivent « garder », d'un coup.
    func keep(count: Int) async throws {
        let catalog = try XCTUnwrap(model.catalog)
        let sorted = model.photos.sorted { $0.relativePath < $1.relativePath }
        try catalog.setDecisions(sorted.prefix(count).map { DecisionChange(photoID: $0.id, decision: .keep) })
        try await RankingHost.waitUntil(timeout: 30) { self.model.decisionState.decisions.count == count }
    }

    func searchWithThreeKept() async throws {
        let sorted = model.photos.sorted { $0.relativePath < $1.relativePath }
        for photo in sorted.prefix(3) {
            model.applySelection(SelectionState(order: [photo.id], anchor: photo.id))
            model.decide(.keep)
        }
        try await RankingHost.waitUntil {
            self.model.decisionState.decisions.values.filter { $0 == .keep }.count == 3
        }
        try await searchAll()
    }

    func searchAll() async throws {
        model.validateContentSearch(description: "caractérisation")
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        try await Task.sleep(nanoseconds: 100_000_000)
    }

    func resetObservations() {
        asyncRanks.count = 0
        scanLimits = []
        states = []
    }

    var sawSearching: Bool {
        states.contains { if case .searching = $0 { return true }; return false }
    }

    var rankedIdentities: Set<Int64> {
        Set(model.contentSearchController?.rankedEntries.map(\.entryIdentity) ?? [])
    }

    func close() {
        stateWatch = nil
        model.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
    }

    static func waitUntil(timeout: TimeInterval = 8, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }
}
