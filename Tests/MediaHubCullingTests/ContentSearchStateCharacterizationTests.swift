import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C10 : état restant de la recherche par contenu (tri de session, volets, panneau bloquant,
/// message d'analyse refusée, jeton figé) gardé pendant l'extraction de son type. Modèle réel, catalogue, dossier et
/// préférences temporaires ; recherche par contenu déterministe.
@MainActor
final class ContentSearchStateCharacterizationTests: XCTestCase {
    private var support: URL!
    private var library: TemporaryLibrary!
    private var model: AppModel!
    private var suite: String!

    override func setUp() async throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-search-char-\(UUID().uuidString)")
        library = try TemporaryLibrary(prefix: "content-search-char-lib")
        _ = try library.addImage("2024/01/a.jpg", shade: 0.2)
        _ = try library.addImage("2024/01/b.jpg", shade: 0.5)
        _ = try library.addImage("2024/01/c.jpg", shade: 0.8)
        suite = "content-search-char-\(UUID().uuidString)"
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: suite)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 3, Date() < deadline { await Task.yield() }
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
    }

    override func tearDown() {
        model?.shutDown()
        library?.remove()
        try? FileManager.default.removeItem(at: support)
        if let suite { UserDefaults().removePersistentDomain(forName: suite) }
    }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        let deadline = Date().addingTimeInterval(8)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition())
    }

    func testASessionSortsByProximityFreezesItsCorpusAndEndsClean() async throws {
        XCTAssertNil(model.contentSearchState.contentSearchSessionSort)
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("ciel")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(model.contentSearchState.contentSearchSessionSort, .proximity)
        await waitUntil { self.model.contentSearchState.contentSearchFrozenCorpusToken != nil }
        XCTAssertFalse(model.contentSearchCorpusIsStaleForFrozenResult(), "rien n'a été analysé depuis la requête")

        let details = changes { model.contentSearchState.isContentSearchDetailsPresented = true }
        XCTAssertTrue(model.contentSearchState.isContentSearchDetailsPresented)
        let limits = changes { model.contentSearchState.isContentSearchLimitsPresented = true }
        let ended = changes { model.removeContentSearchChip() }
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertNil(model.contentSearchState.contentSearchSessionSort)
        XCTAssertFalse(model.contentSearchState.isContentSearchDetailsPresented)
        XCTAssertFalse(model.contentSearchState.isContentSearchLimitsPresented)
        XCTAssertNil(model.contentSearchState.contentSearchFrozenCorpusToken, "le jeton figé suit la session")
        XCTAssertEqual([details, limits, ended], [1, 1, 10])
    }

    func testABlockedAnalysisAndADismissedPanelAreShownThenReset() async throws {
        model.setFilterSearchMode(.content)
        let blocked = changes { model.publishContentSearchAnalysisStartBlocked("refus") }
        XCTAssertEqual(model.contentSearchState.contentSearchAnalysisStartBlockedMessage, "refus")
        let empty = changes { model.publishContentSearchAnalysisStartBlocked("") }
        XCTAssertEqual(model.contentSearchState.contentSearchAnalysisStartBlockedMessage, "refus", "un message vide ne remplace rien")

        XCTAssertFalse(model.contentSearchState.contentSearchBlockingPanelDismissed)
        let dismissed = changes { model.dismissContentSearchBlockingPanel() }
        XCTAssertTrue(model.contentSearchState.contentSearchBlockingPanelDismissed)
        model.applyContentSearchModelAvailability(model.semanticModel.contentSearchModelAvailability)
        XCTAssertFalse(model.contentSearchState.contentSearchBlockingPanelDismissed, "une nouvelle disponibilité rouvre le panneau")

        model.setFilterSearchMode(.name)
        await waitUntil { self.model.contentSearchState.contentSearchPanelPresentation == nil }
        XCTAssertEqual([blocked, empty, dismissed], [2, 0, 1])
    }

    func testRestoringTheEmbeddedModelReleasesTheQueryEncoderAndTokenizer() throws {
        let storeDirectory = support.appendingPathComponent("SemanticModel", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        model.testingSetSemanticModelStore(SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .testMockV1))
        model.semanticModel.testingTrustInjectedEmbeddedRoot = true
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true
        model.contentSearchState.setTextEncoder(MockSemanticTextEncoder())
        model.contentSearchState.setQueryTokenizer(PassThroughTokenizer())
        XCTAssertNotNil(model.contentSearchState.contentSearchTextEncoder)

        model.requestSemanticModelRestore()
        model.confirmSemanticModelRestore()
        XCTAssertNil(model.contentSearchState.contentSearchTextEncoder, "la mémoire du modèle de requête est rendue")
        XCTAssertNil(model.contentSearchState.contentSearchQueryTokenizer)
    }

    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }
}
