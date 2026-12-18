import Foundation
import GRDB

// Slice 085 : position GPS lue dans l'image, `src_location`. Donnée `src_` recalculable, rangée **dans la
// transaction** de la lecture des mots-clés (`storeKeywordRead`), comme la date (080). Pas de ligne : photo pas
// encore lue pour sa position.

/// Nombre de photos d'une bibliothèque par état de lecture de la position.
public struct LocationSummary: Sendable, Equatable {
    public var located: Int
    public var unlocated: Int
    public var unreadable: Int
    /// Photos sans ligne `src_location` : pas encore lues pour leur position.
    public var unread: Int

    public init(located: Int = 0, unlocated: Int = 0, unreadable: Int = 0, unread: Int = 0) {
        self.located = located
        self.unlocated = unlocated
        self.unreadable = unreadable
        self.unread = unread
    }
}

/// Slice 087 : positions d'une bibliothèque, pour le filtre « Photos du même lieu ».
public struct LocationSnapshot: Sendable, Equatable {
    /// Photos avec une position.
    public var positions: [Int64: GPSPosition]
    /// Photos lues sans position utilisable (sans GPS ou illisibles).
    public var readWithoutPosition: Set<Int64>

    public init(positions: [Int64: GPSPosition] = [:], readWithoutPosition: Set<Int64> = []) {
        self.positions = positions
        self.readWithoutPosition = readWithoutPosition
    }
}

extension Catalog {
    // MARK: - Migration v25

    static func createLocationTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE src_location (
                asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE,
                status TEXT NOT NULL CHECK (status IN ('located', 'unlocated', 'unreadable')),
                latitude REAL CHECK (latitude BETWEEN -90 AND 90),
                longitude REAL CHECK (longitude BETWEEN -180 AND 180),
                CHECK ((status = 'located') = (latitude IS NOT NULL)),
                CHECK ((status = 'located') = (longitude IS NOT NULL)),
                CHECK (NOT (latitude = 0 AND longitude = 0))
            );
            """)
    }

    // MARK: - Écriture (dans la transaction de `storeKeywordRead`)

    static func validateLocation(_ read: PhotoKeywordRead) throws {
        if case .located = read.location, read.imageStatus == .unreadable {
            throw KeywordCatalogError.invalidRead("position d'une image non lue")
        }
    }

    /// Remplace la ligne de la photo. Sans position lue (`location == nil`, appelant qui ne la lit pas) : aucune
    /// ligne, la photo reste « à lire » pour sa position.
    static func writeLocation(_ read: PhotoKeywordRead, photoID: Int64, db: Database) throws {
        try db.execute(sql: "DELETE FROM src_location WHERE asset_id = ?", arguments: [photoID])
        guard let location = read.location else { return }
        let row: (status: String, latitude: Double?, longitude: Double?)
        switch location {
        case let .located(position): row = ("located", position.latitude, position.longitude)
        case .unlocated: row = ("unlocated", nil, nil)
        case .unreadable: row = ("unreadable", nil, nil)
        }
        try db.execute(
            sql: "INSERT INTO src_location (asset_id, status, latitude, longitude) VALUES (?, ?, ?, ?)",
            arguments: [photoID, row.status, row.latitude, row.longitude]
        )
    }

    /// Photos de la bibliothèque à relire une fois parce qu'une donnée lue n'a jamais été rangée : date (080) ou
    /// position (085).
    static func fetchPhotoIDsWithoutCaptureOrLocation(libraryId: Int64, db: Database) throws -> Set<Int64> {
        try fetchPhotoIDsWithoutCapture(libraryId: libraryId, db: db)
            .union(Int64.fetchAll(db, sql: """
                SELECT a.id FROM src_asset a
                WHERE a.root_id = ? AND NOT EXISTS (SELECT 1 FROM src_location l WHERE l.asset_id = a.id)
                """, arguments: [libraryId]))
    }

    // MARK: - Lecture

    private static let locationSQL = "SELECT status, latitude, longitude FROM src_location WHERE asset_id = ?"

    /// Lecture rangée pour une photo ; `nil` si elle n'a pas encore été lue pour sa position.
    public func locationRead(forPhoto photoID: Int64) throws -> LocationRead? {
        try pool.read { db in
            try Row.fetchOne(db, sql: Self.locationSQL, arguments: [photoID]).flatMap(Self.locationRead(from:))
        }
    }

    /// La lecture rangée d'**une** photo, pour la ligne de coordonnées de l'inspecteur, tenue à jour pendant la
    /// lecture (`nil` : pas encore lue). Lecture hors du thread principal, livrée sur lui.
    public func observeLocationRead(
        forPhoto photoID: Int64,
        onChange: @escaping @MainActor (LocationRead?) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db -> LocationRead? in
                try Row.fetchOne(db, sql: Self.locationSQL, arguments: [photoID]).flatMap(Self.locationRead(from:))
            }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { read in MainActor.assumeIsolated { onChange(read) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Slice 087 : positions de la bibliothèque, tenues à jour pendant la lecture. Lecture hors du thread principal,
    /// livrée sur lui. N'est démarrée que pendant qu'un critère de lieu est posé.
    public func observeLocations(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor (LocationSnapshot) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchLocationSnapshot(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { snapshot in MainActor.assumeIsolated { onChange(snapshot) } }
        )
        return CatalogSubscription(cancellable)
    }

    public func locationSnapshot(inLibrary libraryId: Int64) throws -> LocationSnapshot {
        try pool.read { db in try Self.fetchLocationSnapshot(libraryId: libraryId, db: db) }
    }

    static func fetchLocationSnapshot(libraryId: Int64, db: Database) throws -> LocationSnapshot {
        var snapshot = LocationSnapshot()
        for row in try Row.fetchAll(db, sql: """
            SELECT l.asset_id, l.status, l.latitude, l.longitude
            FROM src_location l JOIN src_asset a ON a.id = l.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryId]) {
            let id: Int64 = row["asset_id"]
            if let read = Self.locationRead(from: row), let position = read.position {
                snapshot.positions[id] = position
            } else {
                snapshot.readWithoutPosition.insert(id)
            }
        }
        return snapshot
    }

    public func locationSummary(inLibrary libraryId: Int64) throws -> LocationSummary {
        try pool.read { db in
            var summary = LocationSummary()
            for row in try Row.fetchAll(db, sql: """
                SELECT l.status AS status, COUNT(*) AS n FROM src_asset a
                LEFT JOIN src_location l ON l.asset_id = a.id
                WHERE a.root_id = ? GROUP BY l.status
                """, arguments: [libraryId]) {
                let count: Int = row["n"]
                switch row["status"] as String? {
                case "located": summary.located = count
                case "unlocated": summary.unlocated = count
                case "unreadable": summary.unreadable = count
                default: summary.unread = count
                }
            }
            return summary
        }
    }

    private static func locationRead(from row: Row) -> LocationRead? {
        switch row["status"] as String {
        case "located":
            guard let latitude: Double = row["latitude"], let longitude: Double = row["longitude"],
                  let position = GPSPosition(latitude: latitude, longitude: longitude) else { return nil }
            return .located(position)
        case "unlocated": return .unlocated
        case "unreadable": return .unreadable
        default: return nil
        }
    }
}
