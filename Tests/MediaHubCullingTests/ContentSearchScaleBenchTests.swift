import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Banc opt-in slice 042 : `MEDIAHUB_SEMANTIC_SCALE_BENCH=1`
/// `MEDIAHUB_SEMANTIC_SCALE_VECTORS` ∈ {3000, 20000, 81000} (défaut 3000).
final class ContentSearchScaleBenchTests: XCTestCase {
    private func requireBench() throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_SCALE_BENCH"] == "1" else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_SCALE_BENCH=1")
        }
    }

    func testScaleBenchOptIn() throws {
        try requireBench()
        let vectorTarget = Int(ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_SCALE_VECTORS"] ?? "3000") ?? 3000
        XCTAssertTrue([3_000, 20_000, 81_000].contains(vectorTarget))
        let photoCount = 81_000
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()

        print("[bench] insertion \(photoCount) photos…")
        let insertStart = CFAbsoluteTimeGetCurrent()
        for batchStart in stride(from: 0, to: photoCount, by: 2_000) {
            let end = min(batchStart + 2_000, photoCount)
            let batch = (batchStart..<end).map { index in
                DiscoveredPhoto(
                    relativePath: "scale/IMG_\(index).jpg",
                    fileExtension: "jpg",
                    byteSize: 10_000 + Int64(index),
                    modifiedAt: Date(timeIntervalSince1970: Double(index)),
                    state: .present
                )
            }
            try store.catalog.upsertPhotos(batch, inLibrary: library.id)
        }
        print("[bench] insertion photos \(ms(insertStart)) ms")

        let photos = try store.catalog.photos(inLibrary: library.id)
        XCTAssertEqual(photos.count, photoCount)

        print("[bench] indexation \(vectorTarget) vecteurs valides…")
        let embedStart = CFAbsoluteTimeGetCurrent()
        for (offset, photo) in photos.prefix(vectorTarget).enumerated() {
            let vector = try SemanticTestSupport.mockValidVector(space: space, seed: UInt8(offset % 255))
            let capture = try index.beginEncoding(
                photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
            )
            _ = try index.commitValid(
                capture: capture,
                vector: vector,
                expectedVectorByteCount: space.vectorByteLength,
                currentPhoto: photo,
                isCancelled: false
            )
        }
        print("[bench] vecteurs \(ms(embedStart)) ms")

        let tokenStart = CFAbsoluteTimeGetCurrent()
        _ = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id)
        print("[bench] jeton invalidation \(ms(tokenStart)) ms")

        let buildStart = CFAbsoluteTimeGetCurrent()
        let corpus = try SemanticSearchCorpus.build(
            index: index,
            catalogInstanceID: catalogID,
            libraryID: library.id,
            vectorSpace: space
        )
        print("[bench] SemanticSearchCorpus.build \(ms(buildStart)) ms rows=\(corpus.rows)")

        let entries = photos.map { BrowseEntry(identity: $0.id, kind: .single, memberIDs: [$0.id]) }
        let query = try unitQueryVector(space: space)
        let photosByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let context = SemanticTestSupport.serveContext(space: space, visibleLibraryIDs: [library.id])

        let rankStart = CFAbsoluteTimeGetCurrent()
        _ = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        print("[bench] ContentRanking.rank \(entries.count) entrées \(ms(rankStart)) ms")

        let browseStart = CFAbsoluteTimeGetCurrent()
        var ordered = photos
        _ = BrowsePublication.entries(orderedPhotos: ordered, pairs: [])
        print("[bench] BrowsePublication.entries (snapshot) \(ms(browseStart)) ms")

        let legacyStart = CFAbsoluteTimeGetCurrent()
        for _ in 0..<3 {
            _ = try SemanticSearchCorpus.build(
                index: index,
                catalogInstanceID: catalogID,
                libraryID: library.id,
                vectorSpace: space
            )
        }
        print("[bench] legacy 3x corpus build (hypothèse H3) \(ms(legacyStart)) ms")
    }

    private func ms(_ start: CFAbsoluteTime) -> String {
        String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - start) * 1000)
    }

    private func unitQueryVector(space: SemanticVectorSpace) throws -> [Float] {
        let values = (0..<space.dimension).map { Float($0 % 17) * 0.01 + 0.01 }
        let norm = sqrt(values.reduce(0) { $0 + $1 * $1 })
        return values.map { $0 / norm }
    }
}