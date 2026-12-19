import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchRefreshTests: XCTestCase {
    @MainActor
    private struct Host {
        let model: AppModel
        let library: TemporaryLibrary
        let support: URL

        static func make(photoCount: Int) async throws -> Host {
            let support = FileManager.default.temporaryDirectory
                .appendingPathComponent("cs-refresh-\(UUID().uuidString)")
            let library = try TemporaryLibrary(prefix: "cs-refresh-lib")
            let preferences = UserDefaults(suiteName: "cs-refresh-\(UUID().uuidString)")!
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
            for index in 0..<photoCount {
                try library.addImage(String(format: "2024/01/img-%02d.jpg", index + 1), format: .jpeg, shade: Double(index) / 10)
            }
            await model.add(folder: library.root)
            try await waitUntil { model.photos.count == photoCount && model.libraryRun.activeRun == nil }
            model.applySemanticModelReadiness(.ready)
            model.applyContentSearchModelAvailability(.ready)
            ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
            return Host(model: model, library: library, support: support)
        }

        func close() {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }

        static func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async throws {
            let deadline = Date().addingTimeInterval(timeout)
            while !condition(), Date() < deadline {
                await Task.yield()
            }
            XCTAssertTrue(condition())
        }
    }

    private func indexPhotos(_ host: Host, ids: [Int64]) async throws {
        guard let catalog = host.model.catalog,
              let libraryID = host.model.selectedLibraryID,
              let library = try catalog.library(id: libraryID)
        else { return }
        let session = try XCTUnwrap(host.model.access?.reopen(library))
        let indexer = SemanticIndexer()
        let encoder = DeterministicSemanticImageEncoder()
        let space = SemanticVectorSpace.testMockV1
        _ = await indexer.run(
            catalog: catalog,
            library: library,
            libraryRoot: session.url,
            vectorSpace: space,
            encoder: encoder,
            assetIDs: ids,
            progress: { _, _ in }
        )
    }

    func testFrozenRankingUntilRefreshThenPreservesSelection() async throws {
        let host = try await Host.make(photoCount: 3)
        defer { host.close() }
        let photos = host.model.photos.sorted { $0.relativePath < $1.relativePath }
        try await indexPhotos(host, ids: [photos[0].id])
        host.model.validateContentSearch(description: "figé")
        try await Host.waitUntil {
            if case .result = host.model.contentSearch { return true }
            return false
        }
        try await Host.waitUntil { host.model.contentSearchState.contentSearchFrozenCorpusToken != nil }
        let rankedBefore = host.model.contentSearchController?.rankedEntries ?? []
        let selected = photos[1]
        host.model.applySelection(SelectionState(order: [selected.id], anchor: selected.id))
        try await indexPhotos(host, ids: [photos[1].id, photos[2].id])
        if let current = try await host.model.currentContentSearchCorpusToken() {
            host.model.contentSearchObserveCorpusChange(current: current)
        }
        if case let .result(_, _, _, delta, _) = host.model.contentSearch {
            XCTAssertEqual(delta, 2)
        } else {
            XCTFail("résultat attendu")
        }
        XCTAssertEqual(host.model.contentSearchController?.rankedEntries, rankedBefore)
        host.model.refreshContentSearchFromCorpus()
        try await Host.waitUntil {
            if case .result = host.model.contentSearch { return true }
            return false
        }
        if case let .result(_, _, _, delta, _) = host.model.contentSearch {
            XCTAssertEqual(delta, 0)
        }
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == selected.id })
    }

    func testLibraryChangeStopsContentSearch() async throws {
        let host = try await Host.make(photoCount: 2)
        defer { host.close() }
        try await indexPhotos(host, ids: host.model.photos.map(\.id))
        host.model.validateContentSearch(description: "arrêt")
        try await Host.waitUntil {
            if case .result = host.model.contentSearch { return true }
            return false
        }
        let other = try TemporaryLibrary(prefix: "cs-refresh-other")
        defer { other.remove() }
        try other.addImage("other.jpg", format: .jpeg, shade: 0.5)
        await host.model.add(folder: other.root)
        try await Host.waitUntil { host.model.photos.count == 1 }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertFalse(host.model.isContentSearchActive)
        XCTAssertNil(host.model.contentSearchState.contentSearchFrozenCorpusToken)
    }
}