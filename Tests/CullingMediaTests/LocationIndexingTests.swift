import CullingCore
@testable import CullingMedia
@testable import CullingTestSupport
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Slice 085, US1 à US4 : la vraie découverte, la vraie passe de lecture, un catalogue temporaire, des fichiers
/// écrits par ImageIO. Ne prouve rien sur les fichiers d'un appareil. WebP : pas d'encodeur ImageIO, non couvert.
final class LocationIndexingTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var catalog: Catalog { store.catalog }

    private static let fixtureCount = 14
    private static let expected = LocationSummary(located: 10, unlocated: 3, unreadable: 1)

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-location")
        store = try TestCatalog()
        let tour = GPSFixtures.gps(48.858374, "N", 2.294481, "E")
        let date = [kCGImagePropertyExifDateTimeOriginal: "2024:03:17 23:41:05"]
        try write("2024/03/tour.jpg", .jpeg, [kCGImagePropertyGPSDictionary: tour, kCGImagePropertyExifDictionary: date])
        try write("sud-ouest.jpg", .jpeg, [kCGImagePropertyGPSDictionary: GPSFixtures.gps(33.8688, "S", 74.006, "W")])
        try write("equateur.jpg", .jpeg, [kCGImagePropertyGPSDictionary: GPSFixtures.gps(0, "N", 2.294481, "E")])
        var void = tour
        void[kCGImagePropertyGPSStatus] = "V"
        try write("statut-v.jpg", .jpeg, [kCGImagePropertyGPSDictionary: void])
        try write("plain.jpg", .jpeg, [kCGImagePropertyExifDictionary: date])
        var zero = GPSFixtures.gps(0, "N", 0, "E")
        zero[kCGImagePropertyGPSStatus] = "V"
        try write("zero.jpg", .jpeg, [kCGImagePropertyGPSDictionary: zero])
        try write("hors-bornes.jpg", .jpeg, [kCGImagePropertyGPSDictionary: GPSFixtures.gps(123, "N", 2, "E")])
        try writeXMPOnly("xmp-seul.jpg", exif: nil)
        try writeXMPOnly("exif-et-xmp.jpg", exif: GPSFixtures.gps(10, "S", 20, "W"))
        try write("image.png", .png, [kCGImagePropertyGPSDictionary: tour])
        try write("image.tif", .tiff, [kCGImagePropertyGPSDictionary: tour])
        try write("image.heic", .heic, [kCGImagePropertyGPSDictionary: tour, kCGImagePropertyExifDictionary: date])
        try write("anim.gif", .gif, [kCGImagePropertyGPSDictionary: tour])
        try KeywordFixtures.write(Data("pas une image".utf8), to: "broken.jpg", in: folder)
        library = try LibraryAccess(catalog: catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    // MARK: - Outils

    private func write(_ path: String, _ type: UTType, _ properties: [CFString: Any], modified: Date? = nil) throws {
        try KeywordFixtures.write(try GPSFixtures.image(type, properties: properties), to: path, in: folder, modified: modified)
    }

    private func writeXMPOnly(_ path: String, exif: [CFString: Any]?) throws {
        let jpeg = try GPSFixtures.image(.jpeg, properties: exif.map { [kCGImagePropertyGPSDictionary: $0] } ?? [:])
        let data = GPSFixtures.insertingXMPPosition(into: jpeg, latitude: "48,51.5025N", longitude: "2,17.6688E")
        try KeywordFixtures.write(data, to: path, in: folder)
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
        policy: IndexerBatchPolicy = .standard, rereadAll: Bool = false, onRead: @escaping @Sendable (URL) -> Void = { _ in }
    ) async -> KeywordIndexOutcome {
        await KeywordIndexer(catalog: catalog, reader: HookReader(onRead: onRead), policy: policy)
            .run(library: library, root: folder.root, retryUnreadable: false, rereadAll: rereadAll, progress: { _, _ in })
    }

    private func location(_ path: String) throws -> LocationRead? {
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path)
        return try catalog.locationRead(forPhoto: photo.id)
    }

    private func assertLocated(
        _ path: String, _ latitude: Double, _ longitude: Double, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let position = try XCTUnwrap(try location(path)?.position, path, file: file, line: line)
        XCTAssertEqual(position.latitude, latitude, accuracy: 1e-5, path, file: file, line: line)
        XCTAssertEqual(position.longitude, longitude, accuracy: 1e-5, path, file: file, line: line)
    }

    // MARK: - US1

    func testEveryFixtureGetsTheExpectedPosition() async throws {
        await discover()
        let outcome = await index()
        guard case .completed = outcome else { return XCTFail("\(outcome)") }
        try assertLocated("2024/03/tour.jpg", 48.858374, 2.294481)
        try assertLocated("sud-ouest.jpg", -33.8688, -74.006)
        try assertLocated("equateur.jpg", 0, 2.294481)
        try assertLocated("statut-v.jpg", 48.858374, 2.294481) // Q-B : `GPSStatus = V` ne décide rien
        XCTAssertEqual(try location("plain.jpg"), .unlocated)
        XCTAssertEqual(try location("zero.jpg"), .unlocated, "0,0 : sans position (Q2)")
        XCTAssertEqual(try location("hors-bornes.jpg"), .unlocated)
        try assertLocated("xmp-seul.jpg", 48.858375, 2.29448) // XMP intégré, sans GPS EXIF (constat CT-1)
        try assertLocated("exif-et-xmp.jpg", -10, -20) // l'EXIF gagne
        for path in ["image.png", "image.tif", "image.heic", "anim.gif"] { try assertLocated(path, 48.858374, 2.294481) }
        XCTAssertEqual(try location("broken.jpg"), .unreadable)
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), Self.expected)
    }

    func testThePositionComesWithTheDateFromTheSameRead() async throws {
        await discover()
        let reads = Reads()
        await index { _ = reads.add($0) }
        XCTAssertEqual(reads.all.count, Self.fixtureCount, "une ouverture par photo pour tout ce qui est lu")
        XCTAssertEqual(Set(reads.all).count, Self.fixtureCount)
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: library.id).first { $0.relativePath == "2024/03/tour.jpg" })
        XCTAssertEqual(try catalog.captureRead(forPhoto: photo.id)?.day, CaptureDay(year: 2024, month: 3, day: 17))
    }

    // MARK: - US2

    func testTheBackfillReadsEveryPhotoOnceThroughTheNormalPathThenNothing() async throws {
        await discover()
        await index()
        let others = """
            SELECT (SELECT COUNT(*) FROM src_meta), (SELECT COUNT(*) FROM src_person_read),
                   (SELECT group_concat(asset_id || status || ifnull(capture_day, ''), ',') FROM src_capture)
            """
        let before = try store.rawQuery(others)
        // État d'un catalogue migré en v25 : lectures et dates à jour, aucune position.
        try store.rawExecute("DELETE FROM src_location")
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), LocationSummary(unread: Self.fixtureCount))

        let reads = Reads()
        let backfill = await index { _ = reads.add($0) }
        guard case let .completed(read, _, _) = backfill else { return XCTFail("\(backfill)") }
        XCTAssertEqual(read, Self.fixtureCount)
        XCTAssertEqual(reads.all.count, Self.fixtureCount)
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), Self.expected)
        XCTAssertEqual(try store.rawQuery(others), before, "lectures, personnes et dates inchangées")

        let again = Reads()
        let second = await index { _ = again.add($0) }
        XCTAssertEqual(second, .completed(read: 0, failedPhotos: 0), "unlocated et unreadable ne sont pas relues")
        XCTAssertEqual(again.all, [])

        let refresh = Reads()
        await index(rereadAll: true) { _ = refresh.add($0) }
        XCTAssertEqual(refresh.all.count, Self.fixtureCount, "« Actualiser » relit tout (084)")
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), Self.expected)
    }

    // MARK: - US3

    func testACancelledBackfillResumesWithOnlyThePhotosStillWithoutAPosition() async throws {
        await discover()
        await index()
        try store.rawExecute("DELETE FROM src_location")

        let policy = IndexerBatchPolicy(batchSize: 2, maximumWriteDelay: 1_000_000)
        let counter = Reads()
        let task = Task { () -> KeywordIndexOutcome in
            await index(policy: policy) { url in
                if counter.add(url) == 6 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let outcome = await task.value
        guard case let .cancelled(read) = outcome else { return XCTFail("\(outcome)") }
        let stored = try catalog.locationSummary(inLibrary: library.id)
        XCTAssertEqual(stored.unread, Self.fixtureCount - read, "une position rangée pour chaque photo validée, pas plus")
        XCTAssertGreaterThan(stored.unread, 0)
        XCTAssertEqual(
            try store.rawQuery("SELECT COUNT(*) FROM src_location l LEFT JOIN src_meta m ON m.asset_id = l.asset_id WHERE m.asset_id IS NULL"),
            [["0"]], "jamais de position sans sa lecture"
        )

        let resumed = Reads()
        let rest = await index { _ = resumed.add($0) }
        guard case let .completed(reread, _, _) = rest else { return XCTFail("\(rest)") }
        XCTAssertEqual(reread, Self.fixtureCount - read, "seules les photos sans position sont relues")
        XCTAssertEqual(resumed.all.count, Self.fixtureCount - read)
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), Self.expected)
    }

    // MARK: - US4

    func testAChangedFileReplacesItsPositionEvenWithNone() async throws {
        await discover()
        await index()
        let later = Date(timeIntervalSinceNow: 120)
        try write("2024/03/tour.jpg", .jpeg, [:], modified: later)
        try write("plain.jpg", .jpeg, [kCGImagePropertyGPSDictionary: GPSFixtures.gps(33.8688, "S", 151.2093, "E")], modified: later)
        await discover()
        let reads = Reads()
        await index { _ = reads.add($0) }
        XCTAssertEqual(Set(reads.all), ["tour.jpg", "plain.jpg"])
        XCTAssertEqual(try location("2024/03/tour.jpg"), .unlocated)
        try assertLocated("plain.jpg", -33.8688, 151.2093)
    }
}
