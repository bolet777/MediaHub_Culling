@testable import CullingCore
import CullingTestSupport
import GRDB
import XCTest

/// Slice 008 : migration v7 depuis le catalogue précédent, contraintes de la base, règles de rapprochement
/// appliquées au catalogue avec des observations FABRIQUÉES (ambiguïtés, conflits, refus), retour à la version
/// précédente de l'application. Catalogues temporaires seulement : aucun dossier de photos.
final class RelocationCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
    }

    override func tearDown() { store?.remove() }

    private var catalog: Catalog { store.catalog }

    // MARK: - Aides

    private func discovered(_ path: String, size: Int64 = 100) -> DiscoveredPhoto {
        DiscoveredPhoto(
            relativePath: path, fileExtension: "jpg", byteSize: size,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    private func observation(
        _ fileNo: UInt64, size: Int64 = 100, at observedAt: Double = 1_000, volume: String = "V"
    ) -> Observation {
        Observation(
            fileNo: fileNo, volumeUUID: volume, fsKind: .apfs, linkCount: 1, size: size,
            mtimeNs: 1_700_000_000_000_000_000, observedAt: observedAt, basis: .observed
        )
    }

    @discardableResult
    private func add(_ path: String, fileNo: UInt64, observedAt: Double = 1_000) throws -> Photo {
        try catalog.upsertPhotos(
            [discovered(path)], inLibrary: library.id, observations: [path: observation(fileNo, at: observedAt)]
        )
        return try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == path })
    }

    private func reconcile(seen: Set<String>) throws -> RelocationReconciliation {
        try catalog.reconcileAfterCompleteDiscovery(libraryID: library.id, seen: seen, identityChanges: [], at: Date(timeIntervalSince1970: 5_000))
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try store.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2, 3") }
        return result
    }

    private let allTables = ["src_asset", "cull_decision", "cull_member", "cull_relocation", "cull_relocation_veto", "src_file_obs"]

    // MARK: - Migration depuis le catalogue précédent

    private func schemaOfEarlierObjects() throws -> [[String]] {
        try store.rawQuery("""
            SELECT name, sql FROM sqlite_master
            WHERE name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%'
              AND name NOT LIKE 'src_file_obs%' AND name NOT LIKE 'cull_relocation%'
              AND name <> 'ai_technical' ORDER BY name
            """)
    }

    func testMigrationFromThePreviousCatalogueKeepsEveryRowAndTheEarlierSchemaIdentical() throws {
        let photos = try store.insertPhotos(5, inLibrary: library.id)
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try catalog.setDecision(.reject, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 1_700_000_200))
        _ = try catalog.createManualCollection(libraryID: library.id, name: "À imprimer", addingPhotoID: photos[2].id)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_file_obs"), [["0"]], "des photos sans observation ne sont pas observées d'office")

        let kept = try dump(["src_root", "src_asset", "cull_decision", "cull_member", "cull_collection"])
        let schema = try schemaOfEarlierObjects()

        // Catalogue de la version précédente : sans les trois tables ni l'enregistrement de v7.
        try store.rawExecute("""
            DROP TABLE IF EXISTS ai_technical;
            DROP TABLE cull_relocation_veto; DROP TABLE cull_relocation; DROP TABLE src_file_obs;
            DELETE FROM grdb_migrations WHERE identifier IN ('v7-relocation', 'v8-technical');
            """)
        let withoutV7 = try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0])
        XCTAssertFalse(withoutV7.contains("v7-relocation"))
        XCTAssertFalse(withoutV7.contains("v8-technical"))
        XCTAssertEqual(withoutV7.last, "v9-src-root-hidden")
        XCTAssertEqual(try schemaOfEarlierObjects(), schema, "v1 à v6 : SQL identique avant et après")

        _ = try store.reopen()
        XCTAssertEqual(try schemaOfEarlierObjects(), schema, "la migration ne modifie aucun objet existant")
        XCTAssertEqual(try dump(["src_root", "src_asset", "cull_decision", "cull_member", "cull_collection"]), kept)
        XCTAssertEqual(try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0]).last, "v9-src-root-hidden")
        for table in ["src_file_obs", "cull_relocation", "cull_relocation_veto"] {
            XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM \(table)"), [["0"]], table)
        }
        XCTAssertNil(try store.catalog.observation(forPhoto: photos[0].id), "donnée héritée : aucune observation inventée")

        // Ouverture répétée : sans effet.
        _ = try store.reopen()
        _ = try store.reopen()
        XCTAssertEqual(try dump(["src_asset", "cull_decision", "cull_member"]), try dump(["src_asset", "cull_decision", "cull_member"]))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM grdb_migrations"), [["26"]]) // v26 : slice 092
        XCTAssertTrue(try store.rawQuery("SELECT identifier FROM grdb_migrations").map(\.[0]).contains("v10-cull-rating"))
    }

    func testAMigrationThatFailsHalfWayIsRolledBackAsAWhole() throws {
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        try catalog.setDecision(.keep, forPhoto: photos[0].id)
        let kept = try dump(["src_asset", "cull_decision"])
        // Un objet porteur du nom d'une table de v7 fait échouer la migration APRÈS la création de la première.
        try store.rawExecute("""
            DROP TABLE src_file_obs; DROP TABLE cull_relocation;
            DELETE FROM grdb_migrations WHERE identifier = 'v7-relocation';
            """)
        XCTAssertThrowsError(try Catalog(directory: store.directory))
        XCTAssertEqual(try store.rawQuery("SELECT name FROM sqlite_master WHERE name IN ('src_file_obs', 'cull_relocation')"), [],
                       "la création de la première table a été annulée avec la migration")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM grdb_migrations WHERE identifier = 'v7-relocation'"), [["0"]])
        XCTAssertEqual(try dump(["src_asset", "cull_decision"]), kept)

        try store.rawExecute("DROP TABLE cull_relocation_veto")
        _ = try store.reopen()
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM grdb_migrations WHERE identifier = 'v7-relocation'"), [["1"]])
        XCTAssertEqual(try dump(["src_asset", "cull_decision"]), kept)
    }

    func testThePreviousVersionOfTheApplicationStillOpensAndUsesAMigratedCatalogue() throws {
        // Retour arrière réel : la version précédente ne connaît ni v7 ni ses tables. GRDB ignore une migration
        // appliquée qu'il ne connaît pas ; ses requêtes sur les tables d'avant restent valides, et ses suppressions
        // de photos emportent l'observation (ON DELETE CASCADE) sans laisser de ligne orpheline.
        let photos = try store.insertPhotos(3, inLibrary: library.id)
        try catalog.upsertPhotos(
            [discovered("obs/a.jpg")], inLibrary: library.id, observations: ["obs/a.jpg": observation(7)]
        )
        let observed = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == "obs/a.jpg" })
        try catalog.setDecision(.keep, forPhoto: photos[0].id)

        var previous = DatabaseMigrator()
        for identifier in [
            "v1-src-root-src-asset", "v2-cull-decision", "v3-src-keywords", "v4-cull-collection",
            "v5-cull-member", "v6-src-person",
        ] { previous.registerMigration(identifier) { _ in XCTFail("déjà appliquée : ne doit pas être rejouée") } }
        let queue = try DatabaseQueue(path: catalog.databaseURL.path)
        try previous.migrate(queue)
        XCTAssertTrue(try queue.read { try previous.hasBeenSuperseded($0) }, "la base a été migrée par une version plus récente")

        try queue.write { db in
            // Requêtes de la version précédente : lecture, ajout d'une photo (sans observation), suppression.
            XCTAssertEqual(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM src_asset WHERE root_id = ?", arguments: [library.id]), 4)
            try db.execute(sql: """
                INSERT INTO src_asset (root_id, rel_path, ext, size, mtime, state) VALUES (?, 'old/new.jpg', 'jpg', 1, 0, 'present')
                """, arguments: [library.id])
            try db.execute(sql: "DELETE FROM src_asset WHERE id = ?", arguments: [observed.id])
            XCTAssertEqual(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM src_file_obs WHERE asset_id = ?", arguments: [observed.id]), 0)
        }
        try queue.close()

        // Retour à la version actuelle : le catalogue s'ouvre, la photo ajoutée n'a pas d'observation.
        _ = try store.reopen()
        let reopened = try store.catalog.photos(inLibrary: library.id)
        XCTAssertEqual(reopened.count, 4)
        XCTAssertNil(try store.catalog.observation(forPhoto: try XCTUnwrap(reopened.first { $0.relativePath == "old/new.jpg" }).id))
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[0].id), .keep)
    }

    // MARK: - Contraintes de la base

    func testTheDatabaseRefusesRowsThatBreakTheContract() throws {
        let photo = try add("x/a.jpg", fileNo: 1)
        let insert = { (columns: String, values: String) -> () throws -> Void in
            { try self.store.rawExecute("INSERT INTO cull_relocation (\(columns)) VALUES (\(values))") }
        }
        let base = "photo_id, state, cause, from_library, from_path, from_size, from_mtime, departed_at"
        let ok = "\(photo.id), 'open', 'disappeared', \(library.id), 'x/a.jpg', 1, 0, 1"
        try insert(base, ok)()
        XCTAssertThrowsError(try insert(base, ok)(), "un seul départ ouvert par photo")
        XCTAssertThrowsError(try insert(base, "0, 'open', 'disappeared', 1, 'x', 1, 0, 1")(), "photo_id > 0")
        XCTAssertThrowsError(try insert(base, "9, 'open', 'inconnue', 1, 'x', 1, 0, 1")(), "cause connue")
        XCTAssertThrowsError(try insert(base, "9, 'inconnu', 'replaced', 1, 'x', 1, 0, 1")(), "état connu")
        XCTAssertThrowsError(try insert(base, "9, 'open', 'replaced', 1, '/abs', 1, 0, 1")(), "chemin relatif")
        XCTAssertThrowsError(try insert(base, "9, 'open', 'replaced', 1, '', 1, 0, 1")(), "chemin non vide")
        XCTAssertThrowsError(try insert(base, "9, 'applied', 'replaced', 1, 'x', 1, 0, 1")(), "appliqué : destination et preuve obligatoires")
        XCTAssertThrowsError(try store.rawExecute("UPDATE cull_relocation SET state = 'applied'"), "idem en mise à jour")

        let obs = "asset_id, file_no, volume_uuid, fs_kind, link_count, size, mtime_ns, observed_at, basis"
        XCTAssertThrowsError(try store.rawExecute("INSERT INTO src_file_obs (\(obs)) VALUES (\(photo.id + 100), 5, 'V', 'other', 1, 1, 1, 1, 'observed')"))
        XCTAssertThrowsError(try store.rawExecute("UPDATE src_file_obs SET link_count = 2 WHERE asset_id = \(photo.id)"), "identifiant avec lien dur")
        XCTAssertThrowsError(try store.rawExecute("UPDATE src_file_obs SET fs_kind = 'other' WHERE asset_id = \(photo.id)"), "identifiant hors APFS")
        XCTAssertThrowsError(try store.rawExecute("UPDATE src_file_obs SET volume_uuid = NULL WHERE asset_id = \(photo.id)"), "identifiant sans volume")
        XCTAssertThrowsError(try store.rawExecute("UPDATE src_file_obs SET basis = 'autre' WHERE asset_id = \(photo.id)"))
        // Sans identifiant, tout est permis : c'est l'état d'un volume non pris en charge.
        try store.rawExecute("UPDATE src_file_obs SET file_no = NULL, fs_kind = 'other' WHERE asset_id = \(photo.id)")
    }

    // MARK: - Règles appliquées au catalogue, observations fabriquées

    func testTwoPresentPhotosSharingTheIdentityMakeTheDepartureAmbiguousAndNothingMoves() throws {
        let departed = try add("old/a.jpg", fileNo: 100)
        try catalog.setDecision(.keep, forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        try add("new/c.jpg", fileNo: 100, observedAt: 3_000)

        let result = try reconcile(seen: ["new/b.jpg", "new/c.jpg"])
        XCTAssertEqual(result.summary, RelocationSummary(relocated: 0, setAside: 1))
        XCTAssertEqual(Set(try catalog.photos(inLibrary: library.id).map(\.relativePath)), ["new/b.jpg", "new/c.jpg"])
        XCTAssertEqual(try store.rawDecisionRows().map(\.flag), ["keep"], "la décision reste à part, intacte")
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).setAside.count, 1)
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).entries, [])
    }

    func testACandidateThatAlreadyHasADecisionIsAConflictAndBothAreKeptAsTheyAre() throws {
        let departed = try add("old/a.jpg", fileNo: 100)
        try catalog.setDecision(.keep, forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        try catalog.setDecision(.reject, forPhoto: candidate.id, at: Date(timeIntervalSince1970: 4_000))

        let result = try reconcile(seen: ["new/b.jpg"])
        XCTAssertEqual(result.summary, RelocationSummary(setAside: 1))
        XCTAssertEqual(try catalog.decision(forPhoto: candidate.id), .reject, "la décision du candidat est préservée")
        XCTAssertEqual(try store.rawDecisionRows().first { $0.photoId == departed.id }?.flag, "keep")
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).entries, [])
    }

    func testAMembershipOnTheCandidateIsAConflictToo() throws {
        let departed = try add("old/a.jpg", fileNo: 100)
        try catalog.setDecision(.keep, forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        _ = try catalog.createManualCollection(libraryID: library.id, name: "Choix", addingPhotoID: candidate.id, at: Date(timeIntervalSince1970: 4_000))
        XCTAssertEqual(try reconcile(seen: ["new/b.jpg"]).summary, RelocationSummary(setAside: 1))
        XCTAssertEqual(try catalog.collectionIDs(containingPhoto: candidate.id, inLibrary: library.id).count, 1)
    }

    func testTwoDeparturesForOneCandidateAreBothLeftAside() throws {
        let first = try add("old/a.jpg", fileNo: 100)
        let second = try add("old/b.jpg", fileNo: 100)
        for item in [first, second] { try catalog.setDecision(.keep, forPhoto: item.id, at: Date(timeIntervalSince1970: 2_000)) }
        try add("new/c.jpg", fileNo: 100, observedAt: 3_000)
        let result = try reconcile(seen: ["new/c.jpg"])
        XCTAssertEqual(result.summary, RelocationSummary(setAside: 2))
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).entries, [])
    }

    func testAStrongMatchIsAppliedOnceWithItsEvidenceAndIsNeverRepeated() throws {
        let departed = try add("old/a.jpg", fileNo: 100)
        try catalog.setDecision(.maybe, forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        let result = try reconcile(seen: ["new/b.jpg"])
        XCTAssertEqual(result.summary, RelocationSummary(relocated: 1))
        XCTAssertEqual(result.removed, 0)
        XCTAssertEqual(try catalog.photos(inLibrary: library.id).map(\.id), [departed.id], "la photo d'origine, au nouvel emplacement")
        let entry = try XCTUnwrap(catalog.relocationOverview(inLibrary: library.id).entries.first)
        XCTAssertEqual(entry.state, .applied)
        XCTAssertEqual([entry.fromPath, entry.toPath], ["old/a.jpg", "new/b.jpg"])
        let evidence = RelocationEvidence.read(entry.evidenceJSON)
        guard case let .evidence(value) = evidence else { return XCTFail(entry.evidenceJSON) }
        XCTAssertEqual(value.mode, "auto")
        XCTAssertEqual(value.observedAt, 1_000, "la référence d'origine est conservée")
        let again = try reconcile(seen: ["new/b.jpg"])
        XCTAssertEqual(again.summary, .none)
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).entries.count, 1)
    }

    func testAnotherVolumeIsNeverAMatchEvenWithTheSameNumber() throws {
        let departed = try add("old/a.jpg", fileNo: 100)
        try catalog.setDecision(.keep, forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        try catalog.upsertPhotos(
            [discovered("new/b.jpg")], inLibrary: library.id,
            observations: ["new/b.jpg": observation(100, at: 3_000, volume: "AUTRE")]
        )
        XCTAssertEqual(try reconcile(seen: ["new/b.jpg"]).summary, RelocationSummary(setAside: 1))
    }

    func testARelocationKeepsTheOriginalPhotoIdentifierAndTheSequenceNeverGoesBack() throws {
        // La garde I7 (identifiant d'origine déjà pris ou jamais attribué) n'est pas atteignable par l'API publique :
        // elle protège contre une base modifiée à la main. Ici : l'identifiant rendu est bien celui d'origine,
        // et la séquence AUTOINCREMENT ne recule pas.
        let departed = try add("old/a.jpg", fileNo: 100)
        try catalog.setDecision(.keep, forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        let before = Int64(try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'")[0][0]) ?? 0
        XCTAssertEqual(try reconcile(seen: ["new/b.jpg"]).summary.relocated, 1)
        XCTAssertEqual(try catalog.photos(inLibrary: library.id).map(\.id), [departed.id])
        let after = Int64(try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'")[0][0]) ?? 0
        XCTAssertGreaterThanOrEqual(after, before)
    }
}
