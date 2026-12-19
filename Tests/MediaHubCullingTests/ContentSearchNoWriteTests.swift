import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// V-23 : la recherche par contenu ne modifie ni les octets des photos ni les lignes `cull_*`, `src_*`, `ai_*`.
@MainActor
final class ContentSearchNoWriteTests: XCTestCase {
    private static let catalogTables = [
        "cull_decision", "cull_rating", "cull_keyword", "cull_file_write", "cull_capture_pair",
        "src_asset", "src_root", "src_meta",
    ]

    private static let semanticTables = ["ai_embedding", "ai_meta", "ai_vector_space"]

    private struct Snapshot: Equatable {
        var folder: [String: String]
        var catalogRows: [String: Int]
        var semanticRows: [String: Int]
    }

    @MainActor
    private struct Host {
        let support: URL
        let library: TemporaryLibrary
        let model: AppModel
        let preferences: UserDefaults

        static func make() async throws -> Host {
            let support = FileManager.default.temporaryDirectory
                .appendingPathComponent("content-search-nowrite-\(UUID().uuidString)")
            let library = try TemporaryLibrary(prefix: "content-search-nowrite-lib")
            for index in 0..<4 {
                try library.addImage(
                    String(format: "2024/01/img-%02d.jpg", index + 1),
                    format: .jpeg,
                    shade: Double(index) / 8
                )
            }
            let preferencesName = "content-search-nowrite-\(UUID().uuidString)"
            let preferences = UserDefaults(suiteName: preferencesName)!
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
                model.photos.count == 4 && model.libraryRun.activeRun == nil
            }
            return Host(support: support, library: library, model: model, preferences: preferences)
        }

        func close() {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }

        func snapshot() throws -> Snapshot {
            Snapshot(
                folder: try folderFingerprint(),
                catalogRows: try catalogRowCounts(),
                semanticRows: try semanticRowCounts()
            )
        }

        private func folderFingerprint() throws -> [String: String] {
            var result: [String: String] = [:]
            let root = library.root
            let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
            )
            while let url = enumerator?.nextObject() as? URL {
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
                if values.isDirectory == true { continue }
                let key = url.path.replacingOccurrences(of: root.path, with: "")
                result[key] =
                    "\(values.fileSize ?? -1)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
            }
            return result
        }

        private func catalogRowCounts() throws -> [String: Int] {
            let file = support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
            var counts: [String: Int] = [:]
            for table in ContentSearchNoWriteTests.catalogTables {
                counts[table] = Int(try TestCatalog.rawQuery("SELECT COUNT(*) FROM \(table)", at: file).first?.first ?? "") ?? -1
            }
            return counts
        }

        private func semanticRowCounts() throws -> [String: Int] {
            let catalogDir = support.appendingPathComponent("catalog")
            guard let catalog = model.catalog else { return [:] }
            let instanceID = try catalog.catalogInstanceID()
            let file = SemanticIndexPaths.databaseURL(catalogInstanceID: instanceID, in: catalogDir)
            guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
            var counts: [String: Int] = [:]
            for table in ContentSearchNoWriteTests.semanticTables {
                counts[table] = Int(try TestCatalog.rawQuery("SELECT COUNT(*) FROM \(table)", at: file).first?.first ?? "") ?? -1
            }
            return counts
        }

        static func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 12) async throws {
            let deadline = Date().addingTimeInterval(timeout)
            while !condition(), Date() < deadline {
                await Task.yield()
            }
            XCTAssertTrue(condition())
        }
    }

    func testSearchRefreshAndChipRemovalLeavePhotosAndCatalogUnchanged() async throws {
        let host = try await Host.make()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.applyContentSearchModelAvailability(.ready)
        host.model.startSemanticIndexing()
        try await Host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        let before = try host.snapshot()
        host.model.validateContentSearch(description: "paysage")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        host.model.toggleDecisionFilter(.keep)
        try await Host.waitUntil { !host.model.filterBar.filters.isEmpty }
        host.model.refreshContentSearchFromCorpus()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        host.model.contentSearchState.isContentSearchDetailsPresented = true
        host.model.contentSearchState.isContentSearchDetailsPresented = false
        host.model.removeContentSearchChip()
        try await Host.waitUntil { !host.model.isContentSearchActive }
        let after = try host.snapshot()
        XCTAssertEqual(after.folder, before.folder, "octets et dates des photos inchangés")
        XCTAssertEqual(after.catalogRows, before.catalogRows, "lignes cull_* et src_* inchangées")
        XCTAssertEqual(after.semanticRows, before.semanticRows, "lignes ai_* inchangées")
    }

    func testSimilarPhotoSearchLeavesPhotosAndCatalogUnchanged() async throws {
        let host = try await Host.make()
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await Host.waitUntil {
            host.model.semanticIndexingStatus.phase == .idle
        }
        let before = try host.snapshot()
        let reference = try XCTUnwrap(host.model.photos.first)

        host.model.beginSimilarPhotoSearch(entryIdentity: reference.id)
        try await Host.waitUntil {
            switch host.model.similarPhotoSearchState {
            case .result, .noComparableCandidate, .referenceNeedsAnalysis, .failed:
                return true
            default:
                return false
            }
        }
        host.model.removeSimilarPhotoSearch()
        let after = try host.snapshot()

        XCTAssertEqual(after.folder, before.folder, "octets et dates des photos inchangés")
        XCTAssertEqual(after.catalogRows, before.catalogRows, "lignes cull_* et src_* inchangées")
        XCTAssertEqual(after.semanticRows, before.semanticRows, "lignes ai_* inchangées")
    }
}