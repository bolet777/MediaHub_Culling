import Foundation
import GRDB

// Slice 006 : personnes lues dans les métadonnées, dans le catalogue privé. Deux tables de la famille
// `src_` (`src_person`, `src_person_read`), recalculables, rangées **dans la transaction** de
// `writeKeywordRead`. Aucune géométrie de zone n'est rangée (aucun usage dans cette slice).

extension Catalog {
    // MARK: - Migration v6

    static func createPeopleTables(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE src_person_read (
                asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE,
                unnamed_faces INTEGER NOT NULL CHECK (unnamed_faces >= 0),
                invalid_regions INTEGER NOT NULL CHECK (invalid_regions >= 0),
                regions_not_interpreted INTEGER NOT NULL CHECK (regions_not_interpreted IN (0, 1)),
                mwg_names_unsupported INTEGER NOT NULL CHECK (mwg_names_unsupported IN (0, 1)),
                read_at REAL NOT NULL
            );
            CREATE TABLE src_person (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                container TEXT NOT NULL CHECK (container IN ('image', 'sidecar')),
                schema TEXT NOT NULL CHECK (schema IN ('mwg', 'mp', 'iptc')),
                ord INTEGER NOT NULL CHECK (ord >= 0),
                name_key TEXT NOT NULL CHECK (length(name_key) > 0),
                display_name TEXT NOT NULL CHECK (length(display_name) > 0),
                region TEXT NOT NULL CHECK (region IN ('valid', 'invalid', 'none')),
                CHECK (schema <> 'iptc' OR region = 'none'),
                PRIMARY KEY (asset_id, container, schema, ord)
            );
            CREATE INDEX src_person_by_key ON src_person(name_key, asset_id);
            """)
    }

    // MARK: - Écriture (appelée dans la transaction de `writeKeywordRead`)

    /// Valide, avant toute écriture, que les noms viennent de sources utilisables.
    static func validatePeople(_ read: PhotoKeywordRead) throws {
        guard let people = read.people else { return }
        if people.people.contains(where: { $0.container == .image }), read.imageStatus != .read {
            throw KeywordCatalogError.invalidRead("noms de personnes d'une image non lue")
        }
        if people.people.contains(where: { $0.container == .sidecar }),
           !read.sidecars.contains(where: { $0.state == .ok }) {
            throw KeywordCatalogError.invalidRead("noms de personnes d'un sidecar qui n'est pas retenu")
        }
        if people.people.contains(where: { $0.schema == .iptc && $0.region != nil }) {
            throw KeywordCatalogError.invalidRead("zone sur un nom de PersonInImage")
        }
    }

    static func writePeople(_ read: PhotoKeywordRead, photoID: Int64, db: Database) throws {
        for table in ["src_person", "src_person_read"] {
            try db.execute(sql: "DELETE FROM \(table) WHERE asset_id = ?", arguments: [photoID])
        }
        // Sans personnes (appelant qui ne les lit pas) : rien n'est rangé, la photo reste « à lire ».
        guard let people = read.people else { return }
        let consolidation = PeopleConsolidator.consolidate(people)
        try db.execute(sql: """
            INSERT INTO src_person_read
                (asset_id, unnamed_faces, invalid_regions, regions_not_interpreted, mwg_names_unsupported, read_at)
            VALUES (?, ?, ?, ?, ?, ?)
            """, arguments: [
                photoID, consolidation.unnamedFaces, consolidation.invalidRegions,
                consolidation.regionsNotInterpreted ? 1 : 0, consolidation.mwgNamesUnsupported ? 1 : 0,
                read.readAt.timeIntervalSince1970,
            ])
        for person in consolidation.people {
            try db.execute(sql: """
                INSERT OR REPLACE INTO src_person (asset_id, container, schema, ord, name_key, display_name, region)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    photoID, person.container.rawValue, person.schema.rawValue, person.ord,
                    person.nameKey, person.displayName, person.region.rawValue,
                ])
        }
    }

    // MARK: - Lecture d'une photo

    public func peopleInfo(forPhoto photoID: Int64) throws -> PhotoPeopleInfo {
        try pool.read { db in try Self.fetchPeopleInfo(photoID: photoID, db: db) }
    }

    static func fetchPeopleInfo(photoID: Int64, db: Database) throws -> PhotoPeopleInfo {
        guard let read = try Row.fetchOne(
            db, sql: "SELECT * FROM src_person_read WHERE asset_id = ?", arguments: [photoID]
        ), let meta = try Row.fetchOne(
            db, sql: "SELECT image_status FROM src_meta WHERE asset_id = ?", arguments: [photoID]
        ) else { return .pending }
        let sidecars = try Row.fetchAll(
            db, sql: "SELECT * FROM src_sidecar WHERE asset_id = ? ORDER BY rel_path", arguments: [photoID]
        ).compactMap { row -> SidecarRecord? in
            guard let naming = SidecarNaming(rawValue: row["naming"]),
                  let state = SidecarState(rawValue: row["state"]) else { return nil }
            return SidecarRecord(
                relativePath: row["rel_path"], naming: naming, size: row["size"], mtime: row["mtime"], state: state
            )
        }
        let rows = try Row.fetchAll(
            db, sql: "SELECT * FROM src_person WHERE asset_id = ? ORDER BY schema, container, ord", arguments: [photoID]
        ).compactMap { row -> ConsolidatedPerson? in
            guard let container = KeywordContainer(rawValue: row["container"]),
                  let schema = PersonSchema(rawValue: row["schema"]),
                  let region = PersonRegionState(rawValue: row["region"]) else { return nil }
            return ConsolidatedPerson(
                container: container, schema: schema, ord: row["ord"],
                nameKey: row["name_key"], displayName: row["display_name"], region: region
            )
        }
        return PhotoPeopleInfo.resolve(
            imageStatus: ImageMetadataStatus(rawValue: meta["image_status"]) ?? .unreadable,
            sidecars: sidecars, rows: rows,
            unnamedFaces: read["unnamed_faces"], invalidRegions: read["invalid_regions"],
            regionsNotInterpreted: (read["regions_not_interpreted"] as Int) == 1,
            mwgNamesUnsupported: (read["mwg_names_unsupported"] as Int) == 1
        )
    }

    public func observePeopleInfo(
        forPhoto photoID: Int64,
        onChange: @escaping @MainActor (PhotoPeopleInfo) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchPeopleInfo(photoID: photoID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { info in MainActor.assumeIsolated { onChange(info) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Liste de la bibliothèque

    /// Une personne par forme de comparaison, avec l'orthographe la plus fréquente (par photo) et le
    /// nombre de **photos** (`COUNT(DISTINCT asset_id)`), triées par nombre décroissant puis nom.
    public func people(inLibrary libraryId: Int64) throws -> [LibraryPerson] {
        try pool.read { db in try Self.fetchLibraryPeople(libraryId: libraryId, db: db) }
    }

    static func fetchLibraryPeople(libraryId: Int64, db: Database) throws -> [LibraryPerson] {
        var counts: [String: Int] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT p.name_key AS key, COUNT(DISTINCT p.asset_id) AS n
            FROM src_person p JOIN src_asset a ON a.id = p.asset_id
            WHERE a.root_id = ? GROUP BY p.name_key
            """, arguments: [libraryId]) {
            counts[row["key"]] = row["n"]
        }
        var variants: [String: [[String]: Int]] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT p.name_key AS key, p.display_name AS display, COUNT(DISTINCT p.asset_id) AS n
            FROM src_person p JOIN src_asset a ON a.id = p.asset_id
            WHERE a.root_id = ? GROUP BY p.name_key, p.display_name
            """, arguments: [libraryId]) {
            variants[row["key"], default: [:]][[row["display"] as String]] = row["n"]
        }
        return LibraryPerson.sort(counts.map { key, count in
            LibraryPerson(
                nameKey: key,
                displayName: KeywordConsolidator.preferred(variants[key] ?? [[key]: 1])[0],
                photoCount: count
            )
        })
    }

    public func observePeople(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor ([LibraryPerson]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchLibraryPeople(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { people in MainActor.assumeIsolated { onChange(people) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Vue d'une personne

    /// **La** requête de la vue d'une personne : même ensemble que le nombre de sa ligne, ordre de la grille.
    static let personPhotoIDsSQL = """
        SELECT a.id FROM src_asset a
        WHERE a.root_id = ? AND EXISTS (SELECT 1 FROM src_person p WHERE p.asset_id = a.id AND p.name_key = ?)
        ORDER BY a.rel_path COLLATE NOCASE, a.rel_path
        """

    public func photoIDs(inLibrary libraryId: Int64, withPerson nameKey: String) throws -> [Int64] {
        try pool.read { db in try Int64.fetchAll(db, sql: Self.personPhotoIDsSQL, arguments: [libraryId, nameKey]) }
    }

    public func observePhotoIDs(
        inLibrary libraryId: Int64, withPerson nameKey: String,
        onChange: @escaping @MainActor ([Int64]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Int64.fetchAll(db, sql: Self.personPhotoIDsSQL, arguments: [libraryId, nameKey]) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { ids in MainActor.assumeIsolated { onChange(ids) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Limites

    public func peopleReadLimits(inLibrary libraryId: Int64) throws -> PeopleReadLimits {
        try pool.read { db in try Self.fetchPeopleReadLimits(libraryId: libraryId, db: db) }
    }

    static func fetchPeopleReadLimits(libraryId: Int64, db: Database) throws -> PeopleReadLimits {
        let incomplete = try Int.fetchOne(db, sql: """
            SELECT COUNT(*) FROM src_person_read r JOIN src_asset a ON a.id = r.asset_id
            WHERE a.root_id = ? AND (r.regions_not_interpreted = 1 OR r.mwg_names_unsupported = 1)
            """, arguments: [libraryId]) ?? 0
        let unread = try Int.fetchOne(db, sql: """
            SELECT COUNT(*) FROM src_person_read r
            JOIN src_asset a ON a.id = r.asset_id
            JOIN src_meta m ON m.asset_id = r.asset_id
            WHERE a.root_id = ?
              AND NOT EXISTS (SELECT 1 FROM src_person p WHERE p.asset_id = r.asset_id)
              AND (m.image_status <> 'read'
                   OR EXISTS (SELECT 1 FROM src_sidecar s WHERE s.asset_id = r.asset_id AND s.state = 'unreadable'))
            """, arguments: [libraryId]) ?? 0
        return PeopleReadLimits(photosUnread: unread, photosPotentiallyIncomplete: incomplete)
    }

    public func observePeopleReadLimits(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor (PeopleReadLimits) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchPeopleReadLimits(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { limits in MainActor.assumeIsolated { onChange(limits) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Photos à lire

    /// Photos de la bibliothèque dont les personnes n'ont jamais été lues (aucune ligne `src_person_read`).
    static func fetchPhotoIDsWithoutPeopleRead(libraryId: Int64, db: Database) throws -> Set<Int64> {
        Set(try Int64.fetchAll(db, sql: """
            SELECT a.id FROM src_asset a
            WHERE a.root_id = ? AND NOT EXISTS (SELECT 1 FROM src_person_read r WHERE r.asset_id = a.id)
            """, arguments: [libraryId]))
    }
}
