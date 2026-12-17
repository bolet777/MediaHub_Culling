import Foundation
import GRDB

// Slice 080 : jour de prise de vue lu dans l'image, `src_capture`. Donnée `src_` recalculable, rangée **dans la
// transaction** de la lecture des mots-clés (`storeKeywordRead`). Pas de ligne : photo pas encore lue pour sa date.

/// Slice 081 : jours de prise de vue d'une bibliothèque, pour le filtre de date. Une photo absente des deux n'a
/// pas encore été lue pour sa date.
public struct CaptureDaySnapshot: Sendable, Equatable {
    /// Photos datées et leur jour.
    public var days: [Int64: CaptureDay]
    /// Photos lues sans jour utilisable (sans date ou illisibles).
    public var readWithoutDay: Set<Int64>
    /// Slice 083 : parmi elles, celles rangées dans un dossier `AAAA/MM` (hors 1970), et leur mois. Calculé depuis
    /// le chemin relatif, jamais stocké.
    public var folderMonths: [Int64: FolderMonth]

    public init(
        days: [Int64: CaptureDay] = [:], readWithoutDay: Set<Int64> = [], folderMonths: [Int64: FolderMonth] = [:]
    ) {
        self.days = days
        self.readWithoutDay = readWithoutDay
        self.folderMonths = folderMonths
    }

    /// Le jour EXIF, sinon le mois du dossier ; `nil` : sans date, ou pas encore lue.
    public func date(of photoID: Int64) -> PhotoCaptureDate? {
        if let day = days[photoID] { return .day(day) }
        return folderMonths[photoID].map(PhotoCaptureDate.folderMonth)
    }
}

/// Nombre de photos d'une bibliothèque par état de lecture de la date.
public struct CaptureSummary: Sendable, Equatable {
    public var dated: Int
    public var undated: Int
    public var unreadable: Int
    /// Photos sans ligne `src_capture` : pas encore lues pour leur date.
    public var unread: Int

    public init(dated: Int = 0, undated: Int = 0, unreadable: Int = 0, unread: Int = 0) {
        self.dated = dated
        self.undated = undated
        self.unreadable = unreadable
        self.unread = unread
    }
}

extension Catalog {
    // MARK: - Migration v24

    static func createCaptureTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE src_capture (
                asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE,
                status TEXT NOT NULL CHECK (status IN ('dated', 'undated', 'unreadable')),
                capture_day TEXT,
                source TEXT CHECK (source IN ('original', 'digitized')),
                CHECK ((status = 'dated') = (capture_day IS NOT NULL)),
                CHECK ((status = 'dated') = (source IS NOT NULL))
            );
            """)
    }

    // MARK: - Écriture (dans la transaction de `storeKeywordRead`)

    static func validateCapture(_ read: PhotoKeywordRead) throws {
        if case .dated = read.capture, read.imageStatus == .unreadable {
            throw KeywordCatalogError.invalidRead("date d'une image non lue")
        }
    }

    /// Remplace la ligne de la photo. Sans date lue (`capture == nil`, appelant qui ne la lit pas) : aucune ligne,
    /// la photo reste « à lire » pour sa date, comme pour ses personnes (slice 006).
    static func writeCapture(_ read: PhotoKeywordRead, photoID: Int64, db: Database) throws {
        try db.execute(sql: "DELETE FROM src_capture WHERE asset_id = ?", arguments: [photoID])
        guard let capture = read.capture else { return }
        let row: (status: String, day: String?, source: String?)
        switch capture {
        case let .dated(day, source): row = ("dated", day.isoText, source.rawValue)
        case .undated: row = ("undated", nil, nil)
        case .unreadable: row = ("unreadable", nil, nil)
        }
        try db.execute(
            sql: "INSERT INTO src_capture (asset_id, status, capture_day, source) VALUES (?, ?, ?, ?)",
            arguments: [photoID, row.status, row.day, row.source]
        )
    }

    /// Photos de la bibliothèque sans ligne `src_capture`.
    static func fetchPhotoIDsWithoutCapture(libraryId: Int64, db: Database) throws -> Set<Int64> {
        Set(try Int64.fetchAll(db, sql: """
            SELECT a.id FROM src_asset a
            WHERE a.root_id = ? AND NOT EXISTS (SELECT 1 FROM src_capture c WHERE c.asset_id = a.id)
            """, arguments: [libraryId]))
    }

    // MARK: - Lecture

    /// Lecture rangée pour une photo ; `nil` si elle n'a pas encore été lue pour sa date.
    public func captureRead(forPhoto photoID: Int64) throws -> CaptureRead? {
        try pool.read { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT status, capture_day, source FROM src_capture WHERE asset_id = ?", arguments: [photoID]
            ) else { return nil }
            return Self.captureRead(from: row)
        }
    }

    /// Slice 082 : la lecture rangée d'**une** photo, pour la ligne d'info de l'inspecteur, tenue à jour pendant la
    /// lecture (`nil` : pas encore lue). Lecture hors du thread principal, livrée sur lui.
    public func observeCaptureRead(
        forPhoto photoID: Int64,
        onChange: @escaping @MainActor (CaptureRead?) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db -> CaptureRead? in
                guard let row = try Row.fetchOne(
                    db, sql: "SELECT status, capture_day, source FROM src_capture WHERE asset_id = ?",
                    arguments: [photoID]
                ) else { return nil }
                return Self.captureRead(from: row)
            }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { read in MainActor.assumeIsolated { onChange(read) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Jour de prise de vue des photos datées de la bibliothèque.
    public func captureDays(inLibrary libraryId: Int64) throws -> [Int64: CaptureDay] {
        try pool.read { db in try Self.fetchCaptureDaySnapshot(libraryId: libraryId, db: db).days }
    }

    /// Slice 081 : les jours du filtre de date, tenus à jour pendant la lecture. Lecture hors du thread principal,
    /// livrée sur lui.
    public func observeCaptureDays(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor (CaptureDaySnapshot) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchCaptureDaySnapshot(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { snapshot in MainActor.assumeIsolated { onChange(snapshot) } }
        )
        return CatalogSubscription(cancellable)
    }

    static func fetchCaptureDaySnapshot(libraryId: Int64, db: Database) throws -> CaptureDaySnapshot {
        var snapshot = CaptureDaySnapshot()
        for row in try Row.fetchAll(db, sql: """
            SELECT c.asset_id, c.status, c.capture_day,
                   CASE WHEN c.status = 'dated' THEN NULL ELSE a.rel_path END AS rel_path
            FROM src_capture c JOIN src_asset a ON a.id = c.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryId]) {
            let id: Int64 = row["asset_id"]
            if row["status"] as String == "dated", let text: String = row["capture_day"],
               let day = CaptureDay(isoText: text) {
                snapshot.days[id] = day
            } else {
                snapshot.readWithoutDay.insert(id)
                if let path: String = row["rel_path"], let month = FolderMonth.of(relativePath: path) {
                    snapshot.folderMonths[id] = month
                }
            }
        }
        return snapshot
    }

    public func captureSummary(inLibrary libraryId: Int64) throws -> CaptureSummary {
        try pool.read { db in
            var summary = CaptureSummary()
            for row in try Row.fetchAll(db, sql: """
                SELECT c.status AS status, COUNT(*) AS n FROM src_asset a
                LEFT JOIN src_capture c ON c.asset_id = a.id
                WHERE a.root_id = ? GROUP BY c.status
                """, arguments: [libraryId]) {
                let count: Int = row["n"]
                switch row["status"] as String? {
                case "dated": summary.dated = count
                case "undated": summary.undated = count
                case "unreadable": summary.unreadable = count
                default: summary.unread = count
                }
            }
            return summary
        }
    }

    private static func captureRead(from row: Row) -> CaptureRead? {
        switch row["status"] as String {
        case "dated":
            guard let day = CaptureDay(isoText: row["capture_day"]),
                  let source = CaptureDaySource(rawValue: row["source"]) else { return nil }
            return .dated(day, source)
        case "undated": return .undated
        case "unreadable": return .unreadable
        default: return nil
        }
    }
}
