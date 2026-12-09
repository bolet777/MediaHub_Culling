import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticCoexistenceTests: XCTestCase {
    func testDiscoveryProgressesWhileSemanticEncodeBlocked() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        let store = try TestCatalog()
        defer { store.remove() }
        let disk = try store.addOnDiskLibrary(photoCount: 4)
        let library = disk.library
        let photos = try store.catalog.photos(inLibrary: library.id)
        let barrier = FirstEncodeBarrierSemanticImageEncoder()
        defer { barrier.releaseBarrier() }

        let firstEncoding = expectation(description: "first encoding started")
        firstEncoding.assertForOverFulfill = false
        let discoveryStarted = expectation(description: "discovery progress")
        discoveryStarted.assertForOverFulfill = false

        let encodeTask = Task {
            _ = await SemanticIndexer().run(
                catalog: store.catalog,
                library: library,
                libraryRoot: disk.root,
                vectorSpace: .testMockV1,
                encoder: barrier,
                assetIDs: photos.map(\.id),
                publish: { status in
                    if case .encoding = status.phase { firstEncoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }

        await fulfillment(of: [firstEncoding], timeout: 5)

        let discoverTask = Task {
            _ = await LibraryDiscovery(catalog: store.catalog).run(
                library: library,
                root: disk.root
            ) { found in
                if found > 0 { discoveryStarted.fulfill() }
            }
        }

        await fulfillment(of: [discoveryStarted], timeout: 5)
        barrier.releaseBarrier()
        _ = await encodeTask.value
        _ = await discoverTask.value
    }
}