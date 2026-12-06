import CoreGraphics
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class ThumbnailCacheBudgetTests: XCTestCase {
    func testInitialBudgetsAreTheAcceptedValues() {
        XCTAssertEqual(ThumbnailCacheBudget.initial.memory.limitBytes, 268_435_456)
        XCTAssertEqual(ThumbnailCacheBudget.initial.memory.singleEntryLimitBytes, 8_388_608)
        XCTAssertEqual(ThumbnailCacheBudget.initial.disk.limitBytes, 1_073_741_824)
        XCTAssertEqual(ThumbnailCacheBudget.initial.disk.singleFileLimitBytes, 2_097_152)
        XCTAssertEqual(ThumbnailCacheBudget.initial.disk.temporaryOvershootBytes, 16_777_216)
    }

    func testDecodedCostUsesRowStride() {
        XCTAssertEqual(ThumbnailDecodedCost.decodedBytes(bytesPerRow: 64, height: 2), 128)
        XCTAssertEqual(ThumbnailDecodedCost.decodedBytes(bytesPerRow: 0, height: 10), 0)
        XCTAssertEqual(ThumbnailDecodedCost.decodedBytes(bytesPerRow: Int.max, height: 2), Int.max)

        var storage = [UInt8](repeating: 255, count: 64 * 2)
        let context = CGContext(
            data: &storage, width: 3, height: 2, bitsPerComponent: 8, bytesPerRow: 64,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let image = context.makeImage()!
        XCTAssertGreaterThan(image.bytesPerRow * image.height, image.width * image.height * 4)
        XCTAssertEqual(
            ThumbnailDecodedCost.decodedBytes(bytesPerRow: image.bytesPerRow, height: image.height),
            image.bytesPerRow * image.height
        )
    }

    func testMemoryAdmissionDropsOldestAndRefusesAnEntryThatCannotFit() {
        let admission = ThumbnailCacheRules.admitMemory(
            cost: 80, residentBytes: 100, limitBytes: 150, singleEntryLimitBytes: 1_000,
            oldestFirst: ["old", "mid"], costs: ["old": 40, "mid": 60], pinned: []
        )
        XCTAssertTrue(admission.retain)
        XCTAssertEqual(admission.evict, ["old"])

        let tooBig = ThumbnailCacheRules.admitMemory(
            cost: 2_000, residentBytes: 100, limitBytes: 150, singleEntryLimitBytes: 1_000,
            oldestFirst: ["old"], costs: ["old": 100], pinned: []
        )
        XCTAssertFalse(tooBig.retain)
        XCTAssertEqual(tooBig.evict, [])

        let overEntry = ThumbnailCacheRules.admitMemory(
            cost: 9, residentBytes: 0, limitBytes: 100, singleEntryLimitBytes: 8,
            oldestFirst: ["keep"], costs: ["keep": 10], pinned: []
        )
        XCTAssertFalse(overEntry.retain)
        XCTAssertEqual(overEntry.evict, [])

        let pinned = ThumbnailCacheRules.admitMemory(
            cost: 50, residentBytes: 80, limitBytes: 100, singleEntryLimitBytes: 1_000,
            oldestFirst: ["pinned", "free"], costs: ["pinned": 40, "free": 40], pinned: ["pinned"]
        )
        XCTAssertTrue(pinned.retain)
        XCTAssertEqual(pinned.evict, ["free"])
    }

    func testDiskReservationAndVictimsHonorPinsAndOvershoot() {
        XCTAssertTrue(ThumbnailCacheRules.mayStartWrite(
            fileBytes: 100, managedBytes: 900, inFlightBytes: 50,
            limitBytes: 1_000, overshootBytes: 100, singleFileLimitBytes: 200
        ))
        XCTAssertFalse(ThumbnailCacheRules.mayStartWrite(
            fileBytes: 201, managedBytes: 0, inFlightBytes: 0,
            limitBytes: 1_000, overshootBytes: 100, singleFileLimitBytes: 200
        ))
        XCTAssertFalse(ThumbnailCacheRules.mayStartWrite(
            fileBytes: 100, managedBytes: 950, inFlightBytes: 100,
            limitBytes: 1_000, overshootBytes: 100, singleFileLimitBytes: 200
        ))

        let victims = ThumbnailCacheRules.diskVictims(
            keysOldestFirst: ["old", "pinned", "new"],
            byteCounts: ["old": 40, "pinned": 40, "new": 40],
            managedBytes: 120, limitBytes: 50,
            pinned: ["pinned"], inFlight: ["new"]
        )
        XCTAssertEqual(victims, ["old"])
    }

    func testPathGuardRefusesASymlinkRootAndOutsidePrefix() {
        XCTAssertEqual(
            ThumbnailCacheRules.pathDecision(
                rootIsSymbolicLink: true, rootIsLegitimate: true,
                candidateIsSymbolicLink: false, candidateIsRegularFile: true,
                resolvedCandidatePath: "/private/cache/a.jpg", resolvedRootPath: "/private/cache",
                candidateName: String(repeating: "a", count: 64) + ".jpg", recordedTempNames: []
            ),
            .refuseAll
        )
        let name = String(repeating: "ab", count: 32) + ".jpg"
        XCTAssertEqual(
            ThumbnailCacheRules.pathDecision(
                rootIsSymbolicLink: false, rootIsLegitimate: true,
                candidateIsSymbolicLink: false, candidateIsRegularFile: true,
                resolvedCandidatePath: "/tmp/cache-evil/a.jpg", resolvedRootPath: "/tmp/cache",
                candidateName: name, recordedTempNames: []
            ),
            .obstacle
        )
        XCTAssertEqual(
            ThumbnailCacheRules.pathDecision(
                rootIsSymbolicLink: false, rootIsLegitimate: true,
                candidateIsSymbolicLink: true, candidateIsRegularFile: false,
                resolvedCandidatePath: "/tmp/cache/link.jpg", resolvedRootPath: "/tmp/cache",
                candidateName: "link.jpg", recordedTempNames: []
            ),
            .obstacle
        )
        XCTAssertEqual(
            ThumbnailCacheRules.pathDecision(
                rootIsSymbolicLink: false, rootIsLegitimate: true,
                candidateIsSymbolicLink: false, candidateIsRegularFile: true,
                resolvedCandidatePath: "/tmp/cache/\(name)", resolvedRootPath: "/tmp/cache",
                candidateName: name, recordedTempNames: []
            ),
            .allow
        )
    }

    func testKnownKeyDoesNotListTheDirectoryAndFivePassesStayFlat() async throws {
        let library = try TemporaryLibrary()
        defer { library.remove() }
        let cache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: cache) }
        let budget = budget(memory: 8_000_000, disk: 50_000_000, overshoot: 1_000_000)
        let loader = ThumbnailLoader(cacheDirectory: cache, maxPixel: 32, budget: budget)
        var requests: [ThumbnailRequest] = []
        for index in 0..<5 {
            let file = try library.addImage("p-\(index).jpg", width: 24, height: 16, shade: Double(index) / 8)
            requests.append(request(file, name: "p-\(index).jpg", modified: Double(index + 1)))
        }
        for item in requests {
            let image = await loader.load(item)
            XCTAssertNotNil(image)
        }
        await loader.finishMaintenance()
        let afterWarm = loader.store.observedDirectoryListCount
        let bytesAfterFirstCycle = try jpegBytes(cache)
        for _ in 0..<20 {
            XCTAssertNotNil(loader.memoryImage(for: requests[0]))
        }
        XCTAssertEqual(loader.store.observedDirectoryListCount, afterWarm)
        loader.discardDecodedImages()
        let reread = await loader.load(requests[0], allowDecoding: false)
        XCTAssertNotNil(reread)
        XCTAssertEqual(loader.store.observedDirectoryListCount, afterWarm)
        for _ in 2...5 {
            for item in requests { _ = await loader.load(item) }
            await loader.finishMaintenance()
        }
        let bytesAfterFifth = try jpegBytes(cache)
        XCTAssertLessThanOrEqual(bytesAfterFifth - bytesAfterFirstCycle, 1_048_576)
        XCTAssertLessThanOrEqual(bytesAfterFifth, Int(budget.disk.limitBytes))
        XCTAssertFalse(loader.store.observedPurgeOnMainThread)
        XCTAssertTrue(loader.store.observedDidPurge)
    }

    func testOversizedFileIsNotKeptAndOldestUnpinnedEntryIsPurged() async throws {
        let library = try TemporaryLibrary()
        defer { library.remove() }
        let cache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: cache) }
        let tight = budget(memory: 8_000_000, disk: 100, file: 32, overshoot: 0)
        let loader = ThumbnailLoader(cacheDirectory: cache, maxPixel: 32, budget: tight)
        let file = try library.addImage("one.jpg", width: 32, height: 24)
        let image = await loader.load(request(file, name: "one.jpg"))
        XCTAssertNotNil(image)
        XCTAssertEqual(try jpegNames(cache).count, 0)

        let room = budget(memory: 8_000_000, disk: 100, overshoot: 0)
        let folder = temporaryCache()
        defer { try? FileManager.default.removeItem(at: folder) }
        let purger = ThumbnailLoader(cacheDirectory: folder, budget: room)
        await purger.finishMaintenance()
        let older = String(format: "%064x", 1)
        let newer = String(format: "%064x", 2)
        try purger.store.testingAddManaged(key: older, bytes: 400, lastUsed: Date(timeIntervalSince1970: 10))
        try purger.store.testingAddManaged(key: newer, bytes: 400, lastUsed: Date(timeIntervalSince1970: 20))
        purger.store.testingPin(older)
        purger.store.testingPurgeNow()
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(older + ".jpg").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(newer + ".jpg").path))
        purger.store.testingUnpin(older)
        purger.store.testingPurgeNow()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(older + ".jpg").path))
    }

    func testConcurrentWritersStayWithinTheTemporaryOvershoot() async throws {
        let cache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: cache) }
        let limits = budget(memory: 8_000_000, disk: 0, file: 2_000_000, overshoot: 2_500)
        let first = ThumbnailLoader(cacheDirectory: cache, budget: limits)
        let second = ThumbnailLoader(cacheDirectory: cache, budget: .initial)
        await first.finishMaintenance()
        await withTaskGroup(of: Void.self) { group in
            for index in 1...4 {
                let key = String(format: "%064x", index)
                let store = index.isMultiple(of: 2) ? second.store : first.store
                group.addTask { store.storeJPEG(key: key, data: Data(repeating: 1, count: 1_000)) }
            }
        }
        XCTAssertGreaterThan(first.store.peakReservedDiskBytes, 0)
        XCTAssertLessThanOrEqual(
            first.store.peakReservedDiskBytes,
            limits.disk.limitBytes + limits.disk.temporaryOvershootBytes
        )
        XCTAssertEqual(first.store.peakReservedDiskBytes, second.store.peakReservedDiskBytes)
        await first.finishMaintenance()
        XCTAssertLessThanOrEqual(first.store.managedDiskBytes, limits.disk.limitBytes)
    }

    func testRetainedImageUsesThePaddedRowCost() async throws {
        var storage = [UInt8](repeating: 10, count: 64 * 2)
        let context = CGContext(
            data: &storage, width: 3, height: 2, bitsPerComponent: 8, bytesPerRow: 64,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let image = LoadedImage(context.makeImage()!)
        let cache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: cache) }
        let loader = ThumbnailLoader(cacheDirectory: cache, budget: budget(memory: 1_000_000, disk: 1_000_000))
        XCTAssertTrue(loader.store.retain(key: "pad", image: image))
        XCTAssertEqual(loader.accountedDecodedBytes, image.cgImage.bytesPerRow * image.cgImage.height)
        XCTAssertNotEqual(loader.accountedDecodedBytes, image.width * image.height * 4)
    }

    private func budget(
        memory: Int, entry: Int = 8_388_608, disk: Int64, file: Int64 = 2_097_152, overshoot: Int64 = 16_777_216
    ) -> ThumbnailCacheBudget {
        ThumbnailCacheBudget(
            memory: .init(limitBytes: memory, singleEntryLimitBytes: entry),
            disk: .init(limitBytes: disk, singleFileLimitBytes: file, temporaryOvershootBytes: overshoot)
        )
    }

    private func temporaryCache() -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("culling-budget-\(UUID().uuidString)")
    }

    private func request(_ file: URL, name: String, modified: Double = 1_000) -> ThumbnailRequest {
        ThumbnailRequest(
            libraryId: 1, relativePath: name, byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: modified), fileURL: file
        )
    }

    private func jpegNames(_ cache: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: cache.path).filter { $0.hasSuffix(".jpg") }
    }

    private func jpegBytes(_ cache: URL) throws -> Int {
        try jpegNames(cache).reduce(0) { sum, name in
            sum + (try Data(contentsOf: cache.appendingPathComponent(name)).count)
        }
    }
}
