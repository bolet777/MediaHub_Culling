import CullingTestSupport
import XCTest
@testable import CullingCore

/// Collections intelligentes (slice 004) vues du catalogue : migration, noms, règle,
/// nombres, observation, et ce qui ne doit jamais bouger. Catalogue temporaire, aucune
/// photo réelle, aucun dossier.
final class CollectionCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(6, inLibrary: library.id)
    }

    override func tearDown() { store.remove() }

    private let architecture = ["Lieux", "Architecture"]

    private func raw(_ field: KeywordField, _ value: String, ord: Int = 0) -> RawKeyword {
        RawKeyword(container: .image, field: field, ord: ord, value: value)
    }

    private func tag(_ photo: Photo, _ values: [String]) throws {
        let keywords = values.enumerated().map { raw(.digiKamTagsList, $1, ord: $0) }
        try store.catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, sidecars: [], keywords: keywords
        ), forPhoto: photo.id)
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2") }
        return result
    }

    private func schema() throws -> [[String]] {
        try store.rawQuery("""
            SELECT name, sql FROM sqlite_master
            WHERE name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' AND name NOT LIKE '%collection%'
              AND name NOT LIKE '%member%' ORDER BY name
            """)
    }

    private func rowCount() throws -> String { try store.rawQuery("SELECT COUNT(*) FROM cull_collection")[0][0] }

    // MARK: - Migration

    func testMigrationAddsOnlyTheCollectionTableAndLeavesTheEarlierSchemaIdentical() throws {
        let tables = try SQLiteInspector.tableNames(at: store.catalog.databaseURL)
            .filter { !$0.hasPrefix("sqlite_") && $0 != "grdb_migrations" }.sorted()
        XCTAssertEqual(tables, ["ai_technical", "cull_capture_pair", "cull_catalog_meta", "cull_collection", "cull_decision", "cull_file_write", "cull_keyword", "cull_keyword_file", "cull_member", "cull_pick_sync", "cull_rating", "cull_rating_clear", "cull_rating_sync", "cull_relocation", "cull_relocation_veto", "src_asset", "src_file_obs", "src_file_rating", "src_keyword", "src_meta", "src_person", "src_person_read", "src_root", "src_sidecar", "src_tag"],
                       "la table de la 004 est cull_collection ; cull_member vient de la 005")

        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        let kept = try dump(["cull_decision", "src_asset", "src_root"])
        let before = try schema()

        // On rejoue la migration v4 : on retire sa table et son enregistrement, on rouvre.
        try store.rawExecute("DROP TABLE cull_collection; DELETE FROM grdb_migrations WHERE identifier = 'v4-cull-collection';")
        XCTAssertEqual(try schema(), before, "v1 à v3 : SQL identique")
        _ = try store.reopen()
        XCTAssertEqual(try schema(), before)
        XCTAssertEqual(try dump(["cull_decision", "src_asset", "src_root"]), kept, "la migration ne touche aucune table existante")
        XCTAssertEqual(try rowCount(), "0")

        _ = try store.reopen()
        _ = try store.reopen()
        XCTAssertEqual(try schema(), before, "ouverture répétée : sans effet")
    }

    func testMigrationKeepsCollectionsAcrossReopening() throws {
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.collections(inLibrary: library.id).map(\.name), ["Architecture"])
        XCTAssertEqual(try reopened.collections(inLibrary: library.id).first?.rule, .keyword(components: architecture))
    }

    // MARK: - Création, renommage, suppression

    func testCreateRenameAndDelete() throws {
        let created = try store.catalog.createSmartCollection(
            libraryID: library.id, name: "Architecture", components: architecture, at: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(created.name, "Architecture")
        XCTAssertEqual(created.kind, .smart)
        XCTAssertEqual(created.libraryID, library.id)
        XCTAssertEqual(created.rule, .keyword(components: architecture))
        XCTAssertEqual(created.rule, .keyword(components: architecture))
        XCTAssertEqual(created.createdAt, Date(timeIntervalSince1970: 1_700_000_000))

        let renamed = try store.catalog.renameCollection(id: created.id, to: "Bâtiments")
        XCTAssertEqual(renamed.name, "Bâtiments")
        XCTAssertEqual(renamed.rule, created.rule, "seul le nom change")
        XCTAssertEqual(renamed.createdAt, created.createdAt)
        XCTAssertEqual(try store.rawQuery("SELECT rule_version, rule_json FROM cull_collection"),
                       [["1", CollectionRule.canonicalJSON(components: architecture)]])

        try store.catalog.deleteCollection(id: created.id)
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id), [])
        XCTAssertThrowsError(try store.catalog.deleteCollection(id: created.id)) { XCTAssertEqual($0 as? CollectionError, .notFound) }
        XCTAssertThrowsError(try store.catalog.renameCollection(id: created.id, to: "X")) { XCTAssertEqual($0 as? CollectionError, .notFound) }
    }

    func testIdentifiersAreNeverReassigned() throws {
        let first = try store.catalog.createSmartCollection(libraryID: library.id, name: "A", components: ["A"])
        try store.catalog.deleteCollection(id: first.id)
        let second = try store.catalog.createSmartCollection(libraryID: library.id, name: "A", components: ["A"])
        XCTAssertGreaterThan(second.id, first.id)
    }

    // MARK: - Noms

    func testNamesAreTrimmedNormalizedAndKeepTheirCaseAndAccents() throws {
        let decomposed = "Cafe\u{301}"
        let created = try store.catalog.createSmartCollection(libraryID: library.id, name: "  \n\(decomposed) Été \t ", components: ["A"])
        XCTAssertEqual(Array(created.name.unicodeScalars.map(\.value)), [0x43, 0x61, 0x66, 0xE9, 0x20, 0xC9, 0x74, 0xE9],
                       "espaces de bord retirés, forme NFC (é = U+00E9), casse et accents conservés")
    }

    func testEmptyAndInvisibleNamesAreRefusedWithoutWritingAnything() throws {
        let invisible = ["", " ", "   ", "\t\n", "\u{00A0}", "\u{3000}\u{2003}", "\u{200B}", " \u{200B} \u{FEFF} ", "\u{0007}"]
        for name in invisible {
            XCTAssertThrowsError(try store.catalog.createSmartCollection(libraryID: library.id, name: name, components: ["A"]),
                                 "« \(name.unicodeScalars.map { String($0.value, radix: 16) }) » doit être refusé") {
                XCTAssertEqual($0 as? CollectionError, .emptyName)
            }
        }
        XCTAssertEqual(try rowCount(), "0")
        let existing = try store.catalog.createSmartCollection(libraryID: library.id, name: "Nom", components: ["A"])
        for name in invisible {
            XCTAssertThrowsError(try store.catalog.renameCollection(id: existing.id, to: name)) {
                XCTAssertEqual($0 as? CollectionError, .emptyName)
            }
        }
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id).map(\.name), ["Nom"], "l'ancien nom reste")
    }

    func testNameLengthIsOneToEightyCharacters() throws {
        let eighty = String(repeating: "é", count: 80)
        XCTAssertEqual(try store.catalog.createSmartCollection(libraryID: library.id, name: eighty, components: ["A"]).name, eighty)
        XCTAssertThrowsError(try store.catalog.createSmartCollection(libraryID: library.id, name: eighty + "x", components: ["B"])) {
            XCTAssertEqual($0 as? CollectionError, .nameTooLong)
        }
        // Les espaces de bord ne comptent pas.
        XCTAssertNoThrow(try store.catalog.createSmartCollection(libraryID: library.id, name: "  " + String(repeating: "b", count: 80) + "  ", components: ["B"]))
        XCTAssertEqual(try rowCount(), "2")
        let other = try store.catalog.createSmartCollection(libraryID: library.id, name: "court", components: ["C"])
        XCTAssertThrowsError(try store.catalog.renameCollection(id: other.id, to: String(repeating: "c", count: 81))) {
            XCTAssertEqual($0 as? CollectionError, .nameTooLong)
        }
    }

    func testADuplicateNameIsRefusedWithoutWritingAnythingCaseAndUnicodeFormIgnoredAccentsKept() throws {
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Café", components: ["A"])
        let before = try dump(["cull_collection"])
        let sequence = try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'cull_collection'")

        for duplicate in ["café", "CAFÉ", "Cafe\u{301}", "  Café  "] {
            XCTAssertThrowsError(try store.catalog.createSmartCollection(libraryID: library.id, name: duplicate, components: ["B"]), duplicate) {
                XCTAssertEqual($0 as? CollectionError, .nameTaken)
            }
        }
        XCTAssertEqual(try dump(["cull_collection"]), before, "rien n'est écrit")
        XCTAssertEqual(try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'cull_collection'"), sequence,
                       "pas même un identifiant consommé")

        // L'accent distingue deux noms.
        XCTAssertNoThrow(try store.catalog.createSmartCollection(libraryID: library.id, name: "Cafe", components: ["B"]))
        XCTAssertEqual(try rowCount(), "2")
    }

    func testTheSameNameIsAllowedInAnotherLibraryAndTwoCollectionsMayShareARule() throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        XCTAssertNoThrow(try store.catalog.createSmartCollection(libraryID: other.id, name: "architecture", components: architecture))
        XCTAssertNoThrow(try store.catalog.createSmartCollection(libraryID: library.id, name: "Bâtiments", components: architecture),
                         "deux noms, une même règle : permis")
    }

    func testRenamingKeepsOwnNameChangesOnlyItsCaseButNeverTakesAnotherName() throws {
        let first = try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        let second = try store.catalog.createSmartCollection(libraryID: library.id, name: "Paris", components: ["Paris"])
        XCTAssertEqual(try store.catalog.renameCollection(id: first.id, to: "Architecture").name, "Architecture", "même nom")
        XCTAssertEqual(try store.catalog.renameCollection(id: first.id, to: "ARCHITECTURE").name, "ARCHITECTURE", "casse de son propre nom")
        XCTAssertThrowsError(try store.catalog.renameCollection(id: second.id, to: "architecture")) {
            XCTAssertEqual($0 as? CollectionError, .nameTaken)
        }
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id).map(\.name), ["ARCHITECTURE", "Paris"], "l'ancien nom reste")
    }

    func testTwoSimultaneousCreationsOfEquivalentNamesLetExactlyOneWin() throws {
        let catalog = store.catalog
        let id = library.id
        let outcomes = Outcomes()
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            let name = index.isMultiple(of: 2) ? "Architecture" : "ARCHITECTURE"
            do {
                try catalog.createSmartCollection(libraryID: id, name: name, components: ["A"])
                outcomes.record(nil)
            } catch {
                outcomes.record(error as? CollectionError)
            }
        }
        XCTAssertEqual(outcomes.successes, 1)
        XCTAssertEqual(outcomes.failures, [CollectionError](repeating: .nameTaken, count: 11))
        XCTAssertEqual(try rowCount(), "1", "l'index unique tranche")
    }

    private final class Outcomes: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var successes = 0
        private(set) var failures: [CollectionError] = []
        func record(_ error: CollectionError?) {
            lock.lock(); defer { lock.unlock() }
            if let error { failures.append(error) } else { successes += 1 }
        }
    }

    func testTheSchemaItselfRefusesAnEquivalentNameAndAnInvalidRow() throws {
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: ["A"])
        func insert(_ values: String) throws {
            try store.rawExecute("INSERT INTO cull_collection (library_id, name, name_key, kind, rule_version, rule_json, created_at) VALUES \(values)")
        }
        XCTAssertThrowsError(try insert("(\(library.id), 'X', 'architecture', 'smart', 1, '{}', 0)"), "unicité (library_id, name_key)")
        XCTAssertThrowsError(try insert("(0, 'X', 'x', 'smart', 1, '{}', 0)"), "library_id > 0")
        XCTAssertThrowsError(try insert("(\(library.id), '', 'x', 'smart', 1, '{}', 0)"), "nom vide")
        XCTAssertThrowsError(try insert("(\(library.id), '\(String(repeating: "x", count: 81))', 'x', 'smart', 1, '{}', 0)"), "81 caractères")
        XCTAssertThrowsError(try insert("(\(library.id), 'X', 'x', 'autre', 1, '{}', 0)"), "type inconnu")
        XCTAssertThrowsError(try insert("(\(library.id), 'X', 'x', 'smart', NULL, '{}', 0)"), "intelligente sans version")
        XCTAssertThrowsError(try insert("(\(library.id), 'X', 'x', 'smart', 1, NULL, 0)"), "intelligente sans règle")
        XCTAssertNoThrow(try insert("(\(library.id), 'M', 'm', 'manual', NULL, NULL, 0)"), "`manual` est réservé à la slice suivante")
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id).map(\.name), ["Architecture"],
                       "cette slice ne liste que les collections intelligentes")
    }

    // MARK: - Règle

    func testTheRuleEncodingIsCanonicalAndRoundTrips() throws {
        let json = CollectionRule.canonicalJSON(components: architecture)
        XCTAssertEqual(json, #"{"match":"all","rules":[{"descendants":true,"field":"file.tag","op":"is","value":["Lieux","Architecture"]}],"version":1}"#)
        XCTAssertEqual(CollectionRule.parse(version: 1, json: json), .keyword(components: architecture))
        XCTAssertEqual(CollectionRule.parse(version: 1, json: json).pathKey, KeywordNormalization.key(of: architecture))

        let a = try store.catalog.createSmartCollection(libraryID: library.id, name: "Un", components: ["Lieux", "Architecture"])
        let b = try store.catalog.createSmartCollection(libraryID: library.id, name: "Deux", components: ["Lieux", "Architecture"])
        XCTAssertEqual(a.rule, b.rule)
        XCTAssertEqual(Set(try store.rawQuery("SELECT rule_json FROM cull_collection").map { $0[0] }).count, 1, "même règle, même JSON")

        // Caractères spéciaux : guillemets, barre oblique, Unicode.
        let odd = ["A \"B\"", "C/D", "Été ☃"]
        XCTAssertEqual(CollectionRule.parse(version: 1, json: CollectionRule.canonicalJSON(components: odd)), .keyword(components: odd))
    }

    func testARuleIsRecognizedOnlyInItsExactVersion1Form() {
        let good = #"{"version":1,"match":"all","rules":[{"field":"file.tag","op":"is","value":["Lieux","Architecture"],"descendants":true}]}"#
        XCTAssertEqual(CollectionRule.parse(version: 1, json: good), .keyword(components: architecture), "l'ordre des clés ne compte pas")

        let cases: [(String, Int, String)] = [
            ("version 2 de la colonne", 2, good),
            ("version 2 du JSON", 1, good.replacingOccurrences(of: #""version":1"#, with: #""version":2"#)),
            ("version booléenne", 1, good.replacingOccurrences(of: #""version":1"#, with: #""version":true"#)),
            ("match any", 1, good.replacingOccurrences(of: #""all""#, with: #""any""#)),
            ("autre champ", 1, good.replacingOccurrences(of: "file.tag", with: "ai.tag")),
            ("champ digikam", 1, good.replacingOccurrences(of: "file.tag", with: "digikam.tag")),
            ("autre opérateur", 1, good.replacingOccurrences(of: #""is""#, with: #""contains""#)),
            ("descendants faux", 1, good.replacingOccurrences(of: #""descendants":true"#, with: #""descendants":false"#)),
            ("descendants numérique", 1, good.replacingOccurrences(of: #""descendants":true"#, with: #""descendants":1"#)),
            ("descendants absent", 1, good.replacingOccurrences(of: #","descendants":true"#, with: "")),
            ("clé en plus", 1, good.replacingOccurrences(of: #""descendants":true"#, with: #""descendants":true,"negate":true"#)),
            ("clé racine en plus", 1, good.replacingOccurrences(of: #""version":1"#, with: #""version":1,"sort":"name""#)),
            ("plusieurs règles", 1, good.replacingOccurrences(of: "}]}", with: "},{\"field\":\"file.tag\",\"op\":\"is\",\"value\":[\"A\"],\"descendants\":true}]}")),
            ("aucune règle", 1, #"{"version":1,"match":"all","rules":[]}"#),
            ("valeur vide", 1, good.replacingOccurrences(of: #"["Lieux","Architecture"]"#, with: "[]")),
            ("composante vide", 1, good.replacingOccurrences(of: #""Architecture""#, with: #""""#)),
            ("composante d'espaces", 1, good.replacingOccurrences(of: #""Architecture""#, with: #""  ""#)),
            ("composante non texte", 1, good.replacingOccurrences(of: #""Architecture""#, with: "3")),
            ("valeur texte", 1, good.replacingOccurrences(of: #"["Lieux","Architecture"]"#, with: #""Lieux""#)),
            ("JSON illisible", 1, "{pas du json"),
            ("texte vide", 1, ""),
            ("tableau", 1, "[]"),
        ]
        for (label, version, json) in cases {
            XCTAssertEqual(CollectionRule.parse(version: version, json: json), .unrecognized, label)
        }
    }

    func testAnUnrecognizedRuleIsKeptByteForByteRenamedAndDeletedButNeverEvaluated() throws {
        try tag(photos[0], ["Lieux/Architecture"])
        let text = #"{"version":2,"anything":["Lieux","Architecture"]}"#
        try store.rawExecute("""
            INSERT INTO cull_collection (library_id, name, name_key, kind, rule_version, rule_json, created_at)
            VALUES (\(library.id), 'Future', 'future', 'smart', 2, '\(text)', 5)
            """)
        let id = try XCTUnwrap(store.catalog.collections(inLibrary: library.id).first).id

        let summaries = try store.catalog.collectionSummaries(inLibrary: library.id)
        XCTAssertEqual(summaries.map(\.photoCount), [nil], "jamais évaluée : pas de nombre")
        XCTAssertEqual(summaries.first?.collection.rule, .unrecognized)
        XCTAssertEqual(summaries.first?.collection.rule, .unrecognized)
        XCTAssertNil(summaries.first?.collection.rule.pathKey)

        let rule = "SELECT rule_version, rule_json, created_at FROM cull_collection"
        let before = try store.rawQuery(rule)
        XCTAssertEqual(before, [["2", text, "5.0"]])
        try store.catalog.renameCollection(id: id, to: "Renommée")
        XCTAssertEqual(try store.rawQuery(rule), before, "renommer ne réécrit pas la règle")
        _ = try store.reopen()
        XCTAssertEqual(try store.rawQuery(rule), before, "ni la réouverture")
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id).map(\.name), ["Renommée"])
        try store.catalog.deleteCollection(id: id)
        XCTAssertEqual(try rowCount(), "0")
    }

    func testACollectionWithoutAUsableKeywordIsNeverCreated() throws {
        for components in [[], [""], ["  "], ["Lieux", ""]] {
            XCTAssertThrowsError(try store.catalog.createSmartCollection(libraryID: library.id, name: "X", components: components), "\(components)") {
                XCTAssertEqual($0 as? CollectionError, .emptyRule)
            }
        }
        XCTAssertEqual(try rowCount(), "0")
    }

    // MARK: - Liste

    func testTheListIsPerLibrarySortedByNameIgnoringCase() throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        for name in ["paris", "Bordeaux", "architecture", "Été", "Zèbre", "Dijon"] {
            try store.catalog.createSmartCollection(libraryID: library.id, name: name, components: [name])
        }
        try store.catalog.createSmartCollection(libraryID: other.id, name: "Autre seulement", components: ["A"])
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id).map(\.name),
                       ["architecture", "Bordeaux", "Dijon", "Été", "paris", "Zèbre"])
        XCTAssertEqual(try store.catalog.collections(inLibrary: other.id).map(\.name), ["Autre seulement"])
        XCTAssertEqual(try store.catalog.collections(inLibrary: 99_999), [])
    }

    func testACollectionMayBelongToALibraryWithoutARowBecauseTheTableHasNoForeignKey() throws {
        // Sans clé étrangère : insérer pour une bibliothèque inconnue est accepté (V7).
        XCTAssertNoThrow(try store.catalog.createSmartCollection(libraryID: 424_242, name: "Orpheline", components: ["A"]))
        XCTAssertEqual(try store.rawQuery("SELECT sql FROM sqlite_master WHERE name = 'cull_collection'").first?.first?.contains("REFERENCES"), false)
    }

    // MARK: - Nombre : celui du filtre

    func testEachCountEqualsTheFilterResultForEveryKeywordIncludingDescendants() throws {
        try tag(photos[0], ["Lieux/Architecture", "Paris"])
        try tag(photos[1], ["Lieux/Architecture/Gothique"])
        try tag(photos[2], ["Lieux/Paysage", "Architecture"])
        try tag(photos[3], ["Styles/Architecture"])
        try tag(photos[4], ["Lieux"])

        let keywords = try store.catalog.keywords(inLibrary: library.id)
        XCTAssertGreaterThan(keywords.count, 6)
        for (index, keyword) in keywords.enumerated() {
            try store.catalog.createSmartCollection(libraryID: library.id, name: "C\(index)", components: keyword.components)
        }
        let summaries = try store.catalog.collectionSummaries(inLibrary: library.id)
        XCTAssertEqual(summaries.count, keywords.count)
        for summary in summaries {
            guard case let .keyword(components) = summary.collection.rule else {
                XCTFail("règle mot-clé attendue")
                continue
            }
            let key = try XCTUnwrap(summary.collection.rule.pathKey)
            let ids = try store.catalog.photoIDs(inLibrary: library.id, withKeyword: key)
            let ruleLabel = Self.keywordCollectionRuleLabel(components)
            XCTAssertEqual(summary.photoCount, ids.count, "\(ruleLabel) : le nombre est celui du filtre")
        }
        let byRule: [String: Int] = Dictionary(
            uniqueKeysWithValues: summaries.compactMap { summary -> (String, Int)? in
                guard case let .keyword(components) = summary.collection.rule else { return nil }
                let count = summary.photoCount ?? 0
                return (Self.keywordCollectionRuleLabel(components), count)
            }
        )
        XCTAssertEqual(byRule["Mot-clé : Lieux › Architecture"], 2, "descendants compris")
        XCTAssertEqual(byRule["Mot-clé : Lieux"], 4, "un parent compte ses descendants")
        XCTAssertEqual(byRule["Mot-clé : Architecture"], 1)
        XCTAssertEqual(byRule["Mot-clé : Styles › Architecture"], 1)
    }

    func testACollectionStaysAtZeroWhenItsKeywordIsNotInTheCatalog() throws {
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Absent", components: ["Jamais lu"])
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [0])
        try tag(photos[0], ["Jamais lu"])
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [1])
        try tag(photos[0], ["Autre"])
        let after = try store.catalog.collectionSummaries(inLibrary: library.id)
        XCTAssertEqual(after.map(\.photoCount), [0], "le mot-clé a disparu : la collection reste, à zéro")
        XCTAssertEqual(after.map(\.collection.name), ["Absent"])
    }

    func testCountsOfOneLibraryNeverIncludeAnotherLibrarysPhotos() throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        let otherPhotos = try store.insertPhotos(3, inLibrary: other.id)
        try tag(photos[0], ["Architecture"])
        try tag(otherPhotos[0], ["Architecture"])
        try tag(otherPhotos[1], ["Architecture"])
        try store.catalog.createSmartCollection(libraryID: library.id, name: "A", components: ["Architecture"])
        try store.catalog.createSmartCollection(libraryID: other.id, name: "A", components: ["Architecture"])
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [1])
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: other.id).map(\.photoCount), [2])
    }

    // MARK: - Observation

    @MainActor
    func testTheObservationPublishesOnlyWhenTheListOrACountChangesEvenWhileTheReaderWritesPhotos() async throws {
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        var received: [[CollectionSummary]] = []
        let subscription = store.catalog.observeCollections(inLibrary: library.id) { received.append($0) }
        defer { subscription.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.map { $0.map(\.photoCount) }, [[0]])

        // Le lecteur écrit photo après photo : sans rapport avec le mot-clé, rien n'est republié.
        for (index, photo) in photos.enumerated() { try tag(photo, ["Sans rapport \(index)"]) }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(received.count, 1, "des lectures sans effet sur les nombres ne republient rien")

        try tag(photos[0], ["Lieux/Architecture"])
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.map { $0.map(\.photoCount) }, [[0], [1]])

        // Une relecture identique (autre date de lecture) ne republie rien.
        try store.catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photos[0].byteSize, imageMTime: photos[0].modifiedAt.timeIntervalSince1970, imageStatus: .read,
            sidecars: [], keywords: [raw(.digiKamTagsList, "Lieux/Architecture")], readAt: Date().addingTimeInterval(60)
        ), forPhoto: photos[0].id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.count, 2)

        // Une création, un renommage et une suppression changent la liste.
        let created = try store.catalog.createSmartCollection(libraryID: library.id, name: "Paris", components: ["Paris"])
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.last?.map(\.collection.name), ["Architecture", "Paris"])
        try store.catalog.renameCollection(id: created.id, to: "Zurich")
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.last?.map(\.collection.name), ["Architecture", "Zurich"])
        try store.catalog.deleteCollection(id: created.id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.last?.map(\.collection.name), ["Architecture"])
    }

    @MainActor
    func testTheObservationOfALibraryNeverPublishesAnotherLibrarysCollections() async throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        var received: [[CollectionSummary]] = []
        let subscription = store.catalog.observeCollections(inLibrary: library.id) { received.append($0) }
        defer { subscription.cancel() }
        try store.catalog.createSmartCollection(libraryID: other.id, name: "Ailleurs", components: ["A"])
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(received, [[]], "une collection d'une autre bibliothèque ne republie rien")
    }

    // MARK: - Ce qui ne doit jamais bouger

    func testCreatingRenamingAndDeletingNeverTouchDecisionsPhotosOrKeywords() throws {
        try tag(photos[0], ["Lieux/Architecture"])
        try tag(photos[1], ["Lieux/Architecture"])
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try store.catalog.setDecision(.reject, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 1_700_000_200))
        let tables = ["cull_decision", "src_asset", "src_root", "src_meta", "src_sidecar", "src_keyword", "src_tag"]
        let before = try dump(tables)
        let decisions = try store.rawDecisionRows()

        let created = try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        XCTAssertEqual(try dump(tables), before, "créer")
        try store.catalog.renameCollection(id: created.id, to: "Bâtiments")
        XCTAssertEqual(try dump(tables), before, "renommer")
        _ = try store.catalog.collectionSummaries(inLibrary: library.id)
        XCTAssertEqual(try dump(tables), before, "lire")
        try store.catalog.deleteCollection(id: created.id)
        XCTAssertEqual(try dump(tables), before, "supprimer : lignes identiques à l'octet près")
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), photos.count)
    }

    func testRebuildingTheKeywordIndexLeavesCollectionsIntactBecauseTheyAreNotRecomputable() throws {
        try tag(photos[0], ["Lieux/Architecture"])
        let created = try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        let before = try dump(["cull_collection"])
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [1])

        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try dump(["cull_collection"]), before, "effacer l'index ne touche pas les collections")
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [0], "à zéro jusqu'à la relecture")

        try tag(photos[2], ["Lieux/Architecture"])
        let after = try store.catalog.collectionSummaries(inLibrary: library.id)
        XCTAssertEqual(after.map(\.collection.id), [created.id])
        XCTAssertEqual(after.map(\.photoCount), [1])
    }

    func testRemovingAPhotoLeavesTheCollectionAndFollowsTheCount() throws {
        try tag(photos[0], ["Lieux/Architecture"])
        try tag(photos[1], ["Lieux/Architecture"])
        try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: architecture)
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [2])
        let seen = Set(photos.dropFirst().map(\.relativePath))
        try store.catalog.removePhotos(inLibrary: library.id, notIn: seen)
        XCTAssertEqual(try store.catalog.collectionSummaries(inLibrary: library.id).map(\.photoCount), [1])
    }

    /// Libellé de règle mot-clé tel qu'avant la migration 050 (`CollectionRule.displayText`, cas `.keyword` seulement).
    private static func keywordCollectionRuleLabel(_ components: [String]) -> String {
        "Mot-clé : " + components.joined(separator: " › ")
    }
}
