import CullingTestSupport
import XCTest
@testable import CullingCore

/// Les deux tables `src_person` et `src_person_read` (slice 006) : migration, contraintes, écriture dans la
/// transaction de la photo, relecture, reconstruction. Catalogue temporaire, aucune photo.
final class PeopleCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(5, inLibrary: library.id)
    }

    override func tearDown() { store.remove() }

    private func raw(_ value: String, _ schema: PersonSchema = .mwg, _ container: KeywordContainer = .image, ord: Int = 0, region: RawRegion? = nil) -> RawPerson {
        RawPerson(container: container, schema: schema, ord: ord, value: value, isRegion: schema != .iptc, region: region)
    }

    private func okSidecar() -> SidecarRecord { SidecarRecord(relativePath: "p/IMG_0000.jpg.xmp", naming: .full, size: 5, mtime: 2, state: .ok) }

    private func read(
        _ people: [RawPerson]?, status: ImageMetadataStatus = .read, sidecars: [SidecarRecord] = [],
        regions: Bool = false, mwg: Bool = false, at date: Date = Date(timeIntervalSince1970: 1_700_000_300)
    ) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: status, sidecars: sidecars, keywords: [],
            iptcNotRead: false,
            people: people.map { PeopleExtraction(people: $0, regionsNotInterpreted: regions, mwgNamesUnsupported: mwg) },
            readAt: date)
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2, 3, 4") }
        return result
    }

    // MARK: - Migration

    func testMigrationAddsExactlyTwoTablesAndOneIndexAndLeavesTheRestUntouched() throws {
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        let before = try dump(["cull_decision", "src_asset", "src_root", "src_meta", "src_keyword", "src_tag", "src_sidecar", "cull_collection", "cull_member"])
        try store.rawExecute("""
            DROP TABLE src_person; DROP TABLE src_person_read;
            DELETE FROM grdb_migrations WHERE identifier = 'v6-src-person';
            """)
        _ = try store.reopen()
        XCTAssertEqual(try SQLiteInspector.tableNames(at: store.catalog.databaseURL).filter { $0.hasPrefix("src_person") }.sorted(), ["src_person", "src_person_read"])
        XCTAssertEqual(try store.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'src_person' AND name NOT LIKE 'sqlite_%'"), [["src_person_by_key"]])
        XCTAssertEqual(try dump(["cull_decision", "src_asset", "src_root", "src_meta", "src_keyword", "src_tag", "src_sidecar", "cull_collection", "cull_member"]), before)
        let identifiers = try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0])
        XCTAssertTrue(identifiers.contains("v6-src-person"), "la migration rejouée est de nouveau enregistrée")
        XCTAssertEqual(identifiers.last, "v9-src-root-hidden", "v9 masque une bibliothèque : l'ordre lexicographique ne met pas v10 en dernier")
        XCTAssertTrue(identifiers.contains("v10-cull-rating"))
        _ = try store.reopen()
        _ = try store.reopen()
        XCTAssertEqual(try dump(["cull_decision", "src_asset", "src_root"]), try dump(["cull_decision", "src_asset", "src_root"]))
    }

    func testNoGeometryColumnIsStored() throws {
        let personColumns = try store.rawQuery("SELECT name FROM pragma_table_info('src_person') ORDER BY cid").map(\.[0])
        XCTAssertEqual(personColumns, ["asset_id", "container", "schema", "ord", "name_key", "display_name", "region"])
        let readColumns = try store.rawQuery("SELECT name FROM pragma_table_info('src_person_read') ORDER BY cid").map(\.[0])
        XCTAssertEqual(readColumns, ["asset_id", "unnamed_faces", "invalid_regions", "regions_not_interpreted", "mwg_names_unsupported", "read_at"])
    }

    // MARK: - Contraintes

    func testSchemaConstraintsRefuseIncoherentRows() throws {
        let id = photos[0].id
        let prefix = "INSERT INTO src_person (asset_id, container, schema, ord, name_key, display_name, region) VALUES"
        try store.rawExecute("\(prefix) (\(id), 'image', 'mwg', 0, 'k', 'K', 'valid')")
        let refused = [
            "(\(id), 'image', 'mwg', 0, 'k2', 'K2', 'valid')",   // clé primaire
            "(\(id), 'autre', 'mwg', 1, 'k', 'K', 'valid')",
            "(\(id), 'image', 'xyz', 1, 'k', 'K', 'valid')",
            "(\(id), 'image', 'mwg', -1, 'k', 'K', 'valid')",
            "(\(id), 'image', 'mwg', 1, '', 'K', 'valid')",
            "(\(id), 'image', 'mwg', 1, 'k', '', 'valid')",
            "(\(id), 'image', 'mwg', 1, 'k', 'K', 'peut-être')",
            "(\(id), 'image', 'iptc', 1, 'k', 'K', 'valid')",     // PersonInImage n'a pas de zone
            "(\(id), 'image', 'mwg', 1, NULL, 'K', 'valid')",
            "(999999, 'image', 'mwg', 1, 'k', 'K', 'valid')",     // photo inexistante
        ]
        for values in refused {
            XCTAssertThrowsError(try store.rawExecute("\(prefix) \(values)"), values)
        }
        XCTAssertNoThrow(try store.rawExecute("\(prefix) (\(id), 'sidecar', 'iptc', 0, 'k', 'K', 'none')"))
        let readPrefix = "INSERT INTO src_person_read (asset_id, unnamed_faces, invalid_regions, regions_not_interpreted, mwg_names_unsupported, read_at) VALUES"
        for values in ["(\(id), -1, 0, 0, 0, 1)", "(\(id), 0, -1, 0, 0, 1)", "(\(id), 0, 0, 2, 0, 1)", "(\(id), 0, 0, 0, 2, 1)", "(\(id), 0, 0, 0, 0, NULL)", "(999999, 0, 0, 0, 0, 1)"] {
            XCTAssertThrowsError(try store.rawExecute("\(readPrefix) \(values)"), values)
        }
    }

    // MARK: - Écriture

    func testWritingStoresConsolidatedNamesAndTheReadSummary() throws {
        let id = photos[0].id
        let valid = RawRegion(anchor: .center, x: 0.5, y: 0.5, w: 0.2, h: 0.2)
        let outside = RawRegion(anchor: .center, x: 0.99, y: 0.5, w: 0.2, h: 0.2)
        let value = read([
            raw("Camille", .mwg, ord: 0, region: valid), raw("Thomas", .mwg, ord: 1, region: outside), raw("", .mwg, ord: 2),
            raw("Sophie", .iptc, ord: 0), raw("camille", .iptc, .sidecar, ord: 0),
        ], sidecars: [okSidecar()])
        XCTAssertEqual(try store.catalog.writeKeywordRead(value, forPhoto: id), .written)
        XCTAssertEqual(try store.rawQuery("SELECT container, schema, ord, name_key, display_name, region FROM src_person ORDER BY container, schema, ord"), [
            ["image", "iptc", "0", "sophie", "Sophie", "none"], ["image", "mwg", "0", "camille", "Camille", "valid"],
            ["image", "mwg", "1", "thomas", "Thomas", "invalid"], ["sidecar", "iptc", "0", "camille", "camille", "none"],
        ])
        XCTAssertEqual(try store.rawQuery("SELECT unnamed_faces, invalid_regions, regions_not_interpreted, mwg_names_unsupported FROM src_person_read"), [["1", "1", "0", "0"]])
        let info = try store.catalog.peopleInfo(forPhoto: id)
        XCTAssertEqual(info.state, .withPeople)
        XCTAssertEqual(info.people.map(\.displayName), ["Camille", "Sophie", "Thomas"])
        XCTAssertEqual(info.unnamedFaces, 1)
        XCTAssertEqual(info.invalidRegions, 1)
    }

    func testAPhotoNeverReadIsPendingNotNoPerson() throws {
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: photos[0].id), .pending)
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: 424_242), .pending)
        // Lue pour les mots-clés seulement (people == nil) : les personnes restent « à lire ».
        try store.catalog.writeKeywordRead(read(nil), forPhoto: photos[0].id)
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: photos[0].id), .pending)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_person_read"), [["0"]])
    }

    func testSummaryExistsExactlyWhenTheKeywordReadDoes() throws {
        for photo in photos.prefix(3) { try store.catalog.writeKeywordRead(read([raw("A")]), forPhoto: photo.id) }
        XCTAssertEqual(try store.rawQuery("SELECT asset_id FROM src_person_read ORDER BY asset_id"), try store.rawQuery("SELECT asset_id FROM src_meta ORDER BY asset_id"))
        try store.rawExecute("DELETE FROM src_asset WHERE id = \(photos[0].id)")
        XCTAssertEqual(try store.rawQuery("SELECT asset_id FROM src_person_read ORDER BY asset_id"), try store.rawQuery("SELECT asset_id FROM src_meta ORDER BY asset_id"))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_person WHERE asset_id = \(photos[0].id)"), [["0"]], "suppression en cascade")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_person_read WHERE asset_id = \(photos[0].id)"), [["0"]])
    }

    func testRewritingReplacesEverythingTheNamesHeld() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([raw("Camille"), raw("Thomas", ord: 1)]), forPhoto: id)
        try store.catalog.writeKeywordRead(read([raw("Thomas")], mwg: true), forPhoto: id)
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: id).people.map(\.displayName), ["Thomas"])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_person"), [["1"]])
        XCTAssertEqual(try store.rawQuery("SELECT mwg_names_unsupported FROM src_person_read"), [["1"]])
    }

    func testIncoherentPeopleAreRefusedBeforeAnyWrite() throws {
        let id = photos[0].id
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw("A")], status: .unreadable), forPhoto: id), "noms d'une image non lue")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw("A", .mwg, .sidecar)]), forPhoto: id), "noms d'un sidecar non retenu")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([RawPerson(container: .image, schema: .iptc, ord: 0, value: "A", isRegion: false, region: RawRegion(anchor: .center, x: 0, y: 0, w: 1, h: 1))]), forPhoto: id), "zone sur PersonInImage")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["0"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_person_read"), [["0"]])
    }

    func testAFailureInsideThePeopleWriteCancelsTheWholePhotoRead() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([raw("Camille")]), forPhoto: id)
        let tables = ["src_meta", "src_sidecar", "src_keyword", "src_tag", "src_person", "src_person_read"]
        let before = try dump(tables)
        try store.rawExecute("CREATE TRIGGER stop_person BEFORE INSERT ON src_person BEGIN SELECT RAISE(ABORT, 'interrompu'); END;")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw("Thomas")], sidecars: [okSidecar()]), forPhoto: id))
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw("Rome")]), forPhoto: photos[1].id))
        try store.rawExecute("DROP TRIGGER stop_person")
        XCTAssertEqual(try dump(tables), before, "ni photo à moitié lue, ni mélange entre mots-clés et personnes")
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: photos[1].id), .pending)
    }

    func testAnOlderReadNeverOverwritesANewerOneForPeopleEither() throws {
        let id = photos[0].id
        let start = Date(timeIntervalSince1970: 1_700_000_300)
        XCTAssertEqual(try store.catalog.writeKeywordRead(read([raw("Récent")], at: start.addingTimeInterval(10)), forPhoto: id), .written)
        XCTAssertEqual(try store.catalog.writeKeywordRead(read([raw("Ancien")], at: start), forPhoto: id), .stale)
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: id).people.map(\.displayName), ["Récent"])
    }

    // MARK: - Reconstruction et relecture

    func testClearingTheKeywordIndexClearsThePeopleOfThatLibraryOnly() throws {
        let other = try store.addLibrary()
        let otherPhotos = try store.insertPhotos(1, inLibrary: other.id, folder: "q")
        try store.catalog.writeKeywordRead(read([raw("Camille")]), forPhoto: photos[0].id)
        try store.catalog.writeKeywordRead(read([raw("Garde")]), forPhoto: otherPhotos[0].id)
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id)
        let decisions = try store.rawDecisionRows()
        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try store.catalog.people(inLibrary: library.id), [])
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: photos[0].id), .pending)
        XCTAssertEqual(try store.catalog.people(inLibrary: other.id).map(\.displayName), ["Garde"])
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_person_read"), [["1"]])
    }

    func testAPhotoReadWithoutPeopleNeedsReadingOnceMoreAndOnlyOnce() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read(nil), forPhoto: id)
        func needing() throws -> [Int64] { try store.catalog.photosNeedingKeywordRead(inLibrary: library.id, sidecars: [:]).map(\.id) }
        // Les autres photos n'ont jamais été lues : elles sont à lire ; celle-ci l'est pour ses personnes.
        XCTAssertTrue(try needing().contains(id))
        try store.catalog.writeKeywordRead(read([]), forPhoto: id)
        XCTAssertFalse(try needing().contains(id), "relue avec les personnes : plus rien à lire")
    }

    func testNoDecisionOrCollectionIsTouchedByReadingPeople() throws {
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        let before = try dump(["cull_decision", "cull_collection", "cull_member", "src_asset", "src_root"])
        for (index, photo) in photos.enumerated() { try store.catalog.writeKeywordRead(read([raw("P\(index)")]), forPhoto: photo.id) }
        try store.catalog.writeKeywordRead(read([raw("Autre")]), forPhoto: photos[0].id)
        XCTAssertEqual(try dump(["cull_decision", "cull_collection", "cull_member", "src_asset", "src_root"]), before)
    }

    // MARK: - Liste, filtre, limites

    private func seed() throws {
        let data: [(Int, [RawPerson])] = [
            (0, [raw("Camille"), raw("camille", .iptc, ord: 0), raw("Thomas", .mp, ord: 1)]),
            (1, [raw("CAMILLE", .mp), raw("Camille", .iptc, .image, ord: 1)]),
            (2, [raw("Camille Durand", .iptc)]),
            (3, []),
        ]
        for (index, people) in data {
            try store.catalog.writeKeywordRead(read(people, sidecars: []), forPhoto: photos[index].id)
        }
    }

    func testLibraryListCountsEachPhotoOncePerNameAndCountEqualsFilter() throws {
        try seed()
        let people = try store.catalog.people(inLibrary: library.id)
        XCTAssertEqual(people.map { "\($0.displayName) \($0.photoCount)" }, ["Camille 2", "Camille Durand 1", "Thomas 1"],
                       "la photo 0 porte « Camille » dans trois structures : elle compte une fois ; « Camille Durand » est une autre personne")
        for person in people {
            XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withPerson: person.nameKey).count, person.photoCount, person.displayName)
        }
        XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withPerson: "inconnue"), [])
    }

    func testListSpellingIsTheMostFrequentOneThenBinaryOrder() throws {
        try seed()
        // Orthographes de « camille » : « Camille » ×3 (photo 0 : MWG ; photo 1 : IPTC), « camille » ×1, « CAMILLE » ×1.
        XCTAssertEqual(try store.catalog.people(inLibrary: library.id).first?.displayName, "Camille")
    }

    func testListOfALibraryNeverContainsAnotherLibrarysPeople() throws {
        let other = try store.addLibrary()
        let otherPhotos = try store.insertPhotos(1, inLibrary: other.id, folder: "q")
        try store.catalog.writeKeywordRead(read([raw("Secrète")]), forPhoto: otherPhotos[0].id)
        XCTAssertEqual(try store.catalog.people(inLibrary: library.id), [])
        XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withPerson: "secrète"), [])
    }

    func testReadLimitsCountUnreadAndPotentiallyIncompletePhotos() throws {
        // 0 : lue sans nom ; 1 : image illisible ; 2 : MWG HEIC sans nom ; 3 : régions non interprétées avec un nom ; 4 : nom lu.
        try store.catalog.writeKeywordRead(read([]), forPhoto: photos[0].id)
        try store.catalog.writeKeywordRead(read([], status: .unreadable), forPhoto: photos[1].id)
        try store.catalog.writeKeywordRead(read([], mwg: true), forPhoto: photos[2].id)
        try store.catalog.writeKeywordRead(read([raw("Camille", .mp)], regions: true), forPhoto: photos[3].id)
        try store.catalog.writeKeywordRead(read([raw("Thomas")]), forPhoto: photos[4].id)
        XCTAssertEqual(try store.catalog.peopleReadLimits(inLibrary: library.id), PeopleReadLimits(photosUnread: 1, photosPotentiallyIncomplete: 2))
    }

    @MainActor
    func testObservationPublishesOnlyWhenTheInformationChanges() async throws {
        var received: [[String]] = []
        let subscription = store.catalog.observePeople(inLibrary: library.id) { received.append($0.map(\.displayName)) }
        defer { subscription.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [[]])
        try store.catalog.writeKeywordRead(read([raw("Camille")]), forPhoto: photos[0].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [[], ["Camille"]])
        // Même liste : pas de nouvelle publication.
        try store.catalog.writeKeywordRead(read([raw("Camille")], at: Date(timeIntervalSince1970: 1_700_000_400)), forPhoto: photos[0].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [[], ["Camille"]])
    }
}
