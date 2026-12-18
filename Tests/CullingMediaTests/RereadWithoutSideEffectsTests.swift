import CullingCore
@testable import CullingMedia
@testable import CullingTestSupport
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Slice 080, CT-4 : relire un fichier **inchangé** par la passe de lecture ne change rien d'autre que les
/// instants de lecture. Le seul déclencheur d'une telle relecture aujourd'hui est la règle « une fois » des
/// personnes (slice 006) : la slice 080 en ajoutera un second (photo sans date) par le même chemin.
/// Fixtures synthétiques seulement ; ne prouve rien sur les fichiers réels.
final class RereadWithoutSideEffectsTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-reread")
        store = try TestCatalog()
        _ = try PeopleLibraryFixtures.populate(folder)
        _ = try KeywordFixtures.write(
            try KeywordFixtures.jpeg(xmp: XMPFields(
                dcSubject: ["Plage"], hierarchicalSubject: ["Lieux|Plage"], extra: "<xmp:Rating>2</xmp:Rating>"
            )),
            to: "2024/03/note-et-mots-cles.jpg", in: folder
        )
        // Slice 085, CT-4 : une photo datée et géolocalisée, pour que la comparaison porte sur une vraie ligne
        // `src_capture` (et, après la 085, `src_location`), pas seulement sur des photos sans date.
        _ = try KeywordFixtures.write(try Self.datedAndLocatedJPEG(), to: "2024/03/date-et-gps.jpg", in: folder)
        library = try LibraryAccess(catalog: catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    private static func datedAndLocatedJPEG() throws -> Data {
        let image = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: 0.4)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw NSError(domain: "RereadWithoutSideEffectsTests", code: 1)
        }
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:03:17 23:41:05"],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 48.858374, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 2.294481, kCGImagePropertyGPSLongitudeRef: "E",
            ],
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "RereadWithoutSideEffectsTests", code: 2) }
        return data as Data
    }

    private func discover() async {
        _ = await LibraryDiscovery(catalog: catalog).run(library: library, root: folder.root) { _ in }
    }

    @discardableResult
    private func index() async -> KeywordIndexOutcome {
        await KeywordIndexer(catalog: catalog)
            .run(library: library, root: folder.root, retryUnreadable: false, progress: { _, _ in })
    }

    private func photo(_ path: String) throws -> Photo {
        try XCTUnwrap(try catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path)
    }

    /// Colonnes d'instant qu'une lecture réécrit par construction, et rien d'autre :
    /// - `read_at` des tables `src_` : instant de la lecture ;
    /// - `cull_rating_sync.updated_at` : constat du 2026-12-16, chaque lecture d'une note réécrit la ligne d'accord
    ///   avec l'instant de lecture, même quand rien n'a changé. Aucun code ne relit cette colonne pour décider.
    private static func isReadInstant(table: String, column: String) -> Bool {
        (table.hasPrefix("src_") && column == "read_at") || (table == "cull_rating_sync" && column == "updated_at")
    }

    /// Toutes les lignes de toutes les tables `src_` et `cull_`, triées, sans les colonnes de `isReadInstant`.
    private func snapshot() throws -> [String: [[String]]] {
        var tables: [String: [[String]]] = [:]
        let names = try store.rawQuery("""
            SELECT name FROM sqlite_master WHERE type = 'table' AND (name LIKE 'src\\_%' ESCAPE '\\' OR name LIKE 'cull\\_%' ESCAPE '\\')
            """).map { $0[0] }
        XCTAssertTrue(names.contains("src_meta") && names.contains("cull_rating"), "\(names)")
        for name in names {
            let columns = try store.rawQuery("SELECT name FROM pragma_table_info('\(name)')").map { $0[0] }
                .filter { !Self.isReadInstant(table: name, column: $0) }
            let list = columns.map { "\"\($0)\"" }.joined(separator: ", ")
            let order = (1 ... columns.count).map(String.init).joined(separator: ", ")
            tables[name] = try store.rawQuery("SELECT \(list) FROM \(name) ORDER BY \(order)")
        }
        return tables
    }

    func testCT4_ARereadOfUnchangedFilesChangesNothingButReadInstants() async throws {
        await discover()
        let first = await index()
        guard case .completed = first else { return XCTFail("\(first)") }

        // État de tri à préserver : une décision et une note locale en attente (3 ★ ; le fichier dit 2 ★).
        let rated = try photo("2024/03/note-et-mots-cles.jpg")
        try catalog.setDecision(.keep, forPhoto: rated.id)
        try catalog.setRating(PhotoRating(3), forPhoto: rated.id)
        try catalog.reconcileCurrentRating(forPhoto: rated.id)
        XCTAssertEqual(try catalog.ratingSync(forPhoto: rated.id)?.relation, .needsWrite)
        let located = try photo("2024/03/date-et-gps.jpg")
        XCTAssertEqual(try catalog.captureRead(forPhoto: located.id), .dated(try XCTUnwrap(CaptureDay(year: 2024, month: 3, day: 17)), .original))

        let files = try folder.snapshot()
        let before = try snapshot()
        let photoCount = try catalog.photos(inLibrary: library.id).count

        // Déclencheur existant : personnes « jamais lues » → chaque photo est relue une fois, fichier inchangé.
        try store.rawExecute("DELETE FROM src_person; DELETE FROM src_person_read;")
        let reread = await index()
        guard case let .completed(read, _, notReread) = reread else { return XCTFail("\(reread)") }
        XCTAssertEqual(read, photoCount, "toutes les photos sont relues")
        XCTAssertEqual(notReread, 0)

        let after = try snapshot()
        XCTAssertEqual(Set(after.keys), Set(before.keys))
        for name in before.keys.sorted() {
            XCTAssertEqual(after[name], before[name], "table \(name) changée par une relecture de fichiers inchangés")
        }
        XCTAssertEqual(try catalog.rating(forPhoto: rated.id), PhotoRating(3), "règle 072 : la note locale en attente reste")
        XCTAssertEqual(try catalog.ratingSync(forPhoto: rated.id)?.relation, .needsWrite)
        XCTAssertEqual(try folder.snapshot(), files, "la lecture n'écrit rien dans le dossier")
    }
}
