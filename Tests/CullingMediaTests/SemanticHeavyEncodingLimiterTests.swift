import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticHeavyEncodingLimiterTests: XCTestCase {
    override func setUp() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(1)
    }

    func testSecondAcquireCancelledWhileFirstHoldsSlot() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(1)
        let barrier = FirstEncodeBarrierSemanticImageEncoder()
        defer { barrier.releaseBarrier() }

        let firstStarted = expectation(description: "first encode waiting")
        firstStarted.assertForOverFulfill = false
        let secondFinished = expectation(description: "second acquire done")

        let store = try TestCatalog()
        defer { store.remove() }
        let disk = try store.addOnDiskLibrary(photoCount: 2)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)

        let firstTask = Task {
            _ = await SemanticIndexer().run(
                catalog: store.catalog,
                library: disk.library,
                libraryRoot: disk.root,
                vectorSpace: .testMockV1,
                encoder: barrier,
                assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { firstStarted.fulfill() }
                },
                progress: { _, _ in }
            )
        }

        await fulfillment(of: [firstStarted], timeout: 4)

        let secondTask = Task {
            _ = await SemanticIndexer().run(
                catalog: store.catalog,
                library: disk.library,
                libraryRoot: disk.root,
                vectorSpace: .testMockV1,
                encoder: DeterministicSemanticImageEncoder(),
                assetIDs: [photos[1].id],
                progress: { _, _ in }
            )
            secondFinished.fulfill()
        }

        try await Task.sleep(nanoseconds: 80_000_000)
        secondTask.cancel()
        await fulfillment(of: [secondFinished], timeout: 4)

        barrier.releaseBarrier()
        _ = await firstTask.value
    }
}