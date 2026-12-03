import Foundation
import GRDB

/// Lecture technique d'une photo. Elle ne contient aucune décision et aucune appartenance.
/// `ready` porte les mesures. `failed` n'en porte aucune. Une variance absente reste possible
/// pour une image de moins de trois pixels de côté.
public struct TechnicalRecord: Equatable, Sendable {
    public enum State: String, Sendable {
        case ready
        case failed
    }

    public var assetID: Int64
    public var libraryID: Int64
    public var state: State
    public var laplacianVariance: Double?
    public var meanLuminance: Double?
    public var shadowProportion: Double?
    public var highlightProportion: Double?
    public var formulaID: String
    public var parameterID: String
    public var storedWidth: Int?
    public var storedHeight: Int?
    public var sourceWidth: Int?
    public var sourceHeight: Int?
    public var analyzedWidth: Int?
    public var analyzedHeight: Int?
    public var orientationTag: Int?
    public var orientationApplied: Bool
    public var computedAt: Date
    public var jobID: String
    public var inputSize: Int64
    public var inputMTime: TimeInterval
    public var relativePath: String
    public var errorCode: String?
    public var errorText: String?

    public init(
        assetID: Int64, libraryID: Int64, state: State,
        laplacianVariance: Double?, meanLuminance: Double?, shadowProportion: Double?, highlightProportion: Double?,
        formulaID: String, parameterID: String,
        storedWidth: Int?, storedHeight: Int?, sourceWidth: Int?, sourceHeight: Int?,
        analyzedWidth: Int?, analyzedHeight: Int?, orientationTag: Int?, orientationApplied: Bool,
        computedAt: Date, jobID: String, inputSize: Int64, inputMTime: TimeInterval, relativePath: String,
        errorCode: String?, errorText: String?
    ) {
        self.assetID = assetID
        self.libraryID = libraryID
        self.state = state
        self.laplacianVariance = laplacianVariance
        self.meanLuminance = meanLuminance
        self.shadowProportion = shadowProportion
        self.highlightProportion = highlightProportion
        self.formulaID = formulaID
        self.parameterID = parameterID
        self.storedWidth = storedWidth
        self.storedHeight = storedHeight
        self.sourceWidth = sourceWidth
        self.sourceHeight = sourceHeight
        self.analyzedWidth = analyzedWidth
        self.analyzedHeight = analyzedHeight
        self.orientationTag = orientationTag
        self.orientationApplied = orientationApplied
        self.computedAt = computedAt
        self.jobID = jobID
        self.inputSize = inputSize
        self.inputMTime = inputMTime
        self.relativePath = relativePath
        self.errorCode = errorCode
        self.errorText = errorText
    }
}

public enum TechnicalStoreError: Error, Equatable {
    case outOfRange
    case inconsistent
}

extension Catalog {
    static func createTechnicalTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE ai_technical (
                asset_id INTEGER PRIMARY KEY CHECK (asset_id > 0),
                lib_id INTEGER NOT NULL CHECK (lib_id > 0),
                state TEXT NOT NULL CHECK (state IN ('ready', 'failed')),
                laplacian_variance REAL,
                mean_luminance REAL,
                shadow_proportion REAL,
                highlight_proportion REAL,
                formula_id TEXT NOT NULL CHECK (length(formula_id) > 0),
                parameter_id TEXT NOT NULL CHECK (length(parameter_id) > 0),
                stored_width INTEGER,
                stored_height INTEGER,
                source_width INTEGER,
                source_height INTEGER,
                analyzed_width INTEGER,
                analyzed_height INTEGER,
                orientation_tag INTEGER,
                orientation_applied INTEGER NOT NULL CHECK (orientation_applied IN (0, 1)),
                computed_at REAL NOT NULL,
                job_id TEXT NOT NULL CHECK (length(job_id) > 0),
                input_size INTEGER NOT NULL CHECK (input_size >= 0),
                input_mtime REAL NOT NULL,
                rel_path TEXT NOT NULL CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                error_code TEXT,
                error_text TEXT,
                CHECK (laplacian_variance IS NULL OR laplacian_variance >= 0),
                CHECK (mean_luminance IS NULL OR (mean_luminance >= 0 AND mean_luminance <= 1)),
                CHECK (shadow_proportion IS NULL OR (shadow_proportion >= 0 AND shadow_proportion <= 1)),
                CHECK (highlight_proportion IS NULL OR (highlight_proportion >= 0 AND highlight_proportion <= 1)),
                CHECK ((stored_width IS NULL) = (stored_height IS NULL)),
                CHECK ((source_width IS NULL) = (source_height IS NULL)),
                CHECK ((analyzed_width IS NULL) = (analyzed_height IS NULL)),
                CHECK (orientation_tag IS NULL OR (orientation_tag >= 1 AND orientation_tag <= 8)),
                CHECK (
                    (state = 'ready'
                        AND error_code IS NULL AND error_text IS NULL
                        AND mean_luminance IS NOT NULL
                        AND shadow_proportion IS NOT NULL AND highlight_proportion IS NOT NULL
                        AND analyzed_width IS NOT NULL AND analyzed_height IS NOT NULL)
                    OR
                    (state = 'failed'
                        AND error_code IS NOT NULL
                        AND laplacian_variance IS NULL AND mean_luminance IS NULL
                        AND shadow_proportion IS NULL AND highlight_proportion IS NULL
                        AND analyzed_width IS NULL AND analyzed_height IS NULL)
                )
            );
            """)
    }

    public func technicalReading(forPhoto assetID: Int64) throws -> TechnicalRecord? {
        try pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM ai_technical WHERE asset_id = ?", arguments: [assetID])
                .map(Self.technicalRecord(from:))
        }
    }

    public func technicalReadings(inLibrary libraryID: Int64) throws -> [Int64: TechnicalRecord] {
        try pool.read { db in try Self.fetchTechnical(libraryID: libraryID, db: db) }
    }

    /// Remplace la lecture de cette photo. Ne touche ni `cull_decision` ni `cull_member`.
    public func upsertTechnical(_ record: TechnicalRecord) throws {
        try Self.validate(record)
        try pool.write { db in
            try db.execute(sql: """
                INSERT INTO ai_technical (
                    asset_id, lib_id, state, laplacian_variance, mean_luminance, shadow_proportion,
                    highlight_proportion, formula_id, parameter_id, stored_width, stored_height,
                    source_width, source_height, analyzed_width, analyzed_height, orientation_tag,
                    orientation_applied, computed_at, job_id, input_size, input_mtime, rel_path,
                    error_code, error_text
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(asset_id) DO UPDATE SET
                    lib_id = excluded.lib_id,
                    state = excluded.state,
                    laplacian_variance = excluded.laplacian_variance,
                    mean_luminance = excluded.mean_luminance,
                    shadow_proportion = excluded.shadow_proportion,
                    highlight_proportion = excluded.highlight_proportion,
                    formula_id = excluded.formula_id,
                    parameter_id = excluded.parameter_id,
                    stored_width = excluded.stored_width,
                    stored_height = excluded.stored_height,
                    source_width = excluded.source_width,
                    source_height = excluded.source_height,
                    analyzed_width = excluded.analyzed_width,
                    analyzed_height = excluded.analyzed_height,
                    orientation_tag = excluded.orientation_tag,
                    orientation_applied = excluded.orientation_applied,
                    computed_at = excluded.computed_at,
                    job_id = excluded.job_id,
                    input_size = excluded.input_size,
                    input_mtime = excluded.input_mtime,
                    rel_path = excluded.rel_path,
                    error_code = excluded.error_code,
                    error_text = excluded.error_text
                """, arguments: [
                    record.assetID, record.libraryID, record.state.rawValue,
                    record.laplacianVariance, record.meanLuminance, record.shadowProportion, record.highlightProportion,
                    record.formulaID, record.parameterID,
                    record.storedWidth, record.storedHeight, record.sourceWidth, record.sourceHeight,
                    record.analyzedWidth, record.analyzedHeight, record.orientationTag,
                    record.orientationApplied ? 1 : 0, record.computedAt.timeIntervalSince1970,
                    record.jobID, record.inputSize, record.inputMTime, record.relativePath,
                    record.errorCode, record.errorText,
                ])
        }
    }

    public func observeTechnicalReadings(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64: TechnicalRecord]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchTechnical(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { readings in MainActor.assumeIsolated { onChange(readings) } }
        )
        return CatalogSubscription(cancellable)
    }

    static func validate(_ record: TechnicalRecord) throws {
        guard record.assetID > 0, record.libraryID > 0, record.inputSize >= 0,
              !record.formulaID.isEmpty, !record.jobID.isEmpty,
              !record.relativePath.isEmpty, !record.relativePath.hasPrefix("/")
        else { throw TechnicalStoreError.inconsistent }
        if let tag = record.orientationTag, !(1...8).contains(tag) { throw TechnicalStoreError.inconsistent }
        if (record.storedWidth == nil) != (record.storedHeight == nil) { throw TechnicalStoreError.inconsistent }
        if (record.sourceWidth == nil) != (record.sourceHeight == nil) { throw TechnicalStoreError.inconsistent }
        if (record.analyzedWidth == nil) != (record.analyzedHeight == nil) { throw TechnicalStoreError.inconsistent }
        try checkUnit(record.meanLuminance)
        try checkUnit(record.shadowProportion)
        try checkUnit(record.highlightProportion)
        if let variance = record.laplacianVariance, variance < 0 { throw TechnicalStoreError.outOfRange }
        switch record.state {
        case .ready:
            guard record.errorCode == nil, record.errorText == nil,
                  record.meanLuminance != nil, record.shadowProportion != nil, record.highlightProportion != nil,
                  record.analyzedWidth != nil, record.analyzedHeight != nil
            else { throw TechnicalStoreError.inconsistent }
        case .failed:
            guard record.errorCode?.isEmpty == false,
                  record.laplacianVariance == nil, record.meanLuminance == nil,
                  record.shadowProportion == nil, record.highlightProportion == nil,
                  record.analyzedWidth == nil, record.analyzedHeight == nil
            else { throw TechnicalStoreError.inconsistent }
        }
    }

    private static func checkUnit(_ value: Double?) throws {
        if let value, value < 0 || value > 1 { throw TechnicalStoreError.outOfRange }
    }

    private static func fetchTechnical(libraryID: Int64, db: Database) throws -> [Int64: TechnicalRecord] {
        var result: [Int64: TechnicalRecord] = [:]
        for row in try Row.fetchAll(
            db, sql: "SELECT * FROM ai_technical WHERE lib_id = ?", arguments: [libraryID]
        ) {
            let record = technicalRecord(from: row)
            result[record.assetID] = record
        }
        return result
    }

    private static func technicalRecord(from row: Row) -> TechnicalRecord {
        TechnicalRecord(
            assetID: row["asset_id"],
            libraryID: row["lib_id"],
            state: TechnicalRecord.State(rawValue: row["state"]) ?? .failed,
            laplacianVariance: row["laplacian_variance"],
            meanLuminance: row["mean_luminance"],
            shadowProportion: row["shadow_proportion"],
            highlightProportion: row["highlight_proportion"],
            formulaID: row["formula_id"],
            parameterID: row["parameter_id"],
            storedWidth: optionalInt(row["stored_width"]),
            storedHeight: optionalInt(row["stored_height"]),
            sourceWidth: optionalInt(row["source_width"]),
            sourceHeight: optionalInt(row["source_height"]),
            analyzedWidth: optionalInt(row["analyzed_width"]),
            analyzedHeight: optionalInt(row["analyzed_height"]),
            orientationTag: optionalInt(row["orientation_tag"]),
            orientationApplied: (row["orientation_applied"] as Int64) == 1,
            computedAt: Date(timeIntervalSince1970: row["computed_at"]),
            jobID: row["job_id"],
            inputSize: row["input_size"],
            inputMTime: row["input_mtime"],
            relativePath: row["rel_path"],
            errorCode: row["error_code"],
            errorText: row["error_text"]
        )
    }

    private static func optionalInt(_ value: Int64?) -> Int? {
        value.map { Int($0) }
    }
}
