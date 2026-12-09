import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticPriorityAdmissionTests: XCTestCase {
    override func setUp() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(1)
    }

    override func tearDown() {
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await BackgroundWorkAdmission.shared.testing_reset()
            await SemanticHeavyEncodingLimiter.shared.testing_reset()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2)
    }

    func testSemanticIndexingYieldsWhileDiscoverySignaled() async throws {
        try await assertNoEncodeUntilAdmissionReleased {
            await BackgroundWorkAdmission.shared.discoveryBegan()
            return { await BackgroundWorkAdmission.shared.discoveryEnded() }
        }
    }

    func testSemanticIndexingYieldsWhileKeywordSignaled() async throws {
        try await assertNoEncodeUntilAdmissionReleased {
            await BackgroundWorkAdmission.shared.keywordBegan()
            return { await BackgroundWorkAdmission.shared.keywordEnded() }
        }
    }

    private func assertNoEncodeUntilAdmissionReleased(
        _ begin: () async -> () async -> Void
    ) async throws {
        let release = await begin()
        var admissionReleased = false
        defer {
            if !admissionReleased {
                Task { await release() }
            }
        }
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .testMockV1)
        let counting = CountingSemanticImageEncoder()

        let encodeTask = Task {
            await SemanticIndexer().run(
                catalog: store.catalog,
                library: library,
                libraryRoot: store.indexerRoot(for: library),
                vectorSpace: .testMockV1,
                encoder: counting,
                assetIDs: [photos[0].id],
                progress: { _, _ in }
            )
        }

        for _ in 0..<40 {
            XCTAssertEqual(counting.callCount, 0, "encode interdit tant que découverte/mots-clés signalés")
            try await Task.sleep(nanoseconds: 25_000_000)
            if counting.callCount > 0 { break }
        }
        XCTAssertEqual(counting.callCount, 0)

        await release()
        admissionReleased = true

        let deadline = Date().addingTimeInterval(5)
        while counting.callCount == 0, Date() < deadline {
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertEqual(counting.callCount, 1, "un seul encode après libération de l'admission")
        _ = await encodeTask.value
    }
}