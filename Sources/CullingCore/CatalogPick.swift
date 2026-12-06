import Foundation
import GRDB

/// Lecture à ranger. `size` et `mtime` sont ceux du catalogue au moment du plan :
/// s'ils ont bougé, la lecture est périmée et n'écrit rien.
public struct PickReadApply: Equatable, Sendable {
    public var assetID: Int64
    public var kind: PickReadKind
    public var size: Int64
    public var mtime: Double

    public init(assetID: Int64, kind: PickReadKind, size: Int64, mtime: Double) {
        self.assetID = assetID
        self.kind = kind
        self.size = size
        self.mtime = mtime
    }
}

public struct PickApplyCounts: Equatable, Sendable {
    public var applied: Int
    public var stale: Int

    public init(applied: Int, stale: Int) {
        self.applied = applied
        self.stale = stale
    }
}

/// État montré pour une photo. La décision affichée reste `cull_decision`.
public struct PickPhotoStatus: Equatable, Sendable {
    public var relation: PickRelation
    public var fileLabel: PickFileLabel?
    public var failure: String?

    public init(relation: PickRelation, fileLabel: PickFileLabel?, failure: String?) {
        self.relation = relation
        self.fileLabel = fileLabel
        self.failure = failure
    }
}

public struct PickAttention: Equatable, Sendable {
    public var conflicts: Int
    public var writeFailures: Int

    public init(conflicts: Int = 0, writeFailures: Int = 0) {
        self.conflicts = conflicts
        self.writeFailures = writeFailures
    }
}

extension Catalog {
    static func createPickTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_pick_sync (
                asset_id INTEGER PRIMARY KEY,
                base_label TEXT CHECK (
                    base_label IS NULL OR base_label IN ('absent','0','1','2','3','invalid')
                ),
                base_decision TEXT CHECK (
                    base_decision IS NULL OR base_decision IN ('keep','maybe','reject')
                ),
                file_label TEXT CHECK (
                    file_label IS NULL OR file_label IN ('absent','0','1','2','3','invalid')
                ),
                relation TEXT NOT NULL CHECK (relation IN (
                    'synced','offerWrite','conflict','invalid','unsupported',
                    'unreadable','needsWrite','writeFailed'
                )),
                failure TEXT CHECK (
                    failure IS NULL OR failure IN (
                        'formatRefused','externalChange','preservation','unreadable','interrupted','access'
                    )
                ),
                observed_size INTEGER,
                observed_mtime REAL,
                read_at REAL,
                updated_at REAL NOT NULL,
                CHECK (
                    (relation = 'writeFailed' AND failure IS NOT NULL)
                    OR (relation != 'writeFailed' AND failure IS NULL)
                )
            );
            """)
    }

    public func pickRows(inLibrary libraryID: Int64) throws -> [PickAssetRow] {
        try pool.read { db in
            try Row.fetchAll(db, sql: """
                SELECT a.id AS id, a.ext AS ext, a.size AS size, a.mtime AS mtime, a.state AS state,
                       a.rel_path AS rel_path, p.asset_id AS synced,
                       p.observed_size AS observed_size, p.observed_mtime AS observed_mtime,
                       p.relation AS relation
                FROM src_asset a
                LEFT JOIN cull_pick_sync p ON p.asset_id = a.id
                WHERE a.root_id = ?
                ORDER BY a.id
                """, arguments: [libraryID]).map(Self.pickRow(from:))
        }
    }

    /// Range un lot dans une transaction. Une lecture dont la taille ou la date
    /// du catalogue a changé est ignorée : elle ne remplace pas une décision plus récente.
    @discardableResult
    public func applyPickReads(_ items: [PickReadApply], at date: Date = Date()) throws -> PickApplyCounts {
        if items.isEmpty { return PickApplyCounts(applied: 0, stale: 0) }
        return try pool.write { db in
            var applied = 0
            var stale = 0
            for item in items {
                guard let photo = try Row.fetchOne(
                    db, sql: "SELECT size, mtime FROM src_asset WHERE id = ?", arguments: [item.assetID]
                ) else {
                    stale += 1
                    continue
                }
                let size: Int64 = photo["size"]
                let mtime: Double = photo["mtime"]
                guard size == item.size, mtime == item.mtime else {
                    stale += 1
                    continue
                }
                let local = try String.fetchOne(
                    db, sql: "SELECT flag FROM cull_decision WHERE asset_id = ?", arguments: [item.assetID]
                ).flatMap(PhotoDecision.init(rawValue:))
                let baseline = try Self.pickBaseline(assetID: item.assetID, db: db)
                let outcome = PickSyncRules.reconcile(local: local, file: item.kind, baseline: baseline)
                let current = try String.fetchOne(
                    db, sql: "SELECT relation FROM cull_pick_sync WHERE asset_id = ?", arguments: [item.assetID]
                )
                if current == PickRelation.writeFailed.rawValue, !outcome.replacesFailure {
                    try Self.touchPickObservation(item, at: date, db: db)
                } else {
                    try Self.store(outcome, item: item, at: date, db: db)
                }
                applied += 1
            }
            return PickApplyCounts(applied: applied, stale: stale)
        }
    }

    /// La décision locale vient d'être posée. Le couple synchronisé ne change pas.
    /// Un format non pris en charge est noté sans ouvrir le fichier.
    public func notePickLocalChange(
        assetID: Int64, writable: Bool, size: Int64, mtime: Double, at date: Date = Date()
    ) throws {
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [assetID]) != nil
            else { return }
            if !writable {
                try Self.upsertPick(
                    assetID: assetID, baseline: nil, keepBaseline: false, fileLabel: nil,
                    relation: .unsupported, failure: nil, size: size, mtime: mtime,
                    readAt: nil, at: date, db: db
                )
                return
            }
            let existing = try Self.pickBaseline(assetID: assetID, db: db)
            try Self.upsertPick(
                assetID: assetID, baseline: existing, keepBaseline: existing != nil, fileLabel: nil,
                relation: .needsWrite, failure: nil, size: nil, mtime: nil, readAt: nil, at: date, db: db
            )
        }
    }

    public func pickBaseline(forPhoto assetID: Int64) throws -> PickBaseline? {
        try pool.read { db in try Self.pickBaseline(assetID: assetID, db: db) }
    }

    /// Les deux côtés ont divergé pendant l'écriture ou l'annulation. Le fichier n'est pas modifié.
    public func notePickConflict(assetID: Int64, label: PickFileLabel, at date: Date = Date()) throws {
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [assetID]) != nil
            else { return }
            let baseline = try Self.pickBaseline(assetID: assetID, db: db)
            try Self.upsertPick(
                assetID: assetID, baseline: baseline, keepBaseline: true, fileLabel: label,
                relation: .conflict, failure: nil, size: nil, mtime: nil, readAt: date, at: date, db: db
            )
        }
    }

    public func notePickFailure(assetID: Int64, failure: String, at date: Date = Date()) throws {
        let known = ["formatRefused", "externalChange", "preservation", "unreadable", "interrupted", "access"]
        let reason = known.contains(failure) ? failure : "unreadable"
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [assetID]) != nil
            else { return }
            let baseline = try Self.pickBaseline(assetID: assetID, db: db)
            try Self.upsertPick(
                assetID: assetID, baseline: baseline, keepBaseline: true, fileLabel: nil,
                relation: .writeFailed, failure: reason, size: nil, mtime: nil, readAt: nil, at: date, db: db
            )
        }
    }

    /// Écriture vérifiée. La décision locale n'est pas réécrite : elle est déjà celle demandée.
    /// `adoption` aligne la taille, la date et l'observation sur le fichier produit.
    public func notePickWritten(
        assetID: Int64, label: PickFileLabel, decision: PhotoDecision?,
        observedSize: Int64, observedMTime: Date, adoption: FileWriteAdoption?, at date: Date = Date()
    ) throws {
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [assetID]) != nil
            else { return }
            let baseline = PickBaseline(label: label, decision: decision)
            try Self.upsertPick(
                assetID: assetID, baseline: baseline, keepBaseline: false, fileLabel: label,
                relation: .synced, failure: nil, size: observedSize,
                mtime: observedMTime.timeIntervalSince1970, readAt: date, at: date, db: db
            )
            if let adoption {
                try db.execute(
                    sql: "UPDATE src_asset SET size = ?, mtime = ? WHERE id = ?",
                    arguments: [adoption.size, adoption.modifiedAt.timeIntervalSince1970, assetID]
                )
                try Self.writeObservation(adoption.observation, assetID: assetID, db: db)
                try Self.adoptOwnWriteIdentity(assetID: assetID, adoption: adoption, db: db)
            }
        }
    }

    /// Le fichier l'emporte, parce que la personne l'a choisi. Rien n'est écrit dans l'image.
    public func adoptPickFile(assetID: Int64, at date: Date = Date()) throws -> PhotoDecision? {
        try pool.write { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT file_label, relation FROM cull_pick_sync WHERE asset_id = ?",
                arguments: [assetID]
            ), let code: String = row["file_label"] else { return nil }
            let label = PickFileLabel(code: code)
            guard label.isExplicitDecision else { return nil }
            _ = try Self.applyDecision(label.decision, photoID: assetID, at: date, db: db)
            let baseline = PickBaseline(label: label, decision: label.decision)
            try Self.upsertPick(
                assetID: assetID, baseline: baseline, keepBaseline: false, fileLabel: label,
                relation: .synced, failure: nil, size: nil, mtime: nil, readAt: nil, at: date, db: db
            )
            return label.decision
        }
    }

    public func pickStatus(forPhoto assetID: Int64) throws -> PickPhotoStatus? {
        try pool.read { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT relation, file_label, failure FROM cull_pick_sync WHERE asset_id = ?",
                arguments: [assetID]
            ) else { return nil }
            return Self.pickStatus(from: row)
        }
    }

    public func pickAttention(inLibrary libraryID: Int64) throws -> PickAttention {
        try pool.read { db in
            let conflicts = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM cull_pick_sync p
                JOIN src_asset a ON a.id = p.asset_id
                WHERE a.root_id = ? AND p.relation = 'conflict'
                """, arguments: [libraryID]) ?? 0
            let failures = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM cull_pick_sync p
                JOIN src_asset a ON a.id = p.asset_id
                WHERE a.root_id = ? AND p.relation = 'writeFailed'
                """, arguments: [libraryID]) ?? 0
            return PickAttention(conflicts: conflicts, writeFailures: failures)
        }
    }

    /// Prochaine photo en conflit après `after`, ou la première. `nil` s'il n'y en a pas.
    public func nextPickConflict(inLibrary libraryID: Int64, after: Int64?) throws -> Int64? {
        try pool.read { db in
            if let after,
               let id = try Int64.fetchOne(db, sql: """
                   SELECT p.asset_id FROM cull_pick_sync p
                   JOIN src_asset a ON a.id = p.asset_id
                   WHERE a.root_id = ? AND p.relation = 'conflict' AND p.asset_id > ?
                   ORDER BY p.asset_id LIMIT 1
                   """, arguments: [libraryID, after]) {
                return id
            }
            return try Int64.fetchOne(db, sql: """
                SELECT p.asset_id FROM cull_pick_sync p
                JOIN src_asset a ON a.id = p.asset_id
                WHERE a.root_id = ? AND p.relation = 'conflict'
                ORDER BY p.asset_id LIMIT 1
                """, arguments: [libraryID])
        }
    }

    public func observePickAttention(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor (PickAttention) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation.tracking { db in
            let row = try Row.fetchOne(db, sql: """
                SELECT
                    COALESCE(SUM(CASE WHEN p.relation = 'conflict' THEN 1 ELSE 0 END), 0) AS conflicts,
                    COALESCE(SUM(CASE WHEN p.relation = 'writeFailed' THEN 1 ELSE 0 END), 0) AS failures
                FROM cull_pick_sync p
                JOIN src_asset a ON a.id = p.asset_id
                WHERE a.root_id = ?
                """, arguments: [libraryID])
            let conflicts: Int64 = row?["conflicts"] ?? 0
            let failures: Int64 = row?["failures"] ?? 0
            return PickAttention(conflicts: Int(conflicts), writeFailures: Int(failures))
        }.removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { attention in MainActor.assumeIsolated { onChange(attention) } }
        )
        return CatalogSubscription(cancellable)
    }

    private static func touchPickObservation(_ item: PickReadApply, at date: Date, db: Database) throws {
        let fileLabel: String? = {
            if case let .label(label) = item.kind { return label.code }
            return nil
        }()
        try db.execute(sql: """
            UPDATE cull_pick_sync
            SET file_label = COALESCE(?, file_label),
                observed_size = ?, observed_mtime = ?, read_at = ?
            WHERE asset_id = ?
            """, arguments: [
                fileLabel, item.size, item.mtime, date.timeIntervalSince1970, item.assetID,
            ])
    }

    private static func store(
        _ outcome: PickReconcile, item: PickReadApply, at date: Date, db: Database
    ) throws {
        switch outcome {
        case let .align(decision, setLocal, baseline, relation):
            if setLocal {
                _ = try applyDecision(decision, photoID: item.assetID, at: date, db: db)
            }
            let fileLabel: PickFileLabel? = {
                if case let .label(label) = item.kind { return label }
                return nil
            }()
            try upsertPick(
                assetID: item.assetID, baseline: baseline, keepBaseline: false, fileLabel: fileLabel,
                relation: relation, failure: nil, size: item.size, mtime: item.mtime, readAt: date, at: date, db: db
            )
        case let .hold(relation):
            let fileLabel: PickFileLabel? = {
                if case let .label(label) = item.kind { return label }
                return nil
            }()
            let baseline = try pickBaseline(assetID: item.assetID, db: db)
            try upsertPick(
                assetID: item.assetID, baseline: baseline, keepBaseline: true, fileLabel: fileLabel,
                relation: relation, failure: nil, size: item.size, mtime: item.mtime, readAt: date, at: date, db: db
            )
        }
    }

    private static func pickBaseline(assetID: Int64, db: Database) throws -> PickBaseline? {
        guard let row = try Row.fetchOne(
            db, sql: "SELECT base_label, base_decision FROM cull_pick_sync WHERE asset_id = ?",
            arguments: [assetID]
        ), let code: String = row["base_label"] else { return nil }
        let decision = (row["base_decision"] as String?).flatMap(PhotoDecision.init(rawValue:))
        return PickBaseline(label: PickFileLabel(code: code), decision: decision)
    }

    private static func upsertPick(
        assetID: Int64, baseline: PickBaseline?, keepBaseline: Bool, fileLabel: PickFileLabel?,
        relation: PickRelation, failure: String?, size: Int64?, mtime: Double?, readAt: Date?,
        at date: Date, db: Database
    ) throws {
        let existing = try Row.fetchOne(
            db, sql: "SELECT base_label, base_decision, file_label, observed_size, observed_mtime, read_at FROM cull_pick_sync WHERE asset_id = ?",
            arguments: [assetID]
        )
        let baseLabel: String?
        let baseDecision: String?
        if keepBaseline {
            baseLabel = existing?["base_label"]
            baseDecision = existing?["base_decision"]
        } else if let baseline {
            baseLabel = baseline.label.code
            baseDecision = baseline.decision?.rawValue
        } else {
            baseLabel = nil
            baseDecision = nil
        }
        let storedFile: String? = fileLabel?.code ?? existing?["file_label"]
        let storedSize: Int64? = size ?? existing?["observed_size"]
        let storedMTime: Double? = mtime ?? existing?["observed_mtime"]
        let storedRead: Double? = readAt?.timeIntervalSince1970 ?? existing?["read_at"]
        try db.execute(sql: """
            INSERT INTO cull_pick_sync (
                asset_id, base_label, base_decision, file_label, relation, failure,
                observed_size, observed_mtime, read_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                base_label = excluded.base_label,
                base_decision = excluded.base_decision,
                file_label = excluded.file_label,
                relation = excluded.relation,
                failure = excluded.failure,
                observed_size = excluded.observed_size,
                observed_mtime = excluded.observed_mtime,
                read_at = excluded.read_at,
                updated_at = excluded.updated_at
            """, arguments: [
                assetID, baseLabel, baseDecision, storedFile, relation.rawValue, failure,
                storedSize, storedMTime, storedRead, date.timeIntervalSince1970,
            ])
    }

    private static func pickRow(from row: Row) -> PickAssetRow {
        let synced: Int64? = row["synced"]
        let observedSize: Int64? = row["observed_size"]
        let observedMTime: Double? = row["observed_mtime"]
        let relation = (row["relation"] as String?).flatMap(PickRelation.init(rawValue:))
        return PickAssetRow(
            id: row["id"], ext: row["ext"], size: row["size"], mtime: row["mtime"],
            state: PhotoState(rawValue: row["state"]) ?? .unavailable,
            relativePath: row["rel_path"], hasSync: synced != nil,
            observedSize: observedSize, observedMtime: observedMTime, relation: relation
        )
    }

    private static func pickStatus(from row: Row) -> PickPhotoStatus {
        let relation = PickRelation(rawValue: row["relation"]) ?? .unreadable
        let label = (row["file_label"] as String?).map(PickFileLabel.init(code:))
        return PickPhotoStatus(relation: relation, fileLabel: label, failure: row["failure"])
    }
}
