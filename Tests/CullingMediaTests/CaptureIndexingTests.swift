import CullingCore
@testable import CullingMedia
@testable import CullingTestSupport
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Slice 080, US1 à US4 : la vraie découverte, la vraie passe de lecture, un catalogue temporaire, des fichiers
/// écrits par ImageIO. Ne prouve rien sur les fichiers d'un appareil. WebP : pas d'encodeur ImageIO, non couvert.
final class CaptureIndexingTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var catalog: Catalog { store.catalog }

    private static let fixtureCount = 11

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-capture")
        store = try TestCatalog()
        let original = kCGImagePropertyExifDateTimeOriginal, digitized = kCGImagePropertyExifDateTimeDigitized
        try write("2024/03/original.jpg", .jpeg, exif: [original: "2024:03:17 23:41:05"])
        try write("2019/08/digitized.jpg", .jpeg, exif: [digitized: "2019:08:02 10:00:00"])
        try write("both.jpg", .jpeg, exif: [original: "2024:03:17 23:41:05", digitized: "2024:03:18 08:00:00"])
        try write("plain.jpg", .jpeg)
        try write("software.jpg", .jpeg, tiff: [kCGImagePropertyTIFFDateTime: "2021:05:06 07:08:09"])
        try write("invalid.jpg", .jpeg, exif: [original: "0000:00:00 00:00:00"])
        try write("image.png", .png, exif: [original: "2022:11:12 13:14:15"])
        try write("image.tif", .tiff, exif: [original: "2022:11:12 13:14:15"])
        try write("image.heic", .heic, exif: [original: "2022:11:12 13:14:15"])
        try write("anim.gif", .gif, exif: [original: "2021:01:02 03:04:05"])
        try KeywordFixtures.write(Data("pas une image".utf8), to: "broken.jpg", in: folder)
        library = try LibraryAccess(catalog: catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    // MARK: - Outils

    private func write(
        _ path: String, _ type: UTType, exif: [CFString: Any] = [:], tiff: [CFString: Any] = [:], modified: Date? = nil
    ) throws {
        let image = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: 0.5)
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil), path)
        var properties: [CFString: Any] = [:]
        if !exif.isEmpty { properties[kCGImagePropertyExifDictionary] = exif }
        if !tiff.isEmpty { properties[kCGImagePropertyTIFFDictionary] = tiff }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination), path)
        try KeywordFixtures.write(data as Data, to: path, in: folder, modified: modified)
    }

    /// Lecteur réel, avec un rappel à chaque photo lue.
    private struct HookReader: KeywordMetadataReading {
        let onRead: @Sendable (URL) -> Void
        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult {
            MetadataReader().readImage(at: url, fileExtension: fileExtension)
        }
        func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            onRead(url)
            return MetadataReader().readImageWithPeople(at: url, fileExtension: fileExtension)
        }
    }

    private final class Reads: @unchecked Sendable {
        private let lock = NSLock()
        private var names: [String] = []
        func add(_ url: URL) -> Int { lock.lock(); defer { lock.unlock() }; names.append(url.lastPathComponent); return names.count }
        var all: [String] { lock.lock(); defer { lock.unlock() }; return names }
    }

    private func discover() async {
        _ = await LibraryDiscovery(catalog: catalog).run(library: library, root: folder.root) { _ in }
    }

    @discardableResult
    private func index(
        policy: IndexerBatchPolicy = .standard, onRead: @escaping @Sendable (URL) -> Void = { _ in }
    ) async -> KeywordIndexOutcome {
        await KeywordIndexer(catalog: catalog, reader: HookReader(onRead: onRead), policy: policy)
            .run(library: library, root: folder.root, retryUnreadable: false, progress: { _, _ in })
    }

    private func capture(_ path: String) throws -> CaptureRead? {
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path)
        return try catalog.captureRead(forPhoto: photo.id)
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> CaptureDay { CaptureDay(year: year, month: month, day: day)! }

    // MARK: - US1

    func testEveryFixtureGetsTheExpectedDate() async throws {
        await discover()
        let outcome = await index()
        guard case .completed = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(try capture("2024/03/original.jpg"), .dated(day(2024, 3, 17), .original), "23 h 41 reste le 17")
        XCTAssertEqual(try capture("2019/08/digitized.jpg"), .dated(day(2019, 8, 2), .digitized))
        XCTAssertEqual(try capture("both.jpg"), .dated(day(2024, 3, 17), .original))
        XCTAssertEqual(try capture("plain.jpg"), .undated)
        XCTAssertEqual(try capture("software.jpg"), .undated, "`TIFF DateTime` n'est pas une date de prise de vue")
        XCTAssertEqual(try capture("invalid.jpg"), .undated)
        XCTAssertEqual(try capture("image.png"), .dated(day(2022, 11, 12), .original))
        XCTAssertEqual(try capture("image.tif"), .dated(day(2022, 11, 12), .original))
        XCTAssertEqual(try capture("image.heic"), .dated(day(2022, 11, 12), .original))
        XCTAssertEqual(try capture("anim.gif"), .dated(day(2021, 1, 2), .original), "GIF : date lue, mots-clés non lus")
        XCTAssertEqual(try capture("broken.jpg"), .unreadable)
        XCTAssertEqual(
            try catalog.captureSummary(inLibrary: library.id), CaptureSummary(dated: 7, undated: 3, unreadable: 1)
        )
    }

    func testEachFileIsOpenedOnceForKeywordsPeopleRatingAndDate() async throws {
        await discover()
        let reads = Reads()
        await index { _ = reads.add($0) }
        XCTAssertEqual(reads.all.count, Self.fixtureCount)
        XCTAssertEqual(Set(reads.all).count, Self.fixtureCount)
    }

    // MARK: - US2

    func testTheBackfillReadsEveryPhotoOnceThroughTheNormalPathThenNothing() async throws {
        await discover()
        await index()
        let keywordTables = try store.rawQuery("SELECT (SELECT COUNT(*) FROM src_meta), (SELECT COUNT(*) FROM src_person_read)")
        // État d'un catalogue migré en v24 : lectures à jour, aucune date.
        try store.rawExecute("DELETE FROM src_capture")
        XCTAssertEqual(try catalog.captureSummary(inLibrary: library.id), CaptureSummary(unread: Self.fixtureCount))

        let reads = Reads()
        let backfill = await index { _ = reads.add($0) }
        guard case let .completed(read, _, _) = backfill else { return XCTFail("\(backfill)") }
        XCTAssertEqual(read, Self.fixtureCount)
        XCTAssertEqual(reads.all.count, Self.fixtureCount)
        XCTAssertEqual(try catalog.captureSummary(inLibrary: library.id), CaptureSummary(dated: 7, undated: 3, unreadable: 1))
        XCTAssertEqual(
            try store.rawQuery("SELECT (SELECT COUNT(*) FROM src_meta), (SELECT COUNT(*) FROM src_person_read)"), keywordTables
        )

        let again = Reads()
        let second = await index { _ = again.add($0) }
        XCTAssertEqual(second, .completed(read: 0, failedPhotos: 0), "undated et unreadable ne sont pas relues")
        XCTAssertEqual(again.all, [])
    }

    // MARK: - US3

    func testACancelledBackfillResumesWithOnlyThePhotosStillWithoutADate() async throws {
        await discover()
        await index()
        try store.rawExecute("DELETE FROM src_capture")

        let policy = IndexerBatchPolicy(batchSize: 2, maximumWriteDelay: 1_000_000)
        let counter = Reads()
        let task = Task { () -> KeywordIndexOutcome in
            await index(policy: policy) { url in
                if counter.add(url) == 6 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let outcome = await task.value
        guard case let .cancelled(read) = outcome else { return XCTFail("\(outcome)") }
        let stored = try catalog.captureSummary(inLibrary: library.id)
        XCTAssertEqual(stored.unread, Self.fixtureCount - read, "une date rangée pour chaque photo validée, pas plus")
        XCTAssertGreaterThan(stored.unread, 0)

        let resumed = Reads()
        let rest = await index { _ = resumed.add($0) }
        guard case let .completed(reread, _, _) = rest else { return XCTFail("\(rest)") }
        XCTAssertEqual(reread, Self.fixtureCount - read, "seules les photos sans date sont relues")
        XCTAssertEqual(resumed.all.count, Self.fixtureCount - read)
        XCTAssertEqual(try catalog.captureSummary(inLibrary: library.id).unread, 0)
    }

    // MARK: - US4

    func testAChangedFileReplacesItsDateEvenWithNoDate() async throws {
        await discover()
        await index()
        try write("2024/03/original.jpg", .jpeg, modified: Date(timeIntervalSinceNow: 120))
        try write("plain.jpg", .jpeg, exif: [kCGImagePropertyExifDateTimeOriginal: "2025:06:07 08:09:10"],
                  modified: Date(timeIntervalSinceNow: 120))
        await discover()
        let reads = Reads()
        await index { _ = reads.add($0) }
        XCTAssertEqual(Set(reads.all), ["original.jpg", "plain.jpg"])
        XCTAssertEqual(try capture("2024/03/original.jpg"), .undated)
        XCTAssertEqual(try capture("plain.jpg"), .dated(day(2025, 6, 7), .original))
    }
}
