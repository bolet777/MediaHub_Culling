import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticIndexerCancellationAttemptsTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func setUp() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(1)
    }

    override func tearDown() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_setWaiterEnqueued(nil)
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        store?.remove()
        store = nil
    }

    private func openProbe(space: SemanticVectorSpace) throws -> SemanticIndex {
        try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
    }

    private func assertRow(
        index: SemanticIndex,
        assetID: Int64,
        space: SemanticVectorSpace,
        state: SemanticEmbeddingState,
        attemptCount: Int
    ) throws {
        let row = try XCTUnwrap(try index.storedEmbedding(assetID: assetID, vectorSpaceID: space.id))
        XCTAssertEqual(row.state, state)
        XCTAssertEqual(row.attemptCount, attemptCount)
    }

    private func cancelCurrentTaskOnEncodingPhase(
        assetID: Int64
    ) -> @Sendable (SemanticIndexingStatus) -> Void {
        { status in
            guard case .encoding(let id, _, _) = status.phase, id == assetID else { return }
            withUnsafeCurrentTask { $0?.cancel() }
        }
    }

    func testCancelImmediatelyAfterBeginEncodingRevertsWithoutEncode() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 1)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let tracker = EncodeInvocationTracker()
        let encoder = TrackingSemanticImageEncoder(space: space, tracker: tracker)
        let assetID = photos[0].id

        let outcome = await Task {
            await SemanticIndexer().run(
                catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
                vectorSpace: space, encoder: encoder, assetIDs: [assetID],
                publish: cancelCurrentTaskOnEncodingPhase(assetID: assetID),
                progress: { _, _ in }
            )
        }.value
        XCTAssertEqual(outcome, .cancelled(encoded: 0, skipped: 0))
        XCTAssertEqual(tracker.encodeCallCount, 0)

        let probe = try openProbe(space: space)
        defer { try? probe.shutDown() }
        try assertRow(index: probe, assetID: assetID, space: space, state: .pending, attemptCount: 0)
    }

    func testCancelWhileWaitingForEncodingSlotRevertsWithoutIncrement() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 2)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let holderPhoto = photos[0]
        let waiterPhoto = photos[1]

        let probe = try openProbe(space: space)
        defer { try? probe.shutDown() }

        let holder = SignallingBarrierSemanticImageEncoder(space: space)
        defer { holder.releaseBarrier() }

        let holderEntered = expectation(description: "holder encode")
        holder.onEncodeEntered { holderEntered.fulfill() }

        let holderTask = Task {
            await SemanticIndexer().run(
                catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
                vectorSpace: space, encoder: holder, assetIDs: [holderPhoto.id],
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [holderEntered], timeout: 3)

        let waiterQueued = expectation(description: "waiter queued on limiter")
        await SemanticHeavyEncodingLimiter.shared.testing_setWaiterEnqueued {
            waiterQueued.fulfill()
        }

        let waiterTask = Task {
            await SemanticIndexer().run(
                catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
                vectorSpace: space, encoder: DeterministicSemanticImageEncoder(space: space),
                assetIDs: [waiterPhoto.id],
                progress: { _, _ in }
            )
        }

        await fulfillment(of: [waiterQueued], timeout: 3)
        waiterTask.cancel()
        let waiterOutcome = await waiterTask.value
        XCTAssertEqual(waiterOutcome, .cancelled(encoded: 0, skipped: 0))

        try assertRow(index: probe, assetID: waiterPhoto.id, space: space, state: .pending, attemptCount: 0)
        try assertRow(index: probe, assetID: holderPhoto.id, space: space, state: .inProgress, attemptCount: 0)

        holder.releaseBarrier()
        let holderOutcome = await holderTask.value
        guard case .completed(encoded: 1, skipped: 0) = holderOutcome else {
            return XCTFail("expected holder completion, got \(holderOutcome)")
        }
    }

    func testCancellationErrorRevertsWithoutIncrement() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 1)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let assetID = photos[0].id

        let outcome = await SemanticIndexer().run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: CancellingSemanticImageEncoder(space: space),
            assetIDs: [assetID], progress: { _, _ in }
        )
        XCTAssertEqual(outcome, .cancelled(encoded: 0, skipped: 0))

        let probe = try openProbe(space: space)
        defer { try? probe.shutDown() }
        try assertRow(index: probe, assetID: assetID, space: space, state: .pending, attemptCount: 0)
    }

    func testThreeCancellationsThenSuccessPreservesAttemptCount() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 1)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let assetID = photos[0].id

        for _ in 0..<3 {
            let outcome = await Task {
                await SemanticIndexer().run(
                    catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
                    vectorSpace: space,
                    encoder: DeterministicSemanticImageEncoder(space: space),
                    assetIDs: [assetID],
                    publish: cancelCurrentTaskOnEncodingPhase(assetID: assetID),
                    progress: { _, _ in }
                )
            }.value
            XCTAssertEqual(outcome, .cancelled(encoded: 0, skipped: 0))
            let probe = try openProbe(space: space)
            defer { try? probe.shutDown() }
            try assertRow(index: probe, assetID: assetID, space: space, state: .pending, attemptCount: 0)
        }

        let success = await SemanticIndexer().run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: DeterministicSemanticImageEncoder(space: space),
            assetIDs: [assetID], progress: { _, _ in }
        )
        guard case .completed(encoded: 1, skipped: 0) = success else {
            return XCTFail("expected success, got \(success)")
        }
        let probe = try openProbe(space: space)
        defer { try? probe.shutDown() }
        let row = try XCTUnwrap(try probe.storedEmbedding(assetID: assetID, vectorSpaceID: space.id))
        XCTAssertNotNil(row.vector)
        XCTAssertEqual(row.attemptCount, 0)
    }
}