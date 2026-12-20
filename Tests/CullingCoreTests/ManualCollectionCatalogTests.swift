import CullingTestSupport
import XCTest
@testable import CullingCore

/// Collections manuelles (slice 005) vues du catalogue : migration `v5`, appartenances, doublons,
/// séparation des bibliothèques et des types, suppression, et **identité** (ce qui devient d'une
/// appartenance quand une photo disparaît, est recréée, renommée, réécrite sur place ou que son
/// dossier devient inaccessible). Catalogue temporaire, aucune photo réelle, aucun dossier.
final class ManualCollectionCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(6, inLibrary: library.id)
    }

    override func tearDown() { store.remove() }

    private var catalog: Catalog { store.catalog }

    private func manual(_ name: String = "À imprimer", in libraryID: Int64? = nil, adding photo: Photo? = nil) throws -> PhotoCollection {
        try catalog.createManualCollection(libraryID: libraryID ?? library.id, name: name, addingPhotoID: photo?.id)
    }

    private func members(_ collection: PhotoCollection) throws -> [String] {
        let ids = Set(try catalog.photoIDs(inCollection: collection.id))
        return try catalog.photos(inLibrary: library.id).filter { ids.contains($0.id) }.map(\.relativePath)
    }

    private func summary(_ collection: PhotoCollection) throws -> ManualCollectionSummary {
        try XCTUnwrap(catalog.manualCollectionSummaries(inLibrary: library.id).first { $0.id == collection.id })
    }

    private func rawMembers() throws -> [[String]] {
        try store.rawQuery("SELECT collection_id, asset_id, added_at, rel_path FROM cull_member ORDER BY 1, 2")
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2") }
        return result
    }

    private static let untouchedTables = ["cull_decision", "src_asset", "src_root", "src_meta", "src_keyword", "src_tag"]

    private func discovered(_ path: String, size: Int64 = 10, mtime: TimeInterval = 1_700_000_000,
                            state: PhotoState = .present) -> DiscoveredPhoto {
        DiscoveredPhoto(relativePath: path, fileExtension: "jpg", byteSize: size,
                        modifiedAt: Date(timeIntervalSince1970: mtime), state: state)
    }

    private func schema() throws -> [[String]] {
        try store.rawQuery("""
            SELECT name, sql FROM sqlite_master
            WHERE name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%'
              AND name NOT LIKE '%member%' ORDER BY name
            """)
    }

    // MARK: - Migration (T003 a)

    func testMigrationAddsExactlyOneTableAndLeavesTheEarlierSchemaIdentical() throws {
        let tables = try SQLiteInspector.tableNames(at: catalog.databaseURL)
            .filter { !$0.hasPrefix("sqlite_") && $0 != "grdb_migrations" }.sorted()
        XCTAssertEqual(tables, ["ai_technical", "cull_capture_pair", "cull_catalog_meta", "cull_collection", "cull_decision", "cull_file_write", "cull_keyword", "cull_keyword_file", "cull_keyword_known", "cull_member", "cull_pick_sync", "cull_rating", "cull_rating_clear", "cull_rating_sync", "cull_relocation", "cull_relocation_veto", "src_asset", "src_capture", "src_file_obs", "src_file_rating", "src_keyword", "src_location", "src_meta", "src_person", "src_person_read", "src_root", "src_tag"],
                       "une seule table ajoutée : cull_member")

        let collection = try manual(adding: photos[0])
        try catalog.setDecision(.keep, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        let kept = try dump(Self.untouchedTables + ["cull_collection"])
        let before = try schema()
        let members = try rawMembers()
        XCTAssertEqual(members.count, 1)

        // On rejoue la migration v5 : on retire sa table et son enregistrement, on rouvre.
        try store.rawExecute("DROP TABLE cull_member; DELETE FROM grdb_migrations WHERE identifier = 'v5-cull-member';")
        XCTAssertEqual(try schema(), before, "v1 à v4 : SQL identique")
        _ = try store.reopen()
        XCTAssertEqual(try schema(), before)
        XCTAssertEqual(try dump(Self.untouchedTables + ["cull_collection"]), kept, "la migration ne touche aucune table existante")
        XCTAssertEqual(try rawMembers(), [], "la table recréée est vide")
        _ = try store.reopen()
        XCTAssertEqual(try schema(), before, "ouverture répétée : sans effet")
        XCTAssertEqual(collection.kind, .manual)
    }

    func testTheTableHasTheDocumentedColumnsKeysAndNoForeignKeyOnThePhoto() throws {
        let columns = try store.rawQuery("SELECT name, type, \"notnull\", pk FROM pragma_table_info('cull_member') ORDER BY cid")
        XCTAssertEqual(columns, [
            ["collection_id", "INTEGER", "1", "1"], ["asset_id", "INTEGER", "1", "2"],
            ["added_at", "REAL", "1", "0"], ["rel_path", "TEXT", "1", "0"],
        ])
        let foreignKeys = try store.rawQuery("""
            SELECT "from", "table", "to", on_delete FROM pragma_foreign_key_list('cull_member')
            """)
        XCTAssertEqual(foreignKeys, [["collection_id", "cull_collection", "id", "CASCADE"]],
                       "clé étrangère en cascade sur la collection seulement ; aucune sur la photo")
        let indexes = try store.rawQuery("SELECT name FROM pragma_index_list('cull_member') WHERE origin = 'c'")
        XCTAssertEqual(indexes, [["cull_member_asset"]])
    }

    func testForeignKeysAreEnabledSoDeletingACollectionCascadesToItsMembers() throws {
        let collection = try manual(adding: photos[0])
        XCTAssertEqual(try rawMembers().count, 1)
        // Connexion du catalogue lui-même (pas celle de test) : la cascade doit y être effective.
        try catalog.deleteCollection(id: collection.id)
        XCTAssertEqual(try rawMembers(), [])
    }

    func testTheSchemaRefusesADuplicatePairAndAnInvalidRow() throws {
        let collection = try manual()
        func insert(_ values: String) throws {
            try store.rawExecute("INSERT INTO cull_member (collection_id, asset_id, added_at, rel_path) VALUES \(values)")
        }
        try insert("(\(collection.id), \(photos[0].id), 1, 'p/a.jpg')")
        XCTAssertThrowsError(try insert("(\(collection.id), \(photos[0].id), 2, 'p/a.jpg')"), "paire en double")
        XCTAssertThrowsError(try insert("(\(collection.id), 0, 1, 'p/a.jpg')"), "asset_id positif")
        XCTAssertThrowsError(try insert("(\(collection.id), \(photos[1].id), 1, '/absolu.jpg')"), "chemin relatif")
        XCTAssertThrowsError(try insert("(\(collection.id), \(photos[1].id), 1, '')"), "chemin non vide")
        XCTAssertThrowsError(try insert("(9999, \(photos[1].id), 1, 'p/a.jpg')"), "collection inexistante")
        // Aucune clé étrangère sur la photo : un identifiant absent de `src_asset` est accepté.
        XCTAssertNoThrow(try insert("(\(collection.id), 424242, 1, 'p/disparue.jpg')"))
    }

    func testMembersSurviveReopeningTheCatalog() throws {
        let collection = try manual(adding: photos[2])
        try catalog.addPhoto(photos[0].id, toCollection: collection.id)
        let reopened = try store.reopen()
        let summaries = try reopened.manualCollectionSummaries(inLibrary: library.id)
        XCTAssertEqual(summaries.map(\.collection.name), ["À imprimer"])
        XCTAssertEqual(summaries.map(\.presentCount), [2])
        XCTAssertEqual(try reopened.photoIDs(inCollection: collection.id), [photos[0].id, photos[2].id])
    }

    // MARK: - Création

    func testCreatingAnEmptyManualCollection() throws {
        let created = try catalog.createManualCollection(
            libraryID: library.id, name: "  À imprimer ", at: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(created.name, "À imprimer")
        XCTAssertEqual(created.kind, .manual)
        XCTAssertEqual(created.libraryID, library.id)
        XCTAssertEqual(created.createdAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(try store.rawQuery("SELECT kind, rule_version, rule_json FROM cull_collection"), [["manual", "NULL", "NULL"]])
        XCTAssertEqual(try summary(created).presentCount, 0)
        XCTAssertEqual(try catalog.photoIDs(inCollection: created.id), [])
    }

    func testCreatingFromAPhotoCreatesAndAddsInOneTransaction() throws {
        let created = try manual(adding: photos[3])
        XCTAssertEqual(try members(created), [photos[3].relativePath])
        XCTAssertEqual(try rawMembers().first?[3], photos[3].relativePath, "chemin copié à l'ajout")
    }

    func testAFailedCreateAndAddLeavesNoEmptyCollection() throws {
        XCTAssertThrowsError(try catalog.createManualCollection(libraryID: library.id, name: "Fantôme", addingPhotoID: 9999)) {
            XCTAssertEqual($0 as? CollectionError, .photoNotFound)
        }
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        let foreign = try store.insertPhotos(1, inLibrary: other.id, folder: "x")[0]
        XCTAssertThrowsError(try catalog.createManualCollection(libraryID: library.id, name: "Fantôme", addingPhotoID: foreign.id)) {
            XCTAssertEqual($0 as? CollectionError, .photoInOtherLibrary)
        }
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_collection"), [["0"]], "aucune collection vide laissée")
        XCTAssertEqual(try rawMembers(), [])
        XCTAssertNoThrow(try manual("Fantôme"), "le nom n'a pas été consommé")
    }

    // MARK: - Noms (unicité entre les deux types)

    func testNamesFollowTheSmartCollectionRulesAndAreUniqueAcrossBothKinds() throws {
        XCTAssertThrowsError(try manual("   ")) { XCTAssertEqual($0 as? CollectionError, .emptyName) }
        XCTAssertThrowsError(try manual(String(repeating: "x", count: 81))) { XCTAssertEqual($0 as? CollectionError, .nameTooLong) }
        _ = try manual(String(repeating: "x", count: 80))

        _ = try manual("Architecture")
        XCTAssertThrowsError(try catalog.createSmartCollection(libraryID: library.id, name: "ARCHITECTURE", components: ["A"])) {
            XCTAssertEqual($0 as? CollectionError, .nameTaken)
        }
        try catalog.createSmartCollection(libraryID: library.id, name: "Paris", components: ["Paris"])
        XCTAssertThrowsError(try manual("paris")) { XCTAssertEqual($0 as? CollectionError, .nameTaken) }
        XCTAssertThrowsError(try manual("Architecture")) { XCTAssertEqual($0 as? CollectionError, .nameTaken) }
        XCTAssertNoThrow(try manual("Architécture"), "accent conservé : un autre nom")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_collection"), [["4"]], "refus sans rien écrire")

        // Une manuelle ne peut pas être renommée du nom d'une intelligente, et inversement.
        let other = try manual("Autre")
        XCTAssertThrowsError(try catalog.renameCollection(id: other.id, to: "PARIS")) { XCTAssertEqual($0 as? CollectionError, .nameTaken) }
        XCTAssertNoThrow(try catalog.renameCollection(id: other.id, to: "AUTRE"), "la casse de son propre nom est permise")
    }

    func testTheSameNameIsAllowedInAnotherLibrary() throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        _ = try manual("Favoris")
        XCTAssertNoThrow(try manual("Favoris", in: other.id))
    }

    func testTwoSimultaneousCreationsOfEquivalentNamesLetExactlyOneWin() throws {
        let catalog = self.catalog
        let id = library.id
        let outcomes = Outcomes()
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do {
                try catalog.createManualCollection(libraryID: id, name: index.isMultiple(of: 2) ? "Favoris" : "FAVORIS")
                outcomes.record(nil)
            } catch { outcomes.record(error as? CollectionError) }
        }
        XCTAssertEqual(outcomes.successes, 1)
        XCTAssertEqual(outcomes.failures, [CollectionError](repeating: .nameTaken, count: 11))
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

    // MARK: - Ajouter

    func testAddingAPhotoWritesOneMemberWithItsDateAndPath() throws {
        let collection = try manual()
        let result = try catalog.addPhoto(photos[1].id, toCollection: collection.id, at: Date(timeIntervalSince1970: 1_700_000_500))
        XCTAssertEqual(result, .added)
        XCTAssertEqual(try rawMembers(), [["\(collection.id)", "\(photos[1].id)", "1700000500.0", photos[1].relativePath]])
    }

    func testAddingTwiceKeepsOneMemberAndTheOriginalDateAndPath() throws {
        let collection = try manual()
        try catalog.addPhoto(photos[1].id, toCollection: collection.id, at: Date(timeIntervalSince1970: 1_700_000_500))
        let before = try rawMembers()
        XCTAssertEqual(try catalog.addPhoto(photos[1].id, toCollection: collection.id, at: Date(timeIntervalSince1970: 1_800_000_000)), .alreadyMember)
        XCTAssertEqual(try rawMembers(), before, "ni doublon, ni nouvelle date, ni erreur")
        XCTAssertEqual(try summary(collection).presentCount, 1)
    }

    func testConcurrentAdditionsOfTheSamePairLeaveOneMember() throws {
        let collection = try manual()
        let catalog = self.catalog
        let photoID = photos[0].id
        let results = AddResults()
        DispatchQueue.concurrentPerform(iterations: 20) { _ in
            results.record(try? catalog.addPhoto(photoID, toCollection: collection.id))
        }
        XCTAssertEqual(results.added, 1)
        XCTAssertEqual(results.already, 19)
        XCTAssertEqual(try rawMembers().count, 1)
    }

    private final class AddResults: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var added = 0
        private(set) var already = 0
        func record(_ result: MemberAddResult?) {
            lock.lock(); defer { lock.unlock() }
            if result == .added { added += 1 } else if result == .alreadyMember { already += 1 }
        }
    }

    func testAPhotoCanBelongToSeveralCollectionsButOnlyOnceToEach() throws {
        let a = try manual("A"), b = try manual("B"), c = try manual("C")
        for collection in [a, b, c] { try catalog.addPhoto(photos[0].id, toCollection: collection.id) }
        try catalog.addPhoto(photos[0].id, toCollection: b.id)
        XCTAssertEqual(try rawMembers().count, 3)
        XCTAssertEqual(try catalog.collectionIDs(containingPhoto: photos[0].id, inLibrary: library.id), [a.id, b.id, c.id])
        for collection in [a, b, c] { XCTAssertEqual(try members(collection), [photos[0].relativePath]) }

        try catalog.removePhoto(photos[0].id, fromCollection: b.id)
        XCTAssertEqual(try catalog.collectionIDs(containingPhoto: photos[0].id, inLibrary: library.id), [a.id, c.id], "retrait d'une seule")
    }

    func testAddingIsRefusedWithoutWritingForASmartCollectionAnOtherLibraryAMissingPhotoOrCollection() throws {
        let collection = try manual()
        let smart = try catalog.createSmartCollection(libraryID: library.id, name: "Intelligente", components: ["A"])
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        let foreign = try store.insertPhotos(1, inLibrary: other.id, folder: "x")[0]

        XCTAssertThrowsError(try catalog.addPhoto(photos[0].id, toCollection: smart.id)) { XCTAssertEqual($0 as? CollectionError, .notManual) }
        XCTAssertThrowsError(try catalog.addPhoto(foreign.id, toCollection: collection.id)) { XCTAssertEqual($0 as? CollectionError, .photoInOtherLibrary) }
        XCTAssertThrowsError(try catalog.addPhoto(9999, toCollection: collection.id)) { XCTAssertEqual($0 as? CollectionError, .photoNotFound) }
        XCTAssertThrowsError(try catalog.addPhoto(photos[0].id, toCollection: 9999)) { XCTAssertEqual($0 as? CollectionError, .notFound) }
        XCTAssertEqual(try rawMembers(), [], "rien n'est écrit")
    }

    // MARK: - Retirer

    func testRemovingOnlyRemovesTheMembershipAndNeverTouchesDecisionsPhotosOrOtherCollections() throws {
        let a = try manual("A"), b = try manual("B")
        for photo in photos.prefix(3) {
            try catalog.addPhoto(photo.id, toCollection: a.id)
            try catalog.addPhoto(photo.id, toCollection: b.id)
        }
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try catalog.setDecision(.reject, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 1_700_000_200))
        let tables = try dump(Self.untouchedTables)
        let decisions = try store.rawDecisionRows()
        let before = try rawMembers()

        XCTAssertEqual(try catalog.removePhoto(photos[0].id, fromCollection: a.id), .removed)
        XCTAssertEqual(try dump(Self.untouchedTables), tables, "décisions, photos, mots-clés : identiques à l'octet près")
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try rawMembers(), before.filter { !($0[0] == "\(a.id)" && $0[1] == "\(photos[0].id)") }, "seule cette ligne disparaît")
        XCTAssertEqual(try catalog.removePhoto(photos[0].id, fromCollection: a.id), .notAMember)
        XCTAssertThrowsError(try catalog.removePhoto(photos[0].id, fromCollection: 9999)) { XCTAssertEqual($0 as? CollectionError, .notFound) }

        // Remettre la photo est possible : le retrait est réversible.
        XCTAssertEqual(try catalog.addPhoto(photos[0].id, toCollection: a.id), .added)
    }

    // MARK: - Renommer et supprimer (mêmes fonctions que la 004)

    func testRenameAndDeleteServeManualCollectionsTooAndDeletingCascadesToItsMembersOnly() throws {
        let a = try manual("A"), b = try manual("B")
        for photo in photos.prefix(3) { try catalog.addPhoto(photo.id, toCollection: a.id) }
        try catalog.addPhoto(photos[0].id, toCollection: b.id)
        try catalog.addPhoto(photos[5].id, toCollection: b.id)
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        let tables = try dump(Self.untouchedTables)
        let decisions = try store.rawDecisionRows()

        let renamed = try catalog.renameCollection(id: a.id, to: "À imprimer en A3")
        XCTAssertEqual(renamed.name, "À imprimer en A3")
        XCTAssertEqual(renamed.kind, .manual)
        XCTAssertEqual(try members(renamed), photos.prefix(3).map(\.relativePath), "seul le nom change")

        try catalog.deleteCollection(id: a.id)
        XCTAssertEqual(try rawMembers().map { $0[0] }, ["\(b.id)", "\(b.id)"], "les membres de la supprimée ont disparu, ceux de B sont intacts")
        XCTAssertEqual(try members(b), [photos[0].relativePath, photos[5].relativePath])
        XCTAssertEqual(try dump(Self.untouchedTables), tables, "décisions, photos, mots-clés : identiques à l'octet près")
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try catalog.photoCount(inLibrary: library.id), photos.count)

        let recreated = try manual("À imprimer")
        XCTAssertEqual(try members(recreated), [], "rien ne revient de l'ancienne collection")
    }

    // MARK: - Listes séparées

    func testManualAndSmartCollectionsAreListedSeparatelyAndPerLibrary() throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        let manualOne = try manual("Zèbre"), manualTwo = try manual("abricot")
        let smart = try catalog.createSmartCollection(libraryID: library.id, name: "Intelligente", components: ["A"])
        _ = try manual("Ailleurs", in: other.id)

        XCTAssertEqual(try catalog.manualCollectionSummaries(inLibrary: library.id).map(\.collection.name), ["abricot", "Zèbre"], "par nom, casse ignorée")
        XCTAssertEqual(try catalog.collections(inLibrary: library.id).map(\.id), [smart.id], "jamais une manuelle parmi les intelligentes")
        XCTAssertEqual(try catalog.collectionSummaries(inLibrary: library.id).map(\.collection.kind), [.smart])
        XCTAssertEqual(try catalog.manualCollectionSummaries(inLibrary: other.id).map(\.collection.name), ["Ailleurs"])
        XCTAssertEqual([manualOne.kind, manualTwo.kind], [.manual, .manual])
    }

    func testTheCountIsTheGridSetInTheLibraryOrder() throws {
        let collection = try manual()
        for photo in [photos[4], photos[1], photos[3]] { try catalog.addPhoto(photo.id, toCollection: collection.id) }
        let ids = try catalog.photoIDs(inCollection: collection.id)
        XCTAssertEqual(ids, [photos[1].id, photos[3].id, photos[4].id], "ordre de la bibliothèque, pas de l'ajout")
        XCTAssertEqual(try summary(collection).presentCount, ids.count)
        try catalog.removePhoto(photos[3].id, fromCollection: collection.id)
        XCTAssertEqual(try summary(collection).presentCount, try catalog.photoIDs(inCollection: collection.id).count)
        XCTAssertThrowsError(try catalog.photoIDs(inCollection: 9999)) { XCTAssertEqual($0 as? CollectionError, .notFound) }
    }

    // MARK: - Identité et disparitions (contrat, section 2)

    func testIdentifiersOfDeletedPhotosAreNeverReused() throws {
        // Le cas qui trahit une table sans AUTOINCREMENT : on supprime la photo de plus grand
        // identifiant ; SQLite réattribuerait alors le même numéro à la suivante.
        let last = try XCTUnwrap(photos.max { $0.id < $1.id })
        let collection = try manual(adding: last)
        let seen = Set(photos.filter { $0.id != last.id }.map(\.relativePath))
        try catalog.removePhotos(inLibrary: library.id, notIn: seen)

        try catalog.upsertPhotos([discovered("p/nouvelle.jpg")], inLibrary: library.id)
        let created = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == "p/nouvelle.jpg" })
        XCTAssertGreaterThan(created.id, last.id, "l'identifiant supprimé n'est pas réattribué")
        XCTAssertEqual(try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'").first?.first, "\(created.id)")
        XCTAssertEqual(try catalog.collectionIDs(containingPhoto: created.id, inLibrary: library.id), [])
        XCTAssertEqual(try summary(collection).missing.map(\.assetID), [last.id])
    }

    func testAFileRewrittenInPlaceKeepsItsIdentityAndItsMemberships() throws {
        // Limite déclarée : un fichier remplacé sur place (même chemin) garde sa photo, donc ses
        // appartenances, même si son contenu est celui d'une autre photo (identité = chemin).
        let collection = try manual(adding: photos[2])
        try catalog.upsertPhotos(
            [discovered(photos[2].relativePath, size: 999_999, mtime: 1_900_000_000)], inLibrary: library.id
        )
        let after = try XCTUnwrap(catalog.photo(id: photos[2].id))
        XCTAssertEqual(after.relativePath, photos[2].relativePath)
        XCTAssertEqual(after.byteSize, 999_999)
        XCTAssertEqual(try members(collection), [photos[2].relativePath], "reste membre")
        XCTAssertEqual(try summary(collection).missingCount, 0)
    }

    func testAVanishedPhotoBecomesAMissingMemberKeptNotCountedWithItsOldPath() throws {
        let collection = try manual("À imprimer")
        for photo in photos.prefix(3) { try catalog.addPhoto(photo.id, toCollection: collection.id) }
        let seen = Set(photos.filter { $0.id != photos[1].id }.map(\.relativePath))
        XCTAssertEqual(try catalog.removePhotos(inLibrary: library.id, notIn: seen), 1)

        let after = try summary(collection)
        XCTAssertEqual(after.presentCount, 2, "non compté")
        XCTAssertEqual(try members(collection), [photos[0].relativePath, photos[2].relativePath], "non affiché")
        XCTAssertEqual(after.missing, [MissingMember(assetID: photos[1].id, relativePath: photos[1].relativePath)], "conservé, avec son ancien chemin")
        XCTAssertEqual(try catalog.missingMembers(inCollection: collection.id), after.missing)
        XCTAssertEqual(try rawMembers().count, 3, "l'appartenance est toujours enregistrée")
    }

    func testAFileRecreatedAtTheSamePathAfterACompleteDiscoveryIsANewPhotoInNoCollection() throws {
        let collection = try manual(adding: photos[1])
        let seen = Set(photos.filter { $0.id != photos[1].id }.map(\.relativePath))
        try catalog.removePhotos(inLibrary: library.id, notIn: seen)
        try catalog.upsertPhotos([discovered(photos[1].relativePath)], inLibrary: library.id)

        let recreated = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == photos[1].relativePath })
        XCTAssertNotEqual(recreated.id, photos[1].id, "nouvel identifiant")
        XCTAssertEqual(try catalog.collectionIDs(containingPhoto: recreated.id, inLibrary: library.id), [], "dans aucune collection")
        XCTAssertEqual(try members(collection), [], "jamais réattribué par le chemin")
        XCTAssertEqual(try summary(collection).missing.map(\.assetID), [photos[1].id], "l'ancien membre reste introuvable")
        XCTAssertEqual(try summary(collection).missing.map(\.relativePath), [photos[1].relativePath])
    }

    func testARenamedFileIsAMissingMemberPlusANewPhotoAndNothingIsReconciled() throws {
        let collection = try manual(adding: photos[0])
        try catalog.upsertPhotos([discovered("p/IMG_0000-renomme.jpg")], inLibrary: library.id)
        let seen = Set(photos.dropFirst().map(\.relativePath) + ["p/IMG_0000-renomme.jpg"])
        try catalog.removePhotos(inLibrary: library.id, notIn: seen)

        let renamed = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == "p/IMG_0000-renomme.jpg" })
        XCTAssertEqual(try catalog.collectionIDs(containingPhoto: renamed.id, inLibrary: library.id), [], "le nouveau fichier est hors collection")
        XCTAssertEqual(try summary(collection).missing.map(\.relativePath), [photos[0].relativePath], "ancien chemin signalé")
        XCTAssertEqual(try summary(collection).presentCount, 0)
    }

    func testAnInaccessibleOrMissingFolderMakesNoMemberMissing() throws {
        let collection = try manual("À imprimer")
        for photo in photos.prefix(3) { try catalog.addPhoto(photo.id, toCollection: collection.id) }
        for state in [LibraryState.missing, .inaccessible] {
            try catalog.setState(state, forLibrary: library.id)
            XCTAssertTrue(try catalog.photos(inLibrary: library.id).allSatisfy { $0.state == .unavailable })
            let after = try summary(collection)
            XCTAssertEqual(after.presentCount, 3, "membres comptés (photos indisponibles)")
            XCTAssertEqual(after.missingCount, 0, "aucun introuvable à cause du dossier (\(state))")
            XCTAssertEqual(try catalog.photoIDs(inCollection: collection.id).count, 3)
            // Toutes les commandes restent possibles (catalogue seul).
            XCTAssertEqual(try catalog.addPhoto(photos[3].id, toCollection: collection.id), .added)
            XCTAssertEqual(try catalog.removePhoto(photos[3].id, fromCollection: collection.id), .removed)
        }
        try catalog.setState(.online, forLibrary: library.id)
        XCTAssertEqual(try summary(collection).presentCount, 3)
    }

    func testAnIncompleteDiscoveryNeverMakesAMemberMissing() throws {
        // `removePhotos` n'est appelée qu'après une découverte complète. Une découverte qui n'a vu
        // qu'une partie des photos (elle n'appelle que `upsertPhotos`) ne retire rien.
        let collection = try manual("À imprimer")
        for photo in photos { try catalog.addPhoto(photo.id, toCollection: collection.id) }
        try catalog.upsertPhotos([discovered(photos[0].relativePath, size: 77)], inLibrary: library.id)
        XCTAssertEqual(try summary(collection).presentCount, photos.count)
        XCTAssertEqual(try summary(collection).missingCount, 0)
    }

    func testForgettingRemovesOnlyTheMissingMembersOfThatCollection() throws {
        let a = try manual("A"), b = try manual("B")
        for photo in photos.prefix(3) {
            try catalog.addPhoto(photo.id, toCollection: a.id)
            try catalog.addPhoto(photo.id, toCollection: b.id)
        }
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        let seen = Set(photos.filter { $0.id != photos[1].id }.map(\.relativePath))
        try catalog.removePhotos(inLibrary: library.id, notIn: seen)
        XCTAssertEqual(try summary(a).missingCount, 1)
        let tables = try dump(Self.untouchedTables)

        XCTAssertEqual(try catalog.forgetMissingMembers(inCollection: a.id), 1)
        XCTAssertEqual(try summary(a).missingCount, 0)
        XCTAssertEqual(try summary(a).presentCount, 2, "les membres présents ne bougent pas")
        XCTAssertEqual(try summary(b).missingCount, 1, "l'autre collection n'est pas touchée")
        XCTAssertEqual(try summary(b).presentCount, 2)
        XCTAssertEqual(try dump(Self.untouchedTables), tables)
        XCTAssertEqual(try catalog.forgetMissingMembers(inCollection: a.id), 0)
        XCTAssertThrowsError(try catalog.forgetMissingMembers(inCollection: 9999)) { XCTAssertEqual($0 as? CollectionError, .notFound) }
    }

    // MARK: - Ce qui ne doit jamais bouger

    func testMembershipCommandsNeverTouchDecisionsPhotosOrKeywords() throws {
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try catalog.setDecision(.reject, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 1_700_000_200))
        let before = try dump(Self.untouchedTables)
        let decisions = try store.rawDecisionRows()

        let collection = try manual(adding: photos[0])
        XCTAssertEqual(try dump(Self.untouchedTables), before, "créer et ajouter")
        try catalog.addPhoto(photos[1].id, toCollection: collection.id)
        XCTAssertEqual(try dump(Self.untouchedTables), before, "ajouter")
        _ = try catalog.manualCollectionSummaries(inLibrary: library.id)
        XCTAssertEqual(try dump(Self.untouchedTables), before, "lire")
        try catalog.removePhoto(photos[1].id, fromCollection: collection.id)
        XCTAssertEqual(try dump(Self.untouchedTables), before, "retirer")
        try catalog.forgetMissingMembers(inCollection: collection.id)
        XCTAssertEqual(try dump(Self.untouchedTables), before, "oublier")
        try catalog.deleteCollection(id: collection.id)
        XCTAssertEqual(try dump(Self.untouchedTables), before, "supprimer")
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
    }

    func testRebuildingTheKeywordIndexLeavesManualCollectionsAndMembersIntact() throws {
        let collection = try manual(adding: photos[0])
        let before = try rawMembers()
        try catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try rawMembers(), before, "effacer l'index ne touche pas les appartenances")
        XCTAssertEqual(try summary(collection).presentCount, 1)
    }

    func testRemovingPhotosFromTheCatalogNeverWritesAMembership() throws {
        let collection = try manual(adding: photos[0])
        let before = try rawMembers()
        try catalog.upsertPhotos([discovered("p/autre.jpg")], inLibrary: library.id)
        try catalog.setState(.missing, forLibrary: library.id)
        try catalog.setState(.online, forLibrary: library.id)
        try catalog.removePhotos(inLibrary: library.id, notIn: Set(photos.map(\.relativePath)))
        XCTAssertEqual(try rawMembers(), before, "une découverte n'écrit jamais d'appartenance")
        XCTAssertEqual(try summary(collection).presentCount, 1)
    }

    // MARK: - Observations (T003 b)

    @MainActor
    func testTheObservationPublishesOnlyWhenTheListACountOrTheMissingMembersChange() async throws {
        let collection = try manual("À imprimer")
        var received: [[ManualCollectionSummary]] = []
        let subscription = catalog.observeManualCollections(inLibrary: library.id) { received.append($0) }
        defer { subscription.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.map { $0.map(\.presentCount) }, [[0]])

        // Des écritures sans rapport (photos, décisions, mots-clés) ne republient rien.
        try catalog.upsertPhotos([discovered("p/bruit.jpg")], inLibrary: library.id)
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(received.count, 1, "rien ne change dans la liste ni dans les nombres")

        try catalog.addPhoto(photos[0].id, toCollection: collection.id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.map { $0.map(\.presentCount) }, [[0], [1]])

        // Un ajout sans effet (déjà membre) ne republie rien.
        try catalog.addPhoto(photos[0].id, toCollection: collection.id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.count, 2)

        // La disparition de la photo change le nombre et les introuvables.
        try catalog.removePhotos(inLibrary: library.id, notIn: Set(photos.dropFirst().map(\.relativePath)))
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(received.last?.map(\.presentCount), [0])
        XCTAssertEqual(received.last?.map(\.missingCount), [1])
    }

    @MainActor
    func testTheObservationOfALibraryNeverPublishesAnotherLibrarysCollections() async throws {
        let other = try store.addLibrary(path: "/culling-test/other", name: "Autre")
        var received: [[ManualCollectionSummary]] = []
        let subscription = catalog.observeManualCollections(inLibrary: library.id) { received.append($0) }
        defer { subscription.cancel() }
        _ = try manual("Ailleurs", in: other.id)
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(received, [[]], "une collection d'une autre bibliothèque ne republie rien")
    }

    @MainActor
    func testTheMemberAndMembershipObservationsFollowAddsAndRemoves() async throws {
        let collection = try manual()
        var memberIDs: [[Int64]] = []
        var containing: [[Int64]] = []
        let first = catalog.observeMemberPhotoIDs(inCollection: collection.id) { memberIDs.append($0) }
        let second = catalog.observeCollectionIDs(containingPhoto: photos[0].id, inLibrary: library.id) { containing.append($0) }
        defer { first.cancel(); second.cancel() }
        try await Task.sleep(nanoseconds: 200_000_000)
        try catalog.addPhoto(photos[0].id, toCollection: collection.id)
        try catalog.addPhoto(photos[1].id, toCollection: collection.id)
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(memberIDs.last, [photos[0].id, photos[1].id])
        XCTAssertEqual(containing.last, [collection.id])
        try catalog.removePhoto(photos[0].id, fromCollection: collection.id)
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(memberIDs.last, [photos[1].id])
        XCTAssertEqual(containing.last, [])
    }
}
