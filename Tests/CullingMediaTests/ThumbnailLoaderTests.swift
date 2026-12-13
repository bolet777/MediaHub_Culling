import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class ThumbnailLoaderTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var cache: URL!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
        cache = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("culling-thumbs-\(UUID().uuidString)")
    }

    override func tearDown() {
        library.remove()
        try? FileManager.default.removeItem(at: cache)
    }


    func testThumbnailIsReducedCachedOnDiskAndNothingIsWrittenNextToThePhotos() async throws {
        let file = try library.addImage("big.jpg", width: 1200, height: 800)
        let before = try library.snapshot()
        let loader = ThumbnailLoader(cacheDirectory: cache, maxPixel: 512)
        let req = request(file, name: "big.jpg")

        let image = await loader.load(req)
        XCTAssertEqual(image.map { max($0.width, $0.height) }, 512)
        let cachedNames = try FileManager.default.contentsOfDirectory(atPath: cache.path)
        XCTAssertEqual(cachedNames.filter { $0.hasSuffix(".jpg") }.count, 1)
        XCTAssertEqual(try library.snapshot(), before)

        // L'original a disparu. Le second chargeur partage le magasin : on lâche
        // les tampons pour forcer la lecture du fichier de cache.
        try FileManager.default.removeItem(at: file)
        let fresh = ThumbnailLoader(cacheDirectory: cache, maxPixel: 512)
        fresh.discardDecodedImages()
        let fromDisk = await fresh.load(req, allowDecoding: false)
        XCTAssertNotNil(fromDisk)
        let nothing = await fresh.load(request(file, name: "other.jpg"), allowDecoding: false)
        XCTAssertNil(nothing)
    }

    func testUnreadableFileGivesNoThumbnail() async throws {
        let file = try library.addFile("broken.jpg")
        let loader = ThumbnailLoader(cacheDirectory: cache)
        let image = await loader.load(request(file, name: "broken.jpg"))
        XCTAssertNil(image)
    }

    func testCacheKeyChangesWhenTheFileChanges() {
        let url = URL(fileURLWithPath: "/x")
        let a = ThumbnailRequest(libraryId: 1, relativePath: "a.jpg", byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 1), fileURL: url)
        let b = ThumbnailRequest(libraryId: 1, relativePath: "a.jpg", byteSize: 2, modifiedAt: Date(timeIntervalSince1970: 1), fileURL: url)
        let c = ThumbnailRequest(libraryId: 1, relativePath: "a.jpg", byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 2), fileURL: url)
        XCTAssertNotEqual(a.cacheKey(maxPixel: 512), b.cacheKey(maxPixel: 512))
        XCTAssertNotEqual(a.cacheKey(maxPixel: 512), c.cacheKey(maxPixel: 512))
    }

    func testMoreThanEightHundredThumbnailsStayWithinTheSharedByteBudget() async throws {
        try CullingMeasureTestsGate.skipUnlessFullProfileOrMeasureOptIn()
        let probeCache = temporaryCache()
        defer { try? FileManager.default.removeItem(at: probeCache) }
        let probeFile = try library.addImage("probe.jpg", width: 16, height: 12)
        let probe = ThumbnailLoader(
            cacheDirectory: probeCache, maxPixel: 16,
            budget: limits(memory: 8_000_000, disk: 1_073_741_824)
        )
        let probed = await probe.load(request(probeFile, name: "probe.jpg"))
        XCTAssertNotNil(probed)
        let oneCost = probe.accountedDecodedBytes
        XCTAssertGreaterThan(oneCost, 0)

        let budget = limits(memory: oneCost * 3, disk: 1_073_741_824)
        let first = ThumbnailLoader(cacheDirectory: cache, maxPixel: 16, budget: budget)
        let second = ThumbnailLoader(cacheDirectory: cache, maxPixel: 16)
        var requests: [ThumbnailRequest] = []
        for index in 0..<801 {
            let file = try library.addImage("n-\(index).jpg", width: 16, height: 12, shade: Double(index % 20) / 20)
            requests.append(request(file, name: "n-\(index).jpg", token: index))
        }
        for (index, item) in requests.enumerated() {
            let loader = index.isMultiple(of: 2) ? first : second
            let image = await loader.load(item)
            XCTAssertNotNil(image)
        }
        XCTAssertLessThanOrEqual(first.accountedDecodedBytes, budget.memory.limitBytes)
        XCTAssertEqual(first.accountedDecodedBytes, second.accountedDecodedBytes)
        XCTAssertLessThan(first.store.retainedImageCount, 800)
        XCTAssertGreaterThan(first.store.retainedImageCount, 0)
        XCTAssertNil(first.memoryImage(for: requests[0]))
        XCTAssertNotNil(second.memoryImage(for: requests[800]))
    }

    func testOversizedDecodedImageIsShownAndNotRetained() async throws {
        let file = try library.addImage("big.jpg", width: 80, height: 60)
        let loader = ThumbnailLoader(
            cacheDirectory: cache, maxPixel: 64,
            budget: limits(memory: 8_000_000, entry: 64, disk: 1_073_741_824)
        )
        let image = await loader.load(request(file, name: "big.jpg"))
        XCTAssertNotNil(image)
        XCTAssertNil(loader.memoryImage(for: request(file, name: "big.jpg")))
        XCTAssertEqual(loader.accountedDecodedBytes, 0)
    }

    func testSeparateDirectoriesDoNotShareTheBudget() async throws {
        let other = temporaryCache()
        defer { try? FileManager.default.removeItem(at: other) }
        let limits = limits(memory: 8_000_000, disk: 1_073_741_824)
        let left = ThumbnailLoader(cacheDirectory: cache, maxPixel: 16, budget: limits)
        let right = ThumbnailLoader(cacheDirectory: other, maxPixel: 16, budget: limits)
        let a = try library.addImage("a.jpg", width: 16, height: 12)
        let b = try library.addImage("b.jpg", width: 16, height: 12, shade: 0.2)
        let leftImage = await left.load(request(a, name: "a.jpg"))
        let rightImage = await right.load(request(b, name: "b.jpg", token: 2))
        XCTAssertNotNil(leftImage)
        XCTAssertNotNil(rightImage)
        XCTAssertNotNil(left.memoryImage(for: request(a, name: "a.jpg")))
        XCTAssertNotNil(right.memoryImage(for: request(b, name: "b.jpg", token: 2)))
    }

    func testPurgeProtectsOutsideFilesSymlinksAndInUseEntries() async throws {
        let original = try library.addImage("photo.jpg", width: 20, height: 16)
        let sidecar = try library.addFile("photo.jpg.xmp", contents: "sidecar-intact")
        let outside = cache.deletingLastPathComponent().appendingPathComponent("catalog-\(UUID().uuidString).sqlite")
        try Data("catalog-intact".utf8).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        let beforeLibrary = try library.snapshot()
        let outsideBytes = try Data(contentsOf: outside)

        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let secret = cache.deletingLastPathComponent().appendingPathComponent("secret-\(UUID().uuidString).bin")
        try Data("secret-intact".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }
        try FileManager.default.createSymbolicLink(
            at: cache.appendingPathComponent("shortcut.jpg"), withDestinationURL: secret
        )
        let linkedKey = String(format: "%064x", 9)
        try FileManager.default.createSymbolicLink(
            at: cache.appendingPathComponent(linkedKey + ".jpg"), withDestinationURL: secret
        )
        try Data(repeating: 7, count: 5_000).write(to: cache.appendingPathComponent("notes.txt"))

        let loader = ThumbnailLoader(cacheDirectory: cache, budget: limits(memory: 8_000_000, disk: 1_000))
        await loader.finishMaintenance()
        XCTAssertEqual(try Data(contentsOf: secret), Data("secret-intact".utf8))
        XCTAssertEqual(try Data(contentsOf: outside), outsideBytes)
        XCTAssertEqual(try library.snapshot(), beforeLibrary)
        XCTAssertEqual(try Data(contentsOf: sidecar), Data("sidecar-intact".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.appendingPathComponent("notes.txt").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.appendingPathComponent("shortcut.jpg").path))
        XCTAssertEqual(loader.store.observedPurgeOutcome, .blockedByForeign)
        let shown = await loader.load(request(original, name: "photo.jpg"))
        XCTAssertNotNil(shown)
        XCTAssertEqual(try library.snapshot(), beforeLibrary)

        let real = temporaryCache()
        let link = temporaryCache()
        defer {
            try? FileManager.default.removeItem(at: real)
            try? FileManager.default.removeItem(at: link)
        }
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let kept = real.appendingPathComponent(String(format: "%064x", 4) + ".jpg")
        let keptBytes = Data(repeating: 3, count: 1_800)
        try keptBytes.write(to: kept)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let linked = ThumbnailLoader(cacheDirectory: link, budget: limits(memory: 8_000_000, disk: 100))
        await linked.finishMaintenance()
        XCTAssertEqual(linked.store.observedPurgeOutcome, .refused)
        XCTAssertEqual(try Data(contentsOf: kept), keptBytes)
    }

    func testFailedDeleteStopsThePassAndLoadStillReturnsTheImage() async throws {
        let file = try library.addImage("still.jpg", width: 20, height: 16)
        let loader = ThumbnailLoader(cacheDirectory: cache, budget: limits(memory: 8_000_000, disk: 100))
        await loader.finishMaintenance()
        let older = String(format: "%064x", 11)
        let newer = String(format: "%064x", 12)
        try loader.store.testingAddManaged(key: older, bytes: 400, lastUsed: Date(timeIntervalSince1970: 1))
        try loader.store.testingAddManaged(key: newer, bytes: 400, lastUsed: Date(timeIntervalSince1970: 2))
        loader.store.deleteFile = { _ in throw CocoaError(.fileWriteNoPermission) }
        loader.store.testingPurgeNow()
        XCTAssertEqual(loader.store.observedPurgeOutcome, .incomplete)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.appendingPathComponent(older + ".jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.appendingPathComponent(newer + ".jpg").path))
        let shown = await loader.load(request(file, name: "still.jpg"))
        XCTAssertNotNil(shown)
    }

    func testUnavailableLibraryIsNotWhyARecentEntryIsPurged() async throws {
        let loader = ThumbnailLoader(cacheDirectory: cache, budget: limits(memory: 8_000_000, disk: 500))
        await loader.finishMaintenance()
        let offline = ThumbnailRequest(
            libraryId: 2, relativePath: "gone.jpg", byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: 50), fileURL: URL(fileURLWithPath: "/missing")
        )
        let other = ThumbnailRequest(
            libraryId: 1, relativePath: "here.jpg", byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: 40), fileURL: URL(fileURLWithPath: "/here")
        )
        try loader.store.testingAddManaged(
            key: offline.cacheKey(maxPixel: 512), bytes: 400, lastUsed: Date(timeIntervalSince1970: 50)
        )
        try loader.store.testingAddManaged(
            key: other.cacheKey(maxPixel: 512), bytes: 400, lastUsed: Date(timeIntervalSince1970: 10)
        )
        loader.store.testingPurgeNow()
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: cache.appendingPathComponent(offline.cacheKey(maxPixel: 512) + ".jpg").path
        ))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: cache.appendingPathComponent(other.cacheKey(maxPixel: 512) + ".jpg").path
        ))
    }

    func testMissingOrUnreadableCacheIsRegeneratedWithoutTouchingTheOriginal() async throws {
        let file = try library.addImage("redo.jpg", width: 40, height: 30)
        let before = try library.snapshot()
        let loader = ThumbnailLoader(cacheDirectory: cache, maxPixel: 32)
        let req = request(file, name: "redo.jpg")
        let firstImage = await loader.load(req)
        XCTAssertNotNil(firstImage)
        let names = try FileManager.default.contentsOfDirectory(atPath: cache.path).filter { $0.hasSuffix(".jpg") }
        XCTAssertEqual(names.count, 1)
        let jpeg = cache.appendingPathComponent(names[0])
        try FileManager.default.removeItem(at: jpeg)
        loader.discardDecodedImages()
        let restored = await loader.load(req)
        XCTAssertNotNil(restored)
        XCTAssertTrue(FileManager.default.fileExists(atPath: jpeg.path))

        try Data("not a jpeg".utf8).write(to: jpeg)
        loader.discardDecodedImages()
        let repaired = await loader.load(req)
        XCTAssertNotNil(repaired)
        XCTAssertEqual(try Data(contentsOf: jpeg).prefix(2), Data([0xFF, 0xD8]))
        XCTAssertEqual(try library.snapshot(), before)

        let broken = try library.addFile("broken-source.jpg")
        let brokenBefore = try library.snapshot()
        let missing = await loader.load(request(broken, name: "broken-source.jpg", token: 9))
        XCTAssertNil(missing)
        XCTAssertEqual(try library.snapshot(), brokenBefore)
    }

    func testTwoConcurrentLoadsLeaveOneFile() async throws {
        let file = try library.addImage("same.jpg", width: 30, height: 20)
        let loader = ThumbnailLoader(cacheDirectory: cache, maxPixel: 32)
        let req = request(file, name: "same.jpg")
        async let first = loader.load(req)
        async let second = loader.load(req)
        let images = await [first, second]
        XCTAssertEqual(images.compactMap { $0 }.count, 2)
        await loader.finishMaintenance()
        let names = try FileManager.default.contentsOfDirectory(atPath: cache.path).filter { $0.hasSuffix(".jpg") }
        XCTAssertEqual(names.count, 1)
    }

    func testExistingCacheIsAdoptedOnceAndAbandonedTempsAreRemoved() async throws {
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let older = String(format: "%064x", 21)
        let newer = String(format: "%064x", 22)
        let olderURL = cache.appendingPathComponent(older + ".jpg")
        let newerURL = cache.appendingPathComponent(newer + ".jpg")
        try Data(repeating: 1, count: 400).write(to: olderURL)
        try Data(repeating: 2, count: 400).write(to: newerURL)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 10)], ofItemAtPath: olderURL.path
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 40)], ofItemAtPath: newerURL.path
        )
        try Data("leave-me".utf8).write(to: cache.appendingPathComponent("notes.txt"))
        let tempKey = String(format: "%064x", 23)
        try Data("temp".utf8).write(to: cache.appendingPathComponent(tempKey + ".jpg.writing"))

        let loader = ThumbnailLoader(cacheDirectory: cache, budget: limits(memory: 8_000_000, disk: 500))
        await loader.finishMaintenance()
        XCTAssertEqual(loader.store.observedDirectoryListCount, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: olderURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: newerURL.path))
        XCTAssertEqual(try Data(contentsOf: cache.appendingPathComponent("notes.txt")), Data("leave-me".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cache.appendingPathComponent(tempKey + ".jpg.writing").path))
        for _ in 0..<10 { _ = loader.memoryImage(for: request(newerURL, name: "x.jpg")) }
        XCTAssertEqual(loader.store.observedDirectoryListCount, 1)

        let indexed = temporaryCache()
        defer { try? FileManager.default.removeItem(at: indexed) }
        try FileManager.default.createDirectory(at: indexed, withIntermediateDirectories: true)
        let recorded = String(format: "%064x", 24) + ".jpg.writing"
        try Data("orphan".utf8).write(to: indexed.appendingPathComponent(recorded))
        let payload: [String: Any] = ["version": 1, "entries": [], "abandoned": [recorded]]
        let index = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        try index.write(to: indexed.appendingPathComponent("recency-index.json"))
        let reopened = ThumbnailLoader(cacheDirectory: indexed, budget: limits(memory: 8_000_000, disk: 50_000))
        await reopened.finishMaintenance()
        XCTAssertEqual(reopened.store.observedDirectoryListCount, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: indexed.appendingPathComponent(recorded).path))

        try Data("truncated".utf8).write(to: cache.appendingPathComponent("recency-index.json"))
        let listed = loader.store.observedDirectoryListCount
        // Le magasin actuel a déjà un index lisible : un second chargeur du même dossier le réutilise.
        // Un dossier dont l'index est illisible est relu une seule fois.
        let brokenFolder = temporaryCache()
        defer { try? FileManager.default.removeItem(at: brokenFolder) }
        try FileManager.default.createDirectory(at: brokenFolder, withIntermediateDirectories: true)
        let survivor = String(format: "%064x", 25)
        try Data(repeating: 4, count: 100).write(to: brokenFolder.appendingPathComponent(survivor + ".jpg"))
        try Data("not-json".utf8).write(to: brokenFolder.appendingPathComponent("recency-index.json"))
        let rebuilt = ThumbnailLoader(cacheDirectory: brokenFolder, budget: limits(memory: 8_000_000, disk: 50_000))
        await rebuilt.finishMaintenance()
        XCTAssertEqual(rebuilt.store.observedDirectoryListCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: brokenFolder.appendingPathComponent(survivor + ".jpg").path))
        await rebuilt.finishMaintenance()
        XCTAssertEqual(rebuilt.store.observedDirectoryListCount, 1)
        XCTAssertGreaterThanOrEqual(listed, 1)
    }

    private func limits(
        memory: Int, entry: Int = 8_388_608, disk: Int64, file: Int64 = 2_097_152, overshoot: Int64 = 16_777_216
    ) -> ThumbnailCacheBudget {
        ThumbnailCacheBudget(
            memory: .init(limitBytes: memory, singleEntryLimitBytes: entry),
            disk: .init(limitBytes: disk, singleFileLimitBytes: file, temporaryOvershootBytes: overshoot)
        )
    }

    private func temporaryCache() -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("culling-thumbs-\(UUID().uuidString)")
    }

    private func request(_ file: URL, name: String, token: Int = 0) -> ThumbnailRequest {
        ThumbnailRequest(
            libraryId: 1, relativePath: name, byteSize: Int64(10 + token),
            modifiedAt: Date(timeIntervalSince1970: 1_000 + Double(token)), fileURL: file
        )
    }
}
