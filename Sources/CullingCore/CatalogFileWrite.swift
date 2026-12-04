import Foundation
import GRDB

extension Catalog {
    static func createFileWriteTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_file_write (
                asset_id INTEGER PRIMARY KEY,
                kind TEXT NOT NULL CHECK (kind IN ('local', 'pending', 'verified', 'failed')),
                failure_reason TEXT CHECK (
                    failure_reason IS NULL OR failure_reason IN (
                        'formatRefused', 'externalChange', 'preservation', 'unreadable', 'interrupted', 'access'
                    )
                ),
                stars INTEGER CHECK (stars IS NULL OR stars BETWEEN 1 AND 5),
                requested_clear INTEGER NOT NULL CHECK (requested_clear IN (0, 1)),
                backup_name TEXT,
                written_sha256 TEXT,
                temp_name TEXT,
                intent TEXT NOT NULL DEFAULT 'write' CHECK (intent IN ('write', 'restore')),
                size INTEGER,
                mtime_ns INTEGER,
                content_sha256 TEXT,
                updated_at REAL NOT NULL,
                CHECK (
                    (kind = 'failed' AND failure_reason IS NOT NULL)
                    OR (kind != 'failed' AND failure_reason IS NULL)
                )
            );
            """)
    }

    /// Signet d'écriture. La colonne `bookmark` n'est pas touchée.
    public func updateWriteBookmark(_ bookmark: Data, forLibrary id: Int64) throws {
        guard !bookmark.isEmpty else { throw CatalogError.emptyBookmark }
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_root WHERE id = ?", arguments: [id]) != nil
            else { throw CatalogError.libraryNotFound }
            try db.execute(
                sql: "UPDATE src_root SET write_bookmark = ? WHERE id = ?",
                arguments: [bookmark, id]
            )
        }
    }

    public func fileWrites(inLibrary libraryID: Int64) throws -> [Int64: FileWriteRecord] {
        try pool.read { db in try Self.fetchFileWrites(libraryID: libraryID, db: db) }
    }

    public func pendingFileWrites(inLibrary libraryID: Int64) throws -> [FileWriteRecord] {
        try pool.read { db in
            try Row.fetchAll(db, sql: """
                SELECT w.* FROM cull_file_write w
                JOIN src_asset a ON a.id = w.asset_id
                WHERE a.root_id = ? AND w.kind = 'pending'
                ORDER BY w.asset_id
                """, arguments: [libraryID]).map(Self.fileWrite(from:))
        }
    }

    public func observeFileWrites(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64: FileWriteRecord]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchFileWrites(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { writes in MainActor.assumeIsolated { onChange(writes) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Pose l'état. `adoption` réécrit la taille, la date et l'observation de la même photo.
    /// Les décisions, appartenances, notes locales et indicateurs ne sont pas touchés.
    public func recordFileWrite(
        assetID: Int64,
        kind: FileWriteKind,
        failure: FileWriteFailure?,
        stars: Int?,
        requestedClear: Bool,
        backupName: String?,
        writtenSHA256: String?,
        contentSHA256: String?,
        adoption: FileWriteAdoption?,
        imageToken: ExternalRatingToken?,
        intent: FileWriteIntent = .write,
        at date: Date = Date()
    ) throws {
        let storedKind: FileWriteKind = kind == .failed && failure == nil ? .failed : kind
        let storedFailure: FileWriteFailure? = storedKind == .failed ? (failure ?? .unreadable) : nil
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [assetID]) != nil
            else { return }
            try db.execute(sql: """
                INSERT INTO cull_file_write (
                    asset_id, kind, failure_reason, stars, requested_clear, backup_name,
                    written_sha256, temp_name, intent, size, mtime_ns, content_sha256, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?)
                ON CONFLICT(asset_id) DO UPDATE SET
                    kind = excluded.kind,
                    failure_reason = excluded.failure_reason,
                    stars = excluded.stars,
                    requested_clear = excluded.requested_clear,
                    backup_name = excluded.backup_name,
                    written_sha256 = excluded.written_sha256,
                    intent = excluded.intent,
                    size = COALESCE(excluded.size, cull_file_write.size),
                    mtime_ns = COALESCE(excluded.mtime_ns, cull_file_write.mtime_ns),
                    content_sha256 = excluded.content_sha256,
                    updated_at = excluded.updated_at
                """, arguments: [
                    assetID, storedKind.rawValue, storedFailure?.rawValue, stars, requestedClear ? 1 : 0,
                    backupName, writtenSHA256, intent.rawValue,
                    adoption?.size, adoption.map { $0.observation.mtimeNs },
                    contentSHA256, date.timeIntervalSince1970,
                ])
            if let adoption {
                try db.execute(
                    sql: "UPDATE src_asset SET size = ?, mtime = ? WHERE id = ?",
                    arguments: [adoption.size, adoption.modifiedAt.timeIntervalSince1970, assetID]
                )
                try Self.writeObservation(adoption.observation, assetID: assetID, db: db)
            }
            if let imageToken {
                let existing = try Row.fetchOne(
                    db, sql: "SELECT sidecar_token, sidecar_failed FROM src_file_rating WHERE asset_id = ?",
                    arguments: [assetID]
                )
                let sidecarCode: String? = existing?["sidecar_token"]
                let sidecarFailed: Int64 = existing?["sidecar_failed"] ?? 0
                try Self.storeFileRating(
                    FileRatingRead(
                        imageToken: imageToken, imageFailed: false,
                        sidecarToken: sidecarCode.flatMap(ExternalRatingToken.init(code:)),
                        sidecarFailed: sidecarFailed != 0
                    ),
                    photoID: assetID, readAt: date, db: db
                )
            }
        }
    }

    /// Enregistre le nom exact du temporaire de cette écriture. Ne crée pas le fichier.
    public func noteFileWriteTemporary(assetID: Int64, name: String) throws {
        guard FileWriteTemporary.isJournalName(name) else { throw CatalogError.invalidRelativePath(name) }
        try pool.write { db in
            try db.execute(
                sql: "UPDATE cull_file_write SET temp_name = ? WHERE asset_id = ? AND kind = 'pending'",
                arguments: [name, assetID]
            )
            if db.changesCount != 1 { throw CatalogError.libraryNotFound }
        }
    }

    static func fetchFileWrites(libraryID: Int64, db: Database) throws -> [Int64: FileWriteRecord] {
        var result: [Int64: FileWriteRecord] = [:]
        let rows = try Row.fetchAll(db, sql: """
            SELECT w.* FROM cull_file_write w
            JOIN src_asset a ON a.id = w.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryID])
        for row in rows {
            let record = fileWrite(from: row)
            result[record.assetID] = record
        }
        return result
    }

    static func fileWrite(from row: Row) -> FileWriteRecord {
        let clear: Int64 = row["requested_clear"]
        let stars: Int64? = row["stars"]
        let size: Int64? = row["size"]
        let mtime: Int64? = row["mtime_ns"]
        return FileWriteRecord(
            assetID: row["asset_id"],
            kind: FileWriteKind(rawValue: row["kind"]) ?? .failed,
            failureReason: (row["failure_reason"] as String?).flatMap(FileWriteFailure.init(rawValue:)),
            stars: stars.map { Int($0) },
            requestedClear: clear != 0,
            backupName: row["backup_name"],
            writtenSHA256: row["written_sha256"],
            contentSHA256: row["content_sha256"],
            tempName: row["temp_name"],
            intent: (row["intent"] as String?).flatMap(FileWriteIntent.init(rawValue:)) ?? .write,
            adoptedSize: size,
            adoptedMTimeNs: mtime,
            updatedAt: Date(timeIntervalSince1970: row["updated_at"])
        )
    }
}
