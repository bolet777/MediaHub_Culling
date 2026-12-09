import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
enum ContentSearchTestSupport {
    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }

    static func attachDeterministicContentSearch(to model: AppModel) {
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
    }

    static func waitForContentSearchResult(_ model: AppModel, timeout: TimeInterval = 8) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if case .result = model.contentSearch { return }
            await Task.yield()
        }
        XCTFail("résultat de recherche par contenu attendu")
    }

    static func indexLibrary(_ model: AppModel) async throws {
        model.startSemanticIndexing()
        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline {
            if model.semanticIndexingStatus.phase == .idle { return }
            await Task.yield()
        }
        XCTFail("indexation attendue")
    }
}