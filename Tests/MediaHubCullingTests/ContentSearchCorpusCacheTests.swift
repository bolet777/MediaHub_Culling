import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchCorpusCacheTests: XCTestCase {
    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }

    func testActiveSearchBuildsCorpusOncePerToken() async throws {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-corpus-cache-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "corpus-cache")
        defer {
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        for index in 0..<6 {
            try library.addImage(String(format: "2024/01/img-%02d.jpg", index + 1), format: .jpeg, shade: 0.5)
        }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: UUID().uuidString)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(12)
        while model.photos.count < 6, Date() < deadline { await Task.yield() }
        XCTAssertEqual(model.photos.count, 6)

        model.startSemanticIndexing()
        while model.semanticIndexingStatus.phase != .idle, Date().addingTimeInterval(12) > Date() {
            await Task.yield()
        }

        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: PassThroughTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { [weak model] input in
                    guard let model else { throw CancellationError() }
                    return try await Task { @MainActor in
                        try await model.rankContentSearch(input: input)
                    }.value
                }
            )
        )
        model.replaceContentSearchControllerForTests(controller)
        model.applySemanticModelReadiness(.ready)
        model.applyContentSearchModelAvailability(.ready)

        model.contentSearchState.contentSearchRanking.corpusCache.testingCorpusBuildCount = 0
        model.validateContentSearch(description: "chien")
        let waitDeadline = Date().addingTimeInterval(12)
        while Date() < waitDeadline {
            if case .result = model.contentSearch { break }
            await Task.yield()
        }
        guard case .result = model.contentSearch else {
            XCTFail("résultat attendu")
            return
        }
        let buildsAfterQuery = model.contentSearchState.contentSearchRanking.corpusCache.testingCorpusBuildCount
        XCTAssertEqual(buildsAfterQuery, 1)

        model.toggleDecisionFilter(.keep)
        let buildsAfterFilter = model.contentSearchState.contentSearchRanking.corpusCache.testingCorpusBuildCount
        XCTAssertEqual(buildsAfterFilter, 1)
    }

    func testIndexingProgressDoesNotOpenIndexOnMainForCorpusToken() async throws {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-index-progress-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "index-progress")
        defer {
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        try library.addImage("2024/01/a.jpg", format: .jpeg, shade: 0.5)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: UUID().uuidString)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        while model.photos.isEmpty { await Task.yield() }

        ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
        model.validateContentSearch(description: "chien")
        let waitDeadline = Date().addingTimeInterval(12)
        while Date() < waitDeadline {
            if case .result = model.contentSearch { break }
            await Task.yield()
        }
        guard case .result = model.contentSearch else {
            XCTFail("résultat attendu")
            return
        }
        _ = try? await model.currentContentSearchCorpusToken()
        model.contentSearchCaptureFrozenCorpusToken()
        try await Task.sleep(nanoseconds: 200_000_000)

        for step in 0..<200 {
            model.applySemanticIndexingStatus(
                SemanticIndexingStatus(phase: .running(completed: step, total: 200))
            )
        }
        XCTAssertTrue(Thread.isMainThread)
    }
}