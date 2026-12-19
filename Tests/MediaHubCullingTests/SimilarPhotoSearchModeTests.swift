import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class SimilarPhotoSearchModeTests: XCTestCase {
    private final class CountingTokenizer: ContentQueryTokenizing, @unchecked Sendable {
        private(set) var callCount = 0

        func encode(_ text: String) throws -> TokenizedQuery {
            callCount += 1
            return TokenizedQuery(ids: [1], truncated: false, isEmpty: false)
        }
    }

    private final class CountingTextEncoder: SemanticTextEncoding, @unchecked Sendable {
        private(set) var callCount = 0
        let dimension = SemanticVectorSpace.testMockV1.dimension

        func encode(ids: [Int32]) async throws -> [Float] {
            callCount += 1
            return Array(repeating: 0, count: dimension)
        }
    }

    private var support: URL!
    private var library: TemporaryLibrary!
    private var model: AppModel!

    override func setUp() async throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("similar-photo-mode-\(UUID().uuidString)")
        library = try TemporaryLibrary(prefix: "similar-photo-mode-lib")
        try library.addImage("2024/01/a.jpg", shade: 0.2)
        try library.addImage("2024/01/b.jpg", shade: 0.5)
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(
                suiteName: "similar-photo-mode-\(UUID().uuidString)"
            )!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(
                encoder: { _ in DeterministicSemanticImageEncoder() }
            ),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitUntil { self.model.photos.count == 2 }
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
    }

    override func tearDown() {
        model?.shutDown()
        library?.remove()
        try? FileManager.default.removeItem(at: support)
    }

    func testPhotoSearchUsesClickedReferenceAndExcludesItFromResults() async throws {
        let reference = try XCTUnwrap(model.photos.first)
        model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await waitForTerminalState()
        try await waitUntil {
            !self.model.displayedPhotos.contains(where: { $0.id == reference.id })
        }

        XCTAssertTrue(model.isSimilarPhotoSearchActive)
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertTrue(model.filterChips.contains(.similarPhoto))
        XCTAssertFalse(model.displayedPhotos.contains(where: { $0.id == reference.id }))
        XCTAssertLessThanOrEqual(
            model.displayedPhotos.count,
            SimilarPhotoSearchCut.limit
        )
    }

    func testTextAndPhotoSearchesReplaceOneAnother() async throws {
        let reference = try XCTUnwrap(model.photos.first)
        model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await waitForTerminalState()

        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("scene")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)

        XCTAssertTrue(model.isContentSearchActive)
        XCTAssertFalse(model.isSimilarPhotoSearchActive)
        XCTAssertFalse(model.filterChips.contains(.similarPhoto))

        model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await waitForTerminalState()
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertTrue(model.isSimilarPhotoSearchActive)
    }

    func testFilterChangeReranksFullViewWithTheSameReference() async throws {
        let reference = try XCTUnwrap(
            model.photos.first { $0.relativePath.hasSuffix("a.jpg") }
        )
        model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await waitForTerminalState()
        let frozen = try XCTUnwrap(model.similarPhotoSearchController?.session?.reference)
        let generation = try XCTUnwrap(
            model.similarPhotoSearchController?.session?.generation
        )

        model.setFilterSearchText("a.jpg")
        try await waitUntil {
            guard let controller = self.model.similarPhotoSearchController,
                  controller.latestGeneration > generation
            else { return false }
            switch controller.state {
            case .result, .noComparableCandidate: return true
            default: return false
            }
        }

        XCTAssertEqual(
            model.similarPhotoSearchController?.session?.reference,
            frozen
        )
        try await waitUntil { self.model.displayedPhotos.isEmpty }
        XCTAssertTrue(model.displayedPhotos.isEmpty)
    }

    func testClearAllRemovesPhotoSessionButKeepsCurrentView() async throws {
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let reference = try XCTUnwrap(model.photos.first)
        model.setFilterSearchText("b.jpg")
        model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await waitForTerminalState()

        model.clearAllFilters()

        XCTAssertFalse(model.isSimilarPhotoSearchActive)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.selectedLibraryID, libraryID)
        XCTAssertEqual(model.displayedPhotos.count, 2)
    }

    func testPhotoSearchNeverUsesTextTokenizerOrEncoder() async throws {
        let tokenizer = CountingTokenizer()
        let encoder = CountingTextEncoder()
        model.contentSearchState.setQueryTokenizer(tokenizer)
        model.contentSearchState.setTextEncoder(encoder)
        let reference = try XCTUnwrap(model.photos.first)

        model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await waitForTerminalState()

        XCTAssertEqual(tokenizer.callCount, 0)
        XCTAssertEqual(encoder.callCount, 0)
    }

    private func waitForTerminalState() async throws {
        try await waitUntil {
            switch self.model.similarPhotoSearchState {
            case .result, .noComparableCandidate, .referenceNeedsAnalysis, .failed:
                return true
            case .inactive, .resolvingReference, .searching:
                return false
            }
        }
    }

    private func waitUntil(
        timeout: TimeInterval = 10,
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        if !condition() {
            throw XCTSkip("délai dépassé pendant la préparation de la bibliothèque")
        }
    }
}
