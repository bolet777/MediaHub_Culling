import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import XCTest

/// Mesures mock (T037) : petits lots en CI ; voir `measures.md` pour 5k/20k hors test.
final class SemanticMockScaleMeasuresTests: XCTestCase {
    func testMockThroughputSample200Photos() async throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        var ids: [Int64] = []
        for index in 0..<200 {
            try store.catalog.upsertPhotos([
                DiscoveredPhoto(
                    relativePath: "m/IMG_\(index).jpg",
                    fileExtension: "jpg",
                    byteSize: 12_000 + Int64(index),
                    modifiedAt: Date(timeIntervalSince1970: Double(index)),
                    state: .present
                ),
            ], inLibrary: library.id)
        }
        ids = try store.catalog.photos(inLibrary: library.id).map(\.id)
        let started = Date()
        let first = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .testMockV1,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: ids,
            progress: { _, _ in }
        )
        let firstElapsed = Date().timeIntervalSince(started)
        let counting = CountingSemanticImageEncoder()
        let second = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .testMockV1,
            encoder: counting,
            assetIDs: ids,
            progress: { _, _ in }
        )
        if case .completed(let encoded, _) = first {
            XCTAssertEqual(encoded, ids.count)
        } else {
            XCTFail("first pass \(first)")
        }
        XCTAssertEqual(counting.callCount, 0)
        if case .completed(let encoded, _) = second {
            XCTAssertEqual(encoded, 0)
        } else {
            XCTFail("second pass \(second)")
        }
        XCTAssertLessThan(firstElapsed, 120)
    }

    /// Opt-in : `MEDIAHUB_SEMANTIC_MOCK_SCALE_MEASURES=1` (voir `measures.md`, T037).
    func testMockScaleMeasureOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_MOCK_SCALE_MEASURES"] == "1" else {
            throw XCTSkip("Set MEDIAHUB_SEMANTIC_MOCK_SCALE_MEASURES=1 for 5k/20k mock timing")
        }
        let scale = Int(ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_MOCK_SCALE_COUNT"] ?? "5000") ?? 5000
        XCTAssertTrue([5_000, 20_000].contains(scale), "scale must be 5000 or 20000 for measures.md")

        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        for index in 0..<scale {
            try store.catalog.upsertPhotos([
                DiscoveredPhoto(
                    relativePath: "scale/m_\(index).jpg",
                    fileExtension: "jpg",
                    byteSize: 12_000 + Int64(index % 10_000),
                    modifiedAt: Date(timeIntervalSince1970: Double(index % 1_000_000)),
                    state: .present
                ),
            ], inLibrary: library.id)
        }
        let ids = try store.catalog.photos(inLibrary: library.id).map(\.id)
        let started = Date()
        let first = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .testMockV1,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: ids,
            progress: { _, _ in }
        )
        let firstElapsed = Date().timeIntervalSince(started)
        let counting = CountingSemanticImageEncoder()
        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .testMockV1,
            encoder: counting,
            assetIDs: ids,
            progress: { _, _ in }
        )
        if case .completed(let encoded, _) = first {
            XCTAssertEqual(encoded, scale)
        } else {
            XCTFail("first pass \(first)")
        }
        XCTAssertEqual(counting.callCount, 0)
        XCTAssertLessThan(firstElapsed, scale == 20_000 ? 600 : 180)

        let instance = try store.catalog.catalogInstanceID()
        let dbURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instance, in: store.catalog.catalogDirectory
        )
        let dbBytes = try semanticSQLiteOnDiskBytes(databaseURL: dbURL)
        // Ligne brute pour measures.md (hors RSS `swift test` / compilation).
        fputs(
            "SEMANTIC_MOCK_MEASURE scale=\(scale) firstPassSeconds=\(String(format: "%.3f", firstElapsed)) semanticSQLiteBytes=\(dbBytes) secondPassEncodeCalls=\(counting.callCount)\n",
            stdout
        )
    }

    private func semanticSQLiteOnDiskBytes(databaseURL: URL) throws -> Int64 {
        let paths = [databaseURL.path, databaseURL.path + "-wal", databaseURL.path + "-shm"]
        return paths.reduce(Int64(0)) { partial, path in
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? 0
            return partial + size
        }
    }
}