import CullingCore
import Foundation

/// Règles de la demande, sans fichier et sans catalogue.
public enum TechnicalJobRules {
    public static let minimumCount = 1
    public static let maximumCount = 12

    public enum Refusal: Equatable, Sendable {
        case empty
        case tooMany(Int)
        case alreadyRunning
        case libraryUnavailable
    }

    public static func validate(count: Int, busy: Bool, libraryReadable: Bool) -> Refusal? {
        if !libraryReadable { return .libraryUnavailable }
        if busy { return .alreadyRunning }
        if count < minimumCount { return .empty }
        if count > maximumCount { return .tooMany(count) }
        return nil
    }

    /// Un résultat d'une autre demande ou d'une autre bibliothèque ne s'applique pas à l'affichage.
    public static func accepts(jobID: String, libraryID: Int64, activeJobID: String?, activeLibraryID: Int64?) -> Bool {
        jobID == activeJobID && libraryID == activeLibraryID
    }

    /// Le fichier lu est encore celui de la photo. Une seconde d'écart sur la date est la résolution utile.
    public static func sameFile(size: Int64, mtime: TimeInterval, fileSize: Int64, fileMTime: TimeInterval) -> Bool {
        size == fileSize && abs(mtime - fileMTime) < 1
    }

    /// Deux lectures prêtes ne se comparent que si la formule et les paramètres sont les mêmes.
    public static func differentConditions(
        _ left: (formulaID: String, parameterID: String),
        _ right: (formulaID: String, parameterID: String)
    ) -> Bool {
        left.formulaID != right.formulaID || left.parameterID != right.parameterID
    }
}

/// Décision d'affichage et de calcul automatique, sans fichier et sans catalogue.
public enum TechnicalAutomaticRules {
    /// Après le dernier changement de photo principale. Les photos vues moins longtemps ne partent pas.
    public static let stabilizationNanoseconds: UInt64 = 400_000_000
    /// Préférence d'application. Absente : actif. Ce n'est pas une colonne du catalogue.
    public static let preferenceKey = "automaticTechnicalReading"

    public enum Disposition: Equatable, Sendable {
        /// Ligne valide : l'afficher, ne rien calculer.
        case show
        /// Absente ou périmée : masquer les nombres, calculer après stabilisation.
        case schedule
        /// Échec déjà enregistré pour ce fichier : afficher le message, ne pas relancer.
        case hold
    }

    public static func preference(stored object: Any?, boolValue: Bool) -> Bool {
        object == nil ? true : boolValue
    }

    /// Identifiants encore admis pour cette extension. Un autre identifiant rend la ligne périmée.
    public static func acceptableParameterIDs(fileExtension: String) -> Set<String> {
        switch fileExtension.lowercased() {
        case "jpg", "jpeg", "png":
            return [TechnicalReading.parameterID, TechnicalReading.reducedParameterID]
        case "heic", "heif":
            var accepted: Set<String> = [TechnicalReading.heifParameterID]
            if AnalysisRenderPolicy.allowsCurrent {
                accepted.insert(AnalysisRenderPolicy.parameterID)
            }
            return accepted
        default:
            return [TechnicalReading.parameterID, TechnicalReading.reducedParameterID, TechnicalReading.heifParameterID]
        }
    }

    /// `catalogSize` est l'instantané déjà tenté. Un échec pour cet instantané n'est pas relancé,
    /// même si le disque ne correspond pas encore (sinon « fichier changé » reviendrait en boucle).
    /// Exception bornée : un ancien code `deepColor` redevient planifiable une fois, pour le même instantané.
    /// La nouvelle tentative écrit un autre code. Elle ne relance donc pas elle-même.
    public static func disposition(
        record: TechnicalRecord?,
        catalogSize: Int64,
        catalogMTime: TimeInterval,
        fileSize: Int64?,
        fileMTime: TimeInterval?,
        acceptableParameterIDs: Set<String>
    ) -> Disposition {
        guard let record else { return .schedule }
        let catalogSame = TechnicalJobRules.sameFile(
            size: record.inputSize, mtime: record.inputMTime, fileSize: catalogSize, fileMTime: catalogMTime
        )
        let diskSame: Bool = {
            guard let fileSize, let fileMTime else { return false }
            return TechnicalJobRules.sameFile(
                size: record.inputSize, mtime: record.inputMTime, fileSize: fileSize, fileMTime: fileMTime
            )
        }()
        if record.state == .failed {
            let sameSnapshot = catalogSame || diskSame
            if sameSnapshot, record.errorCode == "deepColor" { return .schedule }
            return sameSnapshot ? .hold : .schedule
        }
        guard diskSame, acceptableParameterIDs.contains(record.parameterID) else { return .schedule }
        return .show
    }
}

public struct TechnicalWorkItem: Sendable, Equatable {
    public var assetID: Int64
    public var relativePath: String
    public var fileURL: URL
    public var byteSize: Int64
    public var modifiedAt: TimeInterval

    public init(assetID: Int64, relativePath: String, fileURL: URL, byteSize: Int64, modifiedAt: TimeInterval) {
        self.assetID = assetID
        self.relativePath = relativePath
        self.fileURL = fileURL
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
    }
}

public enum TechnicalRunEnd: Equatable, Sendable {
    case completed
    case cancelled
}

enum TechnicalFailureText {
    static func describe(_ error: TechnicalReading.Failure) -> (code: String, payload: String?) {
        switch error {
        case .missing: return ("missing", nil)
        case .unreadable: return ("unreadable", nil)
        case .unsupported: return ("unsupported", nil)
        case .tooLarge: return ("tooLarge", nil)
        case .deepColor: return ("deepColor", nil)
        case let .analysisBitmap(announcedBits, gainMapNoted):
            return ("analysisBitmap", TechnicalFailurePayload.analysisBitmap(announcedBits: announcedBits, gainMapNoted: gainMapNoted))
        case let .hdrRange(gainMapNoted):
            return ("hdrRange", TechnicalFailurePayload.hdrRange(gainMapNoted: gainMapNoted))
        case .multipleImages: return ("multipleImages", nil)
        case .systemBranch: return ("systemBranch", nil)
        case .undetermined: return ("undetermined", nil)
        }
    }

    static let changedCode = "changed"
}

enum TechnicalFailurePayload {
    static func analysisBitmap(announcedBits: Int?, gainMapNoted: Bool) -> String {
        "\(announcedBits.map(String.init) ?? "")|\(gainMapNoted ? 1 : 0)"
    }

    static func hdrRange(gainMapNoted: Bool) -> String {
        gainMapNoted ? "1" : "0"
    }
}

/// Calcule une sélection figée, une photo après l'autre, hors de l'interface.
/// L'annulation laisse les lignes déjà écrites et n'écrit pas la photo en cours.
public enum TechnicalRunner {
    public static func run(
        jobID: String,
        libraryID: Int64,
        items: [TechnicalWorkItem],
        catalog: Catalog,
        measure: @escaping @Sendable (URL) throws -> TechnicalReading.Indicators = { try TechnicalReading.measure(file: $0) },
        isCancelled: @escaping @Sendable () -> Bool = { false },
        onStored: @escaping @Sendable (_ done: Int) -> Void = { _ in },
        store: (@Sendable (TechnicalRecord) -> Bool)? = nil
    ) async -> TechnicalRunEnd {
        for (offset, item) in items.enumerated() {
            if isCancelled() { return .cancelled }
            let record = await Task.detached(priority: .userInitiated) { () -> TechnicalRecord in
                reading(of: item, jobID: jobID, libraryID: libraryID, measure: measure)
            }.value
            if let store {
                if !store(record) {
                    if isCancelled() { return .cancelled }
                    continue
                }
            } else {
                if isCancelled() { return .cancelled }
                try? catalog.upsertTechnical(record)
            }
            onStored(offset + 1)
        }
        return .completed
    }

    private static func reading(
        of item: TechnicalWorkItem, jobID: String, libraryID: Int64,
        measure: (URL) throws -> TechnicalReading.Indicators
    ) -> TechnicalRecord {
        let now = Date()
        if !FileManager.default.fileExists(atPath: item.fileURL.path) {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: "missing", payload: nil)
        }
        let values = try? item.fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard let size = values?.fileSize, let modified = values?.contentModificationDate else {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: "missing", payload: nil)
        }
        guard TechnicalJobRules.sameFile(
            size: item.byteSize, mtime: item.modifiedAt, fileSize: Int64(size), fileMTime: modified.timeIntervalSince1970
        ) else {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: TechnicalFailureText.changedCode, payload: nil)
        }
        do {
            let indicators = try measure(item.fileURL)
            return TechnicalRecord(
                assetID: item.assetID, libraryID: libraryID, state: .ready,
                laplacianVariance: indicators.laplacianVariance,
                meanLuminance: indicators.meanLuminance,
                shadowProportion: indicators.shadowProportion,
                highlightProportion: indicators.highlightProportion,
                formulaID: indicators.formulaID, parameterID: indicators.parameterID,
                storedWidth: indicators.storedWidth, storedHeight: indicators.storedHeight,
                sourceWidth: indicators.sourceWidth, sourceHeight: indicators.sourceHeight,
                analyzedWidth: indicators.analyzedWidth, analyzedHeight: indicators.analyzedHeight,
                orientationTag: indicators.orientationTag, orientationApplied: indicators.orientationApplied,
                computedAt: now, jobID: jobID, inputSize: item.byteSize, inputMTime: item.modifiedAt,
                relativePath: item.relativePath, errorCode: nil, errorText: nil
            )
        } catch let error as TechnicalReading.Failure {
            let described = TechnicalFailureText.describe(error)
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: described.code, payload: described.payload)
        } catch {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: "unreadable", payload: nil)
        }
    }

    private static func failed(
        _ item: TechnicalWorkItem, jobID: String, libraryID: Int64, at date: Date, code: String, payload: String?
    ) -> TechnicalRecord {
        TechnicalRecord(
            assetID: item.assetID, libraryID: libraryID, state: .failed,
            laplacianVariance: nil, meanLuminance: nil, shadowProportion: nil, highlightProportion: nil,
            formulaID: TechnicalReading.formulaID, parameterID: TechnicalReading.parameterID,
            storedWidth: nil, storedHeight: nil, sourceWidth: nil, sourceHeight: nil,
            analyzedWidth: nil, analyzedHeight: nil, orientationTag: nil, orientationApplied: false,
            computedAt: date, jobID: jobID, inputSize: item.byteSize, inputMTime: item.modifiedAt,
            relativePath: item.relativePath, errorCode: code, errorText: payload
        )
    }
}

public struct TechnicalPresentation: Equatable, Sendable {
    public var rows: [TechnicalMeasureRow]
    public var notice: String?
    public var noticeDetail: String?
    public var details: [String]
    public var showsNumbers: Bool
    public var summary: String
    public var noticeIsAlert: Bool
    public var noticeMarksUnsupportedFormat: Bool

    public var lines: [String] {
        var result: [String] = []
        if let notice { result.append(notice) }
        if let noticeDetail, !noticeDetail.isEmpty { result.append(noticeDetail) }
        return result
    }

    public init(
        rows: [TechnicalMeasureRow], notice: String?, noticeDetail: String?, details: [String],
        showsNumbers: Bool, summary: String, noticeIsAlert: Bool, noticeMarksUnsupportedFormat: Bool = false
    ) {
        self.rows = rows
        self.notice = notice
        self.noticeDetail = noticeDetail
        self.details = details
        self.showsNumbers = showsNumbers
        self.summary = summary
        self.noticeIsAlert = noticeIsAlert
        self.noticeMarksUnsupportedFormat = noticeMarksUnsupportedFormat
    }
}

public struct TechnicalMeasureRow: Equatable, Sendable {
    public var symbol: String
    public var label: String
    public var value: String

    public init(symbol: String, label: String, value: String) {
        self.symbol = symbol
        self.label = label
        self.value = value
    }
}

public enum TechnicalReadingAction: Equatable, Sendable {
    case read
    case running
    case reread

    public var localizationKey: String {
        switch self {
        case .read: return "TechnicalCopy.readAction"
        case .running: return "TechnicalCopy.runningAction"
        case .reread: return "TechnicalCopy.rereadAction"
        }
    }

    public var isEnabled: Bool { self != .running }
}

public enum TechnicalForbiddenWords {
    public static let list = [
        "mauvaise", "ratée", "floue", "mal exposée", "sous-exposée", "surexposée",
        "meilleure", "garder", "rejeter", "conserver", "bouchée", "bouché", "brûlée", "brûlé",
    ]
}

public enum TechnicalReadingActionRules {
    public static func action(selectedIDs: [Int64], readyIDs: Set<Int64>, busy: Bool) -> TechnicalReadingAction {
        if busy { return .running }
        if selectedIDs.contains(where: { readyIDs.contains($0) }) { return .reread }
        return .read
    }
}

