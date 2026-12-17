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

    /// `fixedScore` : le classement réel (ordre, couverture) est gardé, mais chaque score est remplacé par cette
    /// valeur. Les vecteurs d'image de test dépendent de la date des fichiers de fixture, réécrits à chaque
    /// lancement : sans score fixé, le verdict « faible » ou « net » change d'un lancement à l'autre (environ 7 %
    /// de « net » pour 8 photos, constat du 2026-12-16).
    static func attachDeterministicContentSearch(to model: AppModel, fixedScore: Float? = nil) {
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: PassThroughTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { [weak model] input in
                    guard let model else { throw CancellationError() }
                    let output = try await Task { @MainActor in
                        try await model.rankContentSearch(input: input)
                    }.value
                    guard let fixedScore else { return output }
                    return ContentSearchRankingOutput(
                        ranked: output.ranked.map {
                            RankedEntry(
                                entryIdentity: $0.entryIdentity, analyzedFileID: $0.analyzedFileID, rank: $0.rank,
                                provenance: $0.provenance, score: fixedScore
                            )
                        },
                        coverage: output.coverage
                    )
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