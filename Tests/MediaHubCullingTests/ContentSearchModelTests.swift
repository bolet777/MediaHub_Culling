import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchModelTests: XCTestCase {
    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }

    @MainActor
    private struct Host {
        let support: URL
        let library: TemporaryLibrary
        let model: AppModel
        let preferences: UserDefaults

        static func make(photoCount: Int) async throws -> Host {
            let support = FileManager.default.temporaryDirectory
                .appendingPathComponent("content-search-model-\(UUID().uuidString)")
            let library = try TemporaryLibrary(prefix: "content-search-model-lib")
            let preferencesName = "content-search-model-\(UUID().uuidString)"
            let preferences = UserDefaults(suiteName: preferencesName)!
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
            await model.start()?.value
            await model.add(folder: library.root)
            try await waitUntil {
                model.photos.count == photoCount && model.libraryRun.activeRun == nil
            }
            return Host(support: support, library: library, model: model, preferences: preferences)
        }

        func close() {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }

        static func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 8) async throws {
            let deadline = Date().addingTimeInterval(timeout)
            while !condition(), Date() < deadline {
                await Task.yield()
            }
            XCTAssertTrue(condition())
        }
    }

    private func attachDeterministicContentSearch(to model: AppModel) {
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

    func testRankingAppliesAfterFilterWithoutReencoding() async throws {
        let host = try await Host.make(photoCount: 4)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        host.model.validateContentSearch(description: "query-a")
        try await Host.waitUntil {
            if case .result = host.model.contentSearch { return true }
            return false
        }
        let vectorBefore = host.model.contentSearchController?.cachedQueryVector
        host.model.toggleDecisionFilter(.keep)
        try await Host.waitUntil {
            host.model.displayedPhotos.count < 4
        }
        XCTAssertEqual(host.model.contentSearchController?.cachedQueryVector, vectorBefore)
        XCTAssertEqual(host.model.contentSearchController?.activeQueryText, "query-a")
    }

    func testRemovingChipRestoresPathOrderAndPreservesSelectionWhenStillVisible() async throws {
        let host = try await Host.make(photoCount: 3)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        let target = host.model.photos.sorted { $0.relativePath < $1.relativePath }[1]
        host.model.applySelection(SelectionState(order: [target.id], anchor: target.id))
        let pathBefore = host.model.displayedPhotos.map(\.relativePath).sorted()
        host.model.validateContentSearch(description: "chip-test")
        try await Host.waitUntil { if case .result = host.model.contentSearch { return true }; return false }
        if case .result = host.model.contentSearch {
            XCTAssertFalse(host.model.contentSearchController?.rankedEntries.isEmpty ?? true)
        } else {
            XCTFail("résultat attendu")
        }
        host.model.removeContentSearchChip()
        XCTAssertEqual(host.model.displayedPhotos.map(\.relativePath), pathBefore)
        XCTAssertEqual(host.model.selectedPhotoID, target.id)
    }

    func testProximitySortNeverWritesLibrarySortDirection() async throws {
        let host = try await Host.make(photoCount: 2)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        let key = LibraryPresentationPreference.sortDefaultsKey
        host.model.setSortDirection(.descending)
        let storedAfterDescending = host.preferences.string(forKey: key)
        host.model.validateContentSearch(description: "prox-test")
        try await Host.waitUntil { if case .result = host.model.contentSearch { return true }; return false }
        host.model.setContentSearchProximitySort()
        XCTAssertEqual(host.preferences.string(forKey: key), storedAfterDescending)
        XCTAssertEqual(host.model.contentSearchState.contentSearchSessionSort, .proximity)
        host.model.setSortDirection(.ascending)
        XCTAssertEqual(host.preferences.string(forKey: key), LibrarySortDirection.ascending.rawValue)
    }

    func testSubmitContentSearchDoesNotWriteLibrarySortDirection() async throws {
        let host = try await Host.make(photoCount: 2)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        let key = LibraryPresentationPreference.sortDefaultsKey
        host.model.setSortDirection(.descending)
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("via-submit")
        host.model.submitFilterSearchField()
        try await Host.waitUntil { if case .result = host.model.contentSearch { return true }; return false }
        XCTAssertEqual(host.preferences.string(forKey: key), LibrarySortDirection.descending.rawValue)
    }

    func testSmartCollectionUnavailableDuringContentSearch() async throws {
        let host = try await Host.make(photoCount: 3)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        host.model.toggleDecisionFilter(.keep)
        try await Host.waitUntil { host.model.combinationToSave != nil }
        XCTAssertTrue(host.model.offersSmartCollectionSave)
        host.model.validateContentSearch(description: "blocked")
        try await Host.waitUntil { if case .result = host.model.contentSearch { return true }; return false }
        XCTAssertTrue(host.model.offersSmartCollectionSave)
        XCTAssertFalse(host.model.canSaveCollection)
        XCTAssertEqual(host.model.smartCollectionSaveHelp, ContentSearchText.smartCollectionBlocked)
        host.model.requestSavingSmartCollection()
        XCTAssertNil(host.model.collectionDraft)
        host.model.removeContentSearchChip()
        try await Host.waitUntil { !host.model.isContentSearchActive }
        XCTAssertTrue(host.model.canSaveCollection)
    }

    func testFilteredPhotoExcludedFromContentRanking() async throws {
        let host = try await Host.make(photoCount: 4)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        let excluded = host.model.photos.sorted { $0.relativePath < $1.relativePath }.last!
        host.model.toggleDecisionFilter(.keep)
        try await Host.waitUntil { host.model.displayedPhotos.count < 4 }
        host.model.validateContentSearch(description: "subset")
        try await Host.waitUntil { if case .result = host.model.contentSearch { return true }; return false }
        XCTAssertFalse(host.model.displayedPhotos.contains(where: { $0.id == excluded.id }))
        if let coverage = host.model.contentSearchController?.lastCoverage {
            XCTAssertEqual(coverage.entriesInView, host.model.browseEntries.count)
            XCTAssertTrue(coverage.satisfiesInvariant)
        }
    }

    func testLibrarySortDirectionPreferenceUnchangedByContentSearch() async throws {
        let host = try await Host.make(photoCount: 2)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: host.model)
        host.model.setSortDirection(.descending)
        host.model.validateContentSearch(description: "tri")
        try await Host.waitUntil { if case .result = host.model.contentSearch { return true }; return false }
        XCTAssertEqual(host.model.presentation.sortDirection, .descending)
        host.model.removeContentSearchChip()
        XCTAssertEqual(host.model.presentation.sortDirection, .descending)
    }

    /// Slice 063 : filtre appliqué + recherche par contenu + sélection, caractérisés avant l'extraction.
    func testFilterDuringContentSearchKeepsRankingAndNarrowsSelectionToVisiblePhotos() async throws {
        let host = try await Host.make(photoCount: 4)
        defer { host.close() }
        let model = host.model
        model.startSemanticIndexing()
        try await Host.waitUntil { model.semanticIndexingStatus.phase == .idle }
        attachDeterministicContentSearch(to: model)
        let sorted = model.photos.sorted { $0.relativePath < $1.relativePath }
        let kept = sorted[0].id
        let rejected = [sorted[2].id, sorted[3].id]
        model.applySelection(SelectionState(order: rejected, anchor: rejected[0]))
        model.decideGroup(.reject)
        try await Host.waitUntil { rejected.allSatisfy { model.decisionState.decisions[$0] == .reject } }

        model.validateContentSearch(description: "filtre-selection")
        try await Host.waitUntil { if case .result = model.contentSearch { return true }; return false }
        let vectorBefore = model.contentSearchController?.cachedQueryVector
        let ranked = model.contentSearchController?.rankedEntries.map(\.entryIdentity) ?? []
        XCTAssertEqual(Set(ranked), Set(sorted.map(\.id)))
        XCTAssertEqual(model.displayedPhotos.map(\.id), ranked)

        // Sélection : une photo qui restera visible (ancre) et une photo que le filtre retirera (principale).
        model.applySelection(SelectionState(order: [kept, rejected[0]], anchor: kept))
        model.toggleDecisionFilter(.undecided)
        try await Host.waitUntil { model.displayedPhotos.count == 2 }
        let visible: Set<Int64> = [sorted[0].id, sorted[1].id]
        XCTAssertEqual(model.displayedPhotos.map(\.id), ranked.filter { visible.contains($0) })
        XCTAssertEqual(model.selection.order, [kept])
        XCTAssertEqual(model.selectedPhotoID, kept)
        XCTAssertEqual(model.contentSearchController?.cachedQueryVector, vectorBefore)
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "filtre-selection")

        model.toggleDecisionFilter(.undecided)
        try await Host.waitUntil { model.displayedPhotos.count == 4 }
        XCTAssertEqual(model.displayedPhotos.map(\.id), ranked)
        XCTAssertEqual(model.selection.order, [kept], "une photo retirée ne revient pas dans la sélection")
        XCTAssertEqual(model.contentSearchController?.cachedQueryVector, vectorBefore)
    }
}