import CullingTestSupport
import XCTest
@testable import CullingCore

/// Les quatre tables `src_` des mots-clés (slice 003) : migration, écriture d'une
/// photo, liste, filtre, relecture, et ce qui ne doit jamais bouger. Catalogue
/// temporaire, aucune photo.
final class KeywordCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(5, inLibrary: library.id)
    }

    override func tearDown() { store.remove() }

    private func raw(_ field: KeywordField, _ value: String, _ container: KeywordContainer = .image, ord: Int = 0) -> RawKeyword {
        RawKeyword(container: container, field: field, ord: ord, value: value)
    }

    private func read(
        _ keywords: [RawKeyword], status: ImageMetadataStatus = .read, sidecars: [SidecarRecord] = [], iptcNotRead: Bool = false
    ) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: status, sidecars: sidecars, keywords: keywords,
            iptcNotRead: iptcNotRead, people: PeopleExtraction())
    }

    private func okSidecar(_ name: String = "p/IMG_0000.jpg.xmp") -> SidecarRecord {
        SidecarRecord(relativePath: name, naming: .full, size: 5, mtime: 2, state: .ok)
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2") }
        return result
    }

    // MARK: - Migration

    func testMigrationAddsExactlyTheFourSourceTablesAndKeepsDecisionsUntouched() throws {
        let tables = try SQLiteInspector.tableNames(at: store.catalog.databaseURL)
            .filter { !$0.hasPrefix("sqlite_") && $0 != "grdb_migrations" }.sorted()
        XCTAssertEqual(tables, ["ai_technical", "cull_capture_pair", "cull_catalog_meta", "cull_collection", "cull_decision", "cull_file_write", "cull_keyword", "cull_keyword_file", "cull_member", "cull_pick_sync", "cull_rating", "cull_rating_clear", "cull_rating_sync", "cull_relocation", "cull_relocation_veto", "src_asset", "src_file_obs", "src_file_rating", "src_keyword", "src_meta", "src_person", "src_person_read", "src_root", "src_sidecar", "src_tag"],
                       "les quatre tables `src_` de la slice 003, `cull_collection` (004), `cull_member` (005) et, depuis la 006, `src_person` et `src_person_read` (migration v6) ; depuis la 008, `src_file_obs`, `cull_relocation` et `cull_relocation_veto` (migration v7)")

        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try store.catalog.setDecision(.reject, forPhoto: photos[3].id, at: Date(timeIntervalSince1970: 1_700_000_200))
        let before = try dump(["cull_decision", "src_asset", "src_root"])

        // On rejoue la migration v3 : on retire ses tables et son enregistrement, on rouvre.
        try store.rawExecute("""
            DROP TABLE src_tag; DROP TABLE src_keyword; DROP TABLE src_sidecar; DROP TABLE src_meta;
            DELETE FROM grdb_migrations WHERE identifier = 'v3-src-keywords';
            """)
        _ = try store.reopen()
        XCTAssertEqual(try dump(["cull_decision", "src_asset", "src_root"]), before, "la migration ne touche aucune table existante")
        XCTAssertEqual(try SQLiteInspector.tableNames(at: store.catalog.databaseURL).filter { $0.hasPrefix("src_") }.sorted(),
                       ["src_asset", "src_file_obs", "src_file_rating", "src_keyword", "src_meta", "src_person", "src_person_read", "src_root", "src_sidecar", "src_tag"])

        // Ouverture répétée : sans effet.
        _ = try store.reopen()
        _ = try store.reopen()
        XCTAssertEqual(try dump(["cull_decision", "src_asset", "src_root"]), before)
    }

    // MARK: - Écriture d'une photo

    func testAnUnreadPhotoIsPendingNotWithoutKeywords() throws {
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: photos[0].id), .pending)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: 9_999), .pending)
    }

    func testWritingAPhotoStoresRawValuesConsolidatedTagsAndAncestors() throws {
        let value = read([
            raw(.dcSubject, "Architecture"), raw(.hierarchicalSubject, "Lieux|Architecture"),
            raw(.digiKamTagsList, "Lieux/Architecture", .sidecar), raw(.dcSubject, "Paris", .sidecar, ord: 1),
        ], sidecars: [okSidecar()])
        XCTAssertEqual(try store.catalog.writeKeywordRead(value, forPhoto: photos[0].id), .written)

        let info = try store.catalog.keywordInfo(forPhoto: photos[0].id)
        XCTAssertEqual(info.state, .withKeywords)
        XCTAssertEqual(info.keywords.map { "\($0.displayText) [\($0.sources.text)]" },
                       ["Lieux › Architecture [image et sidecar]", "Paris [sidecar]"])
        XCTAssertEqual(try store.rawQuery("SELECT source, image_status, anomalies FROM src_meta"), [["both", "read", "0"]])
        XCTAssertEqual(try store.rawQuery("SELECT container, field, ord, raw_value FROM src_keyword ORDER BY container, field, ord"),
                       [["image", "dc:subject", "0", "Architecture"], ["image", "lr:hierarchicalSubject", "0", "Lieux|Architecture"],
                        ["sidecar", "dc:subject", "1", "Paris"], ["sidecar", "digiKam:TagsList", "0", "Lieux/Architecture"]],
                       "chaque valeur est conservée telle qu'elle a été lue, avec son champ et sa source")
        let tags = try store.rawQuery("SELECT display_path, depth, assigned, in_image, in_sidecar FROM src_tag ORDER BY path_key")
        XCTAssertEqual(tags.map { $0.joined(separator: "|") }, [
            "Lieux|1|0|1|1", "Lieux\u{1F}Architecture|2|1|1|1", "Paris|1|1|0|1",
        ], "l'ancêtre « Lieux » est ajouté, non assigné, avec les sources de son descendant")
    }

    func testRewritingAPhotoReplacesEverythingItHeld() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris"), raw(.dcSubject, "Rome", ord: 1)]), forPhoto: id)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Rome")]), forPhoto: id)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).keywords.map(\.displayText), ["Rome"])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_keyword"), [["1"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_tag"), [["1"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["1"]])
    }

    func testInterruptedWriteLeavesThePhotoAsItWasNeverHalfRead() throws {
        let id = photos[0].id
        let first = read([raw(.dcSubject, "Paris")])
        try store.catalog.writeKeywordRead(first, forPhoto: id)
        let before = try dump(["src_meta", "src_sidecar", "src_keyword", "src_tag"])

        // Une interruption simulée au milieu de l'écriture : le déclencheur échoue à l'insertion de `src_tag`.
        try store.rawExecute("CREATE TRIGGER stop_tag BEFORE INSERT ON src_tag BEGIN SELECT RAISE(ABORT, 'interrompu'); END;")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Rome")], sidecars: [okSidecar()]), forPhoto: id))
        try store.rawExecute("DROP TRIGGER stop_tag")

        XCTAssertEqual(try dump(["src_meta", "src_sidecar", "src_keyword", "src_tag"]), before,
                       "la transaction est annulée en entier : ni mélange, ni photo à moitié lue")

        // Une photo jamais lue reste « à venir » après le même échec.
        try store.rawExecute("CREATE TRIGGER stop_tag BEFORE INSERT ON src_tag BEGIN SELECT RAISE(ABORT, 'interrompu'); END;")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Rome")]), forPhoto: photos[1].id))
        try store.rawExecute("DROP TRIGGER stop_tag")
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: photos[1].id), .pending)
    }

    func testIncoherentReadsAreRefusedAndAMissingPhotoWritesNothing() throws {
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris")], status: .unreadable), forPhoto: photos[0].id),
                             "des valeurs d'une image non lue")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris", .sidecar)]), forPhoto: photos[0].id),
                             "des valeurs d'un sidecar qui n'est pas retenu")
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(
            read([raw(.dcSubject, "Paris", .sidecar)], sidecars: [SidecarRecord(relativePath: "a.xmp", naming: .full, size: 1, mtime: 1, state: .unreadable)]),
            forPhoto: photos[0].id
        ))
        XCTAssertEqual(try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris")]), forPhoto: 424_242), .photoNotFound)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["0"]])
    }

    func testStatesAreStoredAndReadBack() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([], status: .unreadable), forPhoto: id)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).state, .unread)
        try store.catalog.writeKeywordRead(read([]), forPhoto: id)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).state, .noKeyword)
        XCTAssertEqual(try store.rawQuery("SELECT source FROM src_meta"), [["none"]])
        try store.catalog.writeKeywordRead(
            read([], sidecars: [SidecarRecord(relativePath: "p/IMG_0000.jpg.xmp", naming: .full, size: 1, mtime: 1, state: .unreadable)]),
            forPhoto: id
        )
        let info = try store.catalog.keywordInfo(forPhoto: id)
        XCTAssertEqual(info.state, .unread)
        XCTAssertEqual(info.notices, [.sidecarUnreadable("IMG_0000.jpg.xmp")])
    }

    func testAnomaliesAreCountedAndBlankValuesAreNotWritten() throws {
        let value = read([
            raw(.hierarchicalSubject, "Lieux||Architecture"), raw(.dcSubject, "   "), raw(.dcSubject, "Paris", ord: 1),
        ])
        try store.catalog.writeKeywordRead(value, forPhoto: photos[0].id)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: photos[0].id).anomalies, 2)
        XCTAssertEqual(try store.rawQuery("SELECT raw_value FROM src_keyword ORDER BY raw_value"), [["Lieux||Architecture"], ["Paris"]],
                       "la valeur d'espaces n'est pas écrite ; le chemin à composante vide l'est, comme lu")
    }

    // MARK: - IPTC non lu : lecture potentiellement incomplète

    func testIPTCNotReadIsStoredKeepsTheKeywordsAndIsNotAProvenance() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Architecture")], iptcNotRead: true), forPhoto: id)
        let info = try store.catalog.keywordInfo(forPhoto: id)
        XCTAssertEqual(info.state, .withKeywords)
        XCTAssertEqual(info.summary, ["Architecture [image]"], "les mots-clés lus restent, avec leur provenance, sans mention de l'IPTC")
        XCTAssertEqual(info.notices, [.iptcNotRead])
        XCTAssertTrue(info.isPotentiallyIncomplete)
        XCTAssertEqual(try store.rawQuery("SELECT iptc_unread, source FROM src_meta"), [["1", "image"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_keyword WHERE field = 'iptc:Keywords'"), [["0"]],
                       "aucune valeur IPTC inventée : rien n'est rangé qui n'ait été lu")
    }

    func testNoKeywordReadWithIPTCNotReadStaysNoKeywordButIsFlaggedIncomplete() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([], iptcNotRead: true), forPhoto: id)
        let info = try store.catalog.keywordInfo(forPhoto: id)
        XCTAssertEqual(info.state, .noKeyword)
        XCTAssertTrue(info.isPotentiallyIncomplete, "ce n'est pas un « Aucun mot-clé » sans réserve")
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: photos[1].id), .pending)
        try store.catalog.writeKeywordRead(read([]), forPhoto: photos[1].id)
        XCTAssertFalse(try store.catalog.keywordInfo(forPhoto: photos[1].id).isPotentiallyIncomplete)
    }

    func testIPTCWarningIsReplacedByTheNextReadAndIgnoredForAnUnreadImage() throws {
        let id = photos[0].id
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris")], iptcNotRead: true), forPhoto: id)
        XCTAssertTrue(try store.catalog.keywordInfo(forPhoto: id).isPotentiallyIncomplete)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris")]), forPhoto: id)
        XCTAssertFalse(try store.catalog.keywordInfo(forPhoto: id).isPotentiallyIncomplete, "l'image a changé : l'avertissement s'en va avec elle")

        try store.catalog.writeKeywordRead(read([], status: .unreadable, iptcNotRead: true), forPhoto: id)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).notices, [.imageUnreadable], "jamais d'avertissement IPTC pour une image non lue")
        XCTAssertEqual(try store.rawQuery("SELECT iptc_unread FROM src_meta"), [["0"]])
    }

    func testWarningComesWithTheSidecarKeywordsWithoutMixingTheSources() throws {
        let value = read([raw(.dcSubject, "Architecture"), raw(.dcSubject, "Paris", .sidecar)], sidecars: [okSidecar()], iptcNotRead: true)
        try store.catalog.writeKeywordRead(value, forPhoto: photos[0].id)
        let info = try store.catalog.keywordInfo(forPhoto: photos[0].id)
        XCTAssertEqual(info.summary, ["Architecture [image]", "Paris [sidecar]"])
        XCTAssertEqual(info.notices, [.iptcNotRead])
    }

    func testLibraryReadLimitsCountOnlyFlaggedPhotosOfThatLibrary() throws {
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id), .none)
        XCTAssertFalse(KeywordReadLimits.none.isPotentiallyIncomplete)

        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")], iptcNotRead: true), forPhoto: photos[0].id)
        try store.catalog.writeKeywordRead(read([], iptcNotRead: true), forPhoto: photos[1].id)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "B")]), forPhoto: photos[2].id)
        try store.catalog.writeKeywordRead(read([], status: .unreadable, iptcNotRead: true), forPhoto: photos[3].id)
        let limits = try store.catalog.keywordReadLimits(inLibrary: library.id)
        XCTAssertEqual(limits, KeywordReadLimits(photosWithIPTCNotRead: 2))
        XCTAssertTrue(limits.isPotentiallyIncomplete)

        let other = try store.addLibrary(name: "Autre")
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: other.id), .none, "la limite d'une bibliothèque n'est pas celle d'une autre")

        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")]), forPhoto: photos[0].id)
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id).photosWithIPTCNotRead, 1)
        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id), .none, "index effacé : plus de limite connue")
    }

    func testReadLimitsDoNotChangeKeywordListCountsOrFilter() throws {
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")], iptcNotRead: true), forPhoto: photos[0].id)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")]), forPhoto: photos[1].id)
        XCTAssertEqual(try store.catalog.keywords(inLibrary: library.id).map { "\($0.displayText)=\($0.photoCount)" }, ["A=2"])
        XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withKeyword: key("A")), [photos[0].id, photos[1].id])
    }

    @MainActor
    func testReadLimitsObservationPublishesOnlyOnChange() async throws {
        var received: [KeywordReadLimits] = []
        let subscription = store.catalog.observeKeywordReadLimits(inLibrary: library.id) { received.append($0) }
        defer { subscription.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [.none])
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")]), forPhoto: photos[0].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [.none], "une lecture sans limite ne republie rien")
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")], iptcNotRead: true), forPhoto: photos[0].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [.none, KeywordReadLimits(photosWithIPTCNotRead: 1)])
    }

    @MainActor
    func testFilteredPhotosObservationFollowsTheReadingAndPublishesOnlyOnChange() async throws {
        var received: [[Int64]] = []
        let subscription = store.catalog.observePhotoIDs(inLibrary: library.id, withKeyword: key("A")) { received.append($0) }
        defer { subscription.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [[]], "rien n'est encore lu")

        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")]), forPhoto: photos[1].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "B")]), forPhoto: photos[2].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [[], [photos[1].id]], "une lecture sans rapport avec le mot-clé ne republie rien")

        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "A")]), forPhoto: photos[0].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.last, [photos[0].id, photos[1].id], "dans l'ordre de la grille")
    }

    // MARK: - Ce qui ne doit jamais bouger

    func testReadingNeverTouchesPhotosOrDecisions() throws {
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try store.catalog.setDecision(.maybe, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 1_700_000_300))
        let before = try dump(["src_asset", "src_root", "cull_decision"])
        let decisions = try store.rawDecisionRows()

        for (index, photo) in photos.enumerated() {
            try store.catalog.writeKeywordRead(read([raw(.digiKamTagsList, "Lieux/Architecture"), raw(.dcSubject, "P\(index)", ord: 1)]), forPhoto: photo.id)
        }
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Autre")]), forPhoto: photos[0].id)
        try store.catalog.clearKeywordIndex(inLibrary: library.id)

        XCTAssertEqual(try dump(["src_asset", "src_root", "cull_decision"]), before, "aucune écriture dans src_asset, src_root ni cull_decision")
        XCTAssertEqual(try store.rawDecisionRows(), decisions, "décisions identiques à l'octet près, `updated_at` compris")
    }

    func testRemovingAPhotoDeletesItsKeywordsButLeavesItsDecision() throws {
        let gone = photos[0], kept = photos[1]
        try store.catalog.setDecision(.reject, forPhoto: gone.id)
        try store.catalog.writeKeywordRead(read([raw(.digiKamTagsList, "Lieux/Architecture")], sidecars: []), forPhoto: gone.id)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris")]), forPhoto: kept.id)

        try store.catalog.removePhotos(inLibrary: library.id, notIn: Set(photos.dropFirst().map(\.relativePath)))

        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: gone.id), .pending, "ses mots-clés suivent la photo")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_tag WHERE asset_id = \(gone.id)"), [["0"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_keyword WHERE asset_id = \(gone.id)"), [["0"]])
        XCTAssertEqual(try store.rawDecisionRows().map(\.photoId), [gone.id], "la décision reste, inerte")
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: kept.id).keywords.map(\.displayText), ["Paris"])

        // Un nouveau fichier au même chemin est une nouvelle photo : aucun mot-clé, aucune décision hérités.
        try store.catalog.upsertPhotos([DiscoveredPhoto(
            relativePath: gone.relativePath, fileExtension: "jpg", byteSize: 1, modifiedAt: Date(), state: .present
        )], inLibrary: library.id)
        let reborn = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == gone.relativePath })
        XCTAssertNotEqual(reborn.id, gone.id)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: reborn.id), .pending)
        XCTAssertNil(try store.catalog.decision(forPhoto: reborn.id))
    }

    // MARK: - Liste et filtre

    private func populateForList() throws {
        // 0 : Lieux › Architecture › Gothique ; 1 : Lieux › Architecture ; 2 : Architecture (racine) ;
        // 3 : Styles › Architecture ; 4 : Lieux/Architecture (plat, un seul nom).
        let paths = ["Lieux/Architecture/Gothique", "Lieux/Architecture", nil, "Styles/Architecture", nil]
        for (index, photo) in photos.enumerated() {
            var values: [RawKeyword] = []
            if let path = paths[index] { values.append(raw(.digiKamTagsList, path)) }
            if index == 2 { values.append(raw(.dcSubject, "Architecture")) }
            if index == 4 { values.append(raw(.dcSubject, "Lieux/Architecture")) }
            try store.catalog.writeKeywordRead(read(values), forPhoto: photo.id)
        }
    }

    private func key(_ components: String...) -> String { KeywordNormalization.key(of: components) }

    func testListCountsDescendantsAndDistinguishesTheThreeArchitectures() throws {
        try populateForList()
        let list = try store.catalog.keywords(inLibrary: library.id)
        let counts = Dictionary(uniqueKeysWithValues: list.map { ($0.displayText, $0.photoCount) })
        XCTAssertEqual(counts["Lieux"], 2, "sous-mots-clés comptés dans leur parent, une fois par photo")
        XCTAssertEqual(counts["Lieux › Architecture"], 2, "la photo 0 par son descendant Gothique, la photo 1 par le chemin lui-même")
        XCTAssertEqual(counts["Lieux › Architecture › Gothique"], 1)
        XCTAssertEqual(counts["Architecture"], 1, "la racine : seule la photo 2")
        XCTAssertEqual(counts["Styles › Architecture"], 1)
        XCTAssertEqual(counts["Lieux/Architecture"], 1, "mot-clé plat dont le nom contient « / » : un autre mot-clé")
        XCTAssertEqual(counts["Styles"], 1)
        XCTAssertEqual(list.count, 7)
        XCTAssertEqual(Set(list.map(\.pathKey)).count, 7)
    }

    func testListIsAlphabeticalIgnoringCaseWithParentsBeforeChildren() throws {
        try populateForList()
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "zeta"), raw(.dcSubject, "Alpha", ord: 1)]), forPhoto: photos[2].id)
        let names = try store.catalog.keywords(inLibrary: library.id).map(\.displayText)
        XCTAssertEqual(names, [
            "Alpha", "Lieux", "Lieux › Architecture", "Lieux › Architecture › Gothique", "Lieux/Architecture",
            "Styles", "Styles › Architecture", "zeta",
        ])
    }

    func testFilterFindsThePathAndItsDescendantsOnly() throws {
        try populateForList()
        func ids(_ components: String...) throws -> [Int64] {
            try store.catalog.photoIDs(inLibrary: library.id, withKeyword: KeywordNormalization.key(of: components))
        }
        XCTAssertEqual(try ids("Lieux", "Architecture"), [photos[0].id, photos[1].id])
        XCTAssertEqual(try ids("Lieux"), [photos[0].id, photos[1].id])
        XCTAssertEqual(try ids("Architecture"), [photos[2].id])
        XCTAssertEqual(try ids("Styles", "Architecture"), [photos[3].id])
        XCTAssertEqual(try ids("Lieux/Architecture"), [photos[4].id])
        XCTAssertEqual(try ids("architecture"), [photos[2].id], "casse ignorée")
        XCTAssertEqual(try ids("Inconnu"), [])
    }

    func testListSpellingIsTheMostFrequentOneInTheLibraryThenBinaryOrder() throws {
        for (index, spelling) in ["architecture", "Architecture", "architecture", "Architecture"].enumerated() {
            try store.catalog.writeKeywordRead(read([raw(.dcSubject, spelling)]), forPhoto: photos[index].id)
        }
        XCTAssertEqual(try store.catalog.keywords(inLibrary: library.id).map(\.displayText), ["Architecture"],
                       "deux contre deux : comparaison binaire, majuscule d'abord")
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "architecture")]), forPhoto: photos[1].id)
        XCTAssertEqual(try store.catalog.keywords(inLibrary: library.id).map(\.displayText), ["architecture"], "trois contre un")
    }

    func testListOfALibraryNeverContainsAnotherLibrarysKeywords() throws {
        try populateForList()
        let other = try store.addLibrary(name: "Autre")
        let otherPhotos = try store.insertPhotos(1, inLibrary: other.id)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Secret")]), forPhoto: otherPhotos[0].id)
        XCTAssertFalse(try store.catalog.keywords(inLibrary: library.id).contains { $0.displayText == "Secret" })
        XCTAssertEqual(try store.catalog.keywords(inLibrary: other.id).map(\.displayText), ["Secret"])
        XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withKeyword: key("Secret")), [])
    }

    // MARK: - Reconstruction de l'index (FR-029)

    func testClearingThenRewritingGivesTheSameRowsAndLeavesDecisions() throws {
        try populateForList()
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id)
        let list = try store.catalog.keywords(inLibrary: library.id)
        let tables = try dump(["src_meta", "src_sidecar", "src_keyword", "src_tag"].filter { $0 != "src_meta" })
        let decisions = try store.rawDecisionRows()

        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try store.catalog.keywords(inLibrary: library.id), [])
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: photos[0].id), .pending)
        XCTAssertEqual(try store.rawDecisionRows(), decisions)

        try populateForList()
        XCTAssertEqual(try store.catalog.keywords(inLibrary: library.id), list)
        XCTAssertEqual(try dump(["src_sidecar", "src_keyword", "src_tag"]), tables)
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
    }

    func testClearingOneLibraryKeepsTheOthers() throws {
        try populateForList()
        let other = try store.addLibrary(name: "Autre")
        let otherPhotos = try store.insertPhotos(1, inLibrary: other.id)
        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Garde")]), forPhoto: otherPhotos[0].id)
        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try store.catalog.keywords(inLibrary: other.id).map(\.displayText), ["Garde"])
    }

    // MARK: - Photos à lire

    private func observed(_ photo: Photo, mtime: Double = 5, role: SidecarRole = .retained, size: Int64 = 5) -> [Int64: [SidecarObservation]] {
        [photo.id: [SidecarObservation(relativePath: photo.relativePath + ".xmp", naming: .full, size: size, mtime: mtime, role: role)]]
    }

    private func need(retry: Bool = false, _ observations: [Int64: [SidecarObservation]] = [:]) throws -> Set<Int64> {
        Set(try store.catalog.photosNeedingKeywordRead(inLibrary: library.id, sidecars: observations, retryUnreadable: retry).map(\.id))
    }

    func testOnlyPhotosNeverReadOrChangedNeedReading() throws {
        let all = Set(photos.map(\.id))
        XCTAssertEqual(try need(), all, "rien n'a été lu")
        for photo in photos {
            try store.catalog.writeKeywordRead(PhotoKeywordRead(
                imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
                imageStatus: .read, sidecars: [], keywords: [], people: PeopleExtraction()), forPhoto: photo.id)
        }
        XCTAssertEqual(try need(), [], "tout est lu, rien n'a changé")

        // L'image d'une photo est modifiée : la découverte réécrit src_asset.
        try store.catalog.upsertPhotos([DiscoveredPhoto(
            relativePath: photos[2].relativePath, fileExtension: "jpg", byteSize: photos[2].byteSize + 1,
            modifiedAt: photos[2].modifiedAt, state: .present
        )], inLibrary: library.id)
        XCTAssertEqual(try need(), [photos[2].id], "une seule photo à relire")

        // Une date différente aussi.
        try store.catalog.upsertPhotos([DiscoveredPhoto(
            relativePath: photos[3].relativePath, fileExtension: "jpg", byteSize: photos[3].byteSize,
            modifiedAt: photos[3].modifiedAt.addingTimeInterval(1), state: .present
        )], inLibrary: library.id)
        XCTAssertEqual(try need(), [photos[2].id, photos[3].id])
    }

    func testAnAddedChangedOrRemovedSidecarMakesOnlyItsPhotoToBeRead() throws {
        for photo in photos {
            try store.catalog.writeKeywordRead(PhotoKeywordRead(
                imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
                imageStatus: .read, sidecars: [], keywords: [], people: PeopleExtraction()), forPhoto: photo.id)
        }
        XCTAssertEqual(try need(observed(photos[1])), [photos[1].id], "sidecar apparu")

        // Lu avec ce sidecar.
        try store.catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photos[1].byteSize, imageMTime: photos[1].modifiedAt.timeIntervalSince1970, imageStatus: .read,
            sidecars: [SidecarRecord(relativePath: photos[1].relativePath + ".xmp", naming: .full, size: 5, mtime: 5, state: .ok)],
            keywords: [], people: PeopleExtraction()), forPhoto: photos[1].id)
        XCTAssertEqual(try need(observed(photos[1])), [], "sidecar inchangé : rien à relire")
        XCTAssertEqual(try need(observed(photos[1], mtime: 6)), [photos[1].id], "sidecar modifié (date)")
        XCTAssertEqual(try need(observed(photos[1], size: 9)), [photos[1].id], "sidecar modifié (taille)")
        XCTAssertEqual(try need(), [photos[1].id], "sidecar supprimé")
        XCTAssertEqual(try need(observed(photos[1], role: .superseded)), [photos[1].id], "sidecar écarté à la place d'être retenu")
    }

    func testUnreadFilesAreRetriedOnlyWhenAskedAndUnreadableAndUnsupportedAreDistinct() throws {
        func put(_ photo: Photo, status: ImageMetadataStatus, sidecar: SidecarState? = nil) throws {
            try self.store.catalog.writeKeywordRead(PhotoKeywordRead(
                imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: status,
                sidecars: sidecar.map { [SidecarRecord(relativePath: photo.relativePath + ".xmp", naming: .full, size: 5, mtime: 5, state: $0)] } ?? [],
                keywords: [], people: PeopleExtraction()), forPhoto: photo.id)
        }
        for photo in photos { try put(photo, status: .read) }
        try put(photos[0], status: .unreadable)
        try put(photos[1], status: .unsupported)
        try put(photos[2], status: .read, sidecar: .unreadable)
        XCTAssertEqual(try need(observed(photos[2])), [], "inchangé : à l'ouverture et au relancement, pas relu")
        XCTAssertEqual(try need(retry: true, observed(photos[2])), [photos[0].id, photos[2].id],
                       "« Actualiser » retente l'image et le sidecar illisibles ; un format non pris en charge ne se retente pas")
    }

    // MARK: - Observation

    @MainActor
    func testObservationPublishesOnlyWhenTheInformationChanges() async throws {
        let id = photos[0].id
        var received: [PhotoKeywordInfo] = []
        let subscription = store.catalog.observeKeywordInfo(forPhoto: id) { received.append($0) }
        defer { subscription.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received, [.pending])

        try store.catalog.writeKeywordRead(read([raw(.dcSubject, "Paris")]), forPhoto: id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.count, 2)
        // La même information relue (date de lecture différente) ne republie rien.
        try store.catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: .read, sidecars: [],
            keywords: [raw(.dcSubject, "Paris")], people: PeopleExtraction(), readAt: Date().addingTimeInterval(60)
        ), forPhoto: id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.count, 2)
        XCTAssertEqual(received.last?.keywords.map(\.displayText), ["Paris"])
    }

    // MARK: - Lectures anciennes (story 3)

    private func timedRead(_ value: String, at instant: Date, size: Int64 = 10) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: size, imageMTime: 1_700_000_000, imageStatus: .read, sidecars: [],
            keywords: [raw(.dcSubject, value)], people: PeopleExtraction(), readAt: instant
        )
    }

    private var keywordTables: [String] { ["src_meta", "src_sidecar", "src_keyword", "src_tag"] }

    func testAnOlderReadNeverOverwritesANewerOne() throws {
        let id = photos[0].id
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try store.catalog.setDecision(.keep, forPhoto: id, at: start)
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("Récent", at: start.addingTimeInterval(10), size: 11), forPhoto: id), .written)
        let before = try dump(keywordTables)
        let decisions = try store.rawDecisionRows()

        // Une lecture commencée avant, terminée après : elle ne range rien.
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("Ancien", at: start), forPhoto: id), .stale)

        XCTAssertEqual(try dump(keywordTables), before, "aucune ligne n'a changé, pas même `src_meta`")
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).keywords.map(\.displayText), ["Récent"])
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
    }

    func testReadsArrivingInEitherOrderEndOnTheNewestOne() throws {
        let id = photos[1].id
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        // Dans l'ordre : la plus récente gagne.
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("A", at: start), forPhoto: id), .written)
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("B", at: start.addingTimeInterval(1)), forPhoto: id), .written)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).keywords.map(\.displayText), ["B"])
        // Dans le désordre : l'ancienne arrive après, rien ne change ; une troisième, plus récente, passe.
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("A", at: start), forPhoto: id), .stale)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).keywords.map(\.displayText), ["B"])
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("C", at: start.addingTimeInterval(2)), forPhoto: id), .written)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).keywords.map(\.displayText), ["C"])
    }

    func testTheSameInstantStillWritesAndOtherPhotosAreNeverRefused() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("A", at: start), forPhoto: photos[0].id), .written)
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("B", at: start), forPhoto: photos[0].id), .written, "égalité : la lecture est refaite, pas refusée")
        // Une photo plus récemment lue n'empêche pas d'écrire une autre photo, même avec un instant plus ancien.
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("C", at: start.addingTimeInterval(-100)), forPhoto: photos[1].id), .written)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: photos[1].id).keywords.map(\.displayText), ["C"])
    }

    func testAnUnreadableReadAlsoRespectsTheOrder() throws {
        // Une lecture « non lue » plus ancienne ne remplace pas non plus des mots-clés lus plus tard.
        let id = photos[2].id
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(try store.catalog.writeKeywordRead(timedRead("Lu", at: start.addingTimeInterval(5)), forPhoto: id), .written)
        let unreadable = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: .unreadable, sidecars: [], keywords: [], readAt: start
        )
        XCTAssertEqual(try store.catalog.writeKeywordRead(unreadable, forPhoto: id), .stale)
        XCTAssertEqual(try store.catalog.keywordInfo(forPhoto: id).state, .withKeywords)
    }
}
