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
    static func describe(_ error: TechnicalReading.Failure) -> (code: String, text: String) {
        switch error {
        case .missing:
            return ("missing", "Le fichier est introuvable.")
        case .unreadable:
            return ("unreadable", "Ce fichier n'a pas pu être décodé.")
        case .unsupported:
            return ("unsupported", "Ce format n'est pas pris en charge pour les indicateurs.")
        case .tooLarge:
            return ("tooLarge", "L'image dépasse la taille que la lecture accepte.")
        case .deepColor:
            return ("deepColor", TechnicalCopy.deepColorLimit)
        case let .analysisBitmap(announcedBits, gainMapNoted):
            return ("analysisBitmap", TechnicalCopy.withGainNote(TechnicalCopy.analysisBitmapText(announcedBits: announcedBits), noted: gainMapNoted))
        case let .hdrRange(gainMapNoted):
            return ("hdrRange", TechnicalCopy.withGainNote(TechnicalCopy.hdrRangeLimit, noted: gainMapNoted))
        case .multipleImages:
            return ("multipleImages", TechnicalCopy.multipleImagesLimit)
        case .systemBranch:
            return ("systemBranch", TechnicalCopy.systemBranchLimit)
        case .undetermined:
            return ("undetermined", TechnicalCopy.undeterminedLimit)
        }
    }

    static let changed = (code: "changed", text: "Le fichier a changé pendant la lecture.")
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
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: "missing", text: TechnicalFailureText.describe(.missing).text)
        }
        let values = try? item.fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard let size = values?.fileSize, let modified = values?.contentModificationDate else {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: "missing", text: TechnicalFailureText.describe(.missing).text)
        }
        guard TechnicalJobRules.sameFile(
            size: item.byteSize, mtime: item.modifiedAt, fileSize: Int64(size), fileMTime: modified.timeIntervalSince1970
        ) else {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: TechnicalFailureText.changed.code, text: TechnicalFailureText.changed.text)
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
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: described.code, text: described.text)
        } catch {
            return failed(item, jobID: jobID, libraryID: libraryID, at: now, code: "unreadable", text: TechnicalFailureText.describe(.unreadable).text)
        }
    }

    private static func failed(
        _ item: TechnicalWorkItem, jobID: String, libraryID: Int64, at date: Date, code: String, text: String
    ) -> TechnicalRecord {
        TechnicalRecord(
            assetID: item.assetID, libraryID: libraryID, state: .failed,
            laplacianVariance: nil, meanLuminance: nil, shadowProportion: nil, highlightProportion: nil,
            formulaID: TechnicalReading.formulaID, parameterID: TechnicalReading.parameterID,
            storedWidth: nil, storedHeight: nil, sourceWidth: nil, sourceHeight: nil,
            analyzedWidth: nil, analyzedHeight: nil, orientationTag: nil, orientationApplied: false,
            computedAt: date, jobID: jobID, inputSize: item.byteSize, inputMTime: item.modifiedAt,
            relativePath: item.relativePath, errorCode: code, errorText: text
        )
    }
}

/// Textes affichés. Aucun n'est une décision, une note sur 10, ni un verdict.
public enum TechnicalCopy {
    public static let title = "Indicateurs techniques"
    public static let readAction = "Lire les indicateurs"
    public static let runningAction = "Lecture en cours…"
    public static let rereadAction = "Recalculer les indicateurs"
    public static let cancelAction = "Annuler la lecture"
    public static let detailsTitle = "Détails du calcul"
    public static let waiting = "Lecture technique en cours."
    public static let absent = "Pas de lecture pour cette photo."
    public static let failedLead = "Cette photo n'a pas pu être lue."
    public static let stale = "Cette lecture ne correspond plus au fichier."
    public static let notComparable = "Conditions de calcul différentes : ces indicateurs ne se comparent pas."
    public static let deepColorLimit = "Cette photo dépasse le 8 bits sRGB. Ses indicateurs ne sont pas calculés."
    public static let undeterminedLimit = "La profondeur, le type ou la carte de gain HDR n'ont pas pu être déterminés. Aucun indicateur n'est calculé."
    public static let heifNotJpeg = "Image amenée en sRGB 8 bits. Ce n'est pas un JPEG sRGB."
    public static let analysisBitmapLead = "Le bitmap obtenu n'est pas l'image d'analyse sRGB 8 bits. Aucun nombre n'est calculé."
    public static let gainMapNotSoleRefusal = "Une carte de gain est aussi présente. Sa présence n'est pas, à elle seule, le refus."
    public static let hdrRangeLimit = "Le bitmap obtenu reste en Rec. 2100. Aucun nombre n'est calculé."
    public static let multipleImagesLimit = "Conteneur à plusieurs images non pris en charge pour cette analyse."
    public static let systemBranchLimit = "Ce rendu d'analyse n'a pas été vérifié sur cette version du système. Aucun nombre n'est calculé."
    public static let analysisRenderScope = "Les indicateurs décrivent l'image d'analyse SDR sRGB en 8 bits, pas une scène HDR. Ils n'établissent pas si une carte de gain a participé au rendu."

    public static func analysisBitmapText(announcedBits: Int?) -> String {
        guard let announcedBits else { return analysisBitmapLead }
        return "Le fichier annonce \(announcedBits) bits. \(analysisBitmapLead)"
    }

    public static func withGainNote(_ text: String, noted: Bool) -> String {
        noted ? "\(text) \(gainMapNotSoleRefusal)" : text
    }

    public static func storedRefusal(_ code: String?) -> String {
        switch code {
        case "multipleImages": return multipleImagesLimit
        case "systemBranch": return systemBranchLimit
        case "hdrRange": return hdrRangeLimit
        case "analysisBitmap": return analysisBitmapLead
        default: return failedLead
        }
    }
    public static let automaticToggle = "Calculer à la sélection"
    public static let automaticHelp = "Après un court arrêt sur la photo principale. Une lecture déjà enregistrée reste affichée. Ce n'est pas une décision de tri."
    public static let sharpnessLabel = "Netteté"
    public static let luminanceLabel = "Luminance moyenne"
    public static let shadowLabel = "Tons sombres"
    public static let highlightLabel = "Tons clairs"
    public static let sharpnessSymbol = "scope"
    public static let luminanceSymbol = "sun.min"
    public static let shadowSymbol = "circle.lefthalf.filled"
    public static let highlightSymbol = "circle.righthalf.filled"
    public static let unavailableSharpness = "indisponible"
    public static let sharpnessCaption = "Variance du laplacien sur l'image analysée. Cet indice suit les contours et le contenu. Ce n'est pas un verdict."
    public static let luminanceCaption = "Niveau moyen des tons, entre 0 et 1. Ce n'est pas une preuve de bonne exposition."
    public static let shadowCaption = "Part des pixels dont la luminance est inférieure ou égale à 29."
    public static let highlightCaption = "Part des pixels dont la luminance est supérieure ou égale à 225."
    public static let libraryUnavailable = "La bibliothèque n'est pas lisible. Le tri reste disponible."

    public static let forbiddenWords = [
        "mauvaise", "ratée", "floue", "mal exposée", "sous-exposée", "surexposée",
        "meilleure", "garder", "rejeter", "conserver", "bouchée", "bouché", "brûlée", "brûlé",
    ]

    public static func refusal(_ refusal: TechnicalJobRules.Refusal) -> String {
        switch refusal {
        case .empty:
            return "Sélectionnez entre une et douze photos."
        case let .tooMany(count):
            return "Douze photos au plus. La sélection en compte \(count)."
        case .alreadyRunning:
            return "Une lecture est déjà en cours."
        case .libraryUnavailable:
            return libraryUnavailable
        }
    }

    public static func progress(done: Int, total: Int) -> String {
        "\(waiting) \(done) sur \(total)."
    }

    public static func sharpnessValue(_ variance: Double?) -> String {
        variance.map(compact) ?? unavailableSharpness
    }

    /// Niveau entre 0 et 1, avec trois décimales. Ce n'est pas une qualité d'exposition.
    public static func luminanceValue(_ value: Double) -> String {
        format(value)
    }

    /// Proportion affichée en pourcentage. 0,25 devient « 25 % ».
    public static func percent(_ proportion: Double) -> String {
        let tenths = (proportion * 1000).rounded() / 10
        let digits = abs(tenths - tenths.rounded()) < 0.001 ? 0 : 1
        let number = tenths.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "fr_FR")))
        return "\(number) %"
    }

    public static func analyzedSize(width: Int, height: Int) -> String {
        "Image analysée \(width)×\(height) px."
    }

    public static func orientation(tag: Int?, applied: Bool) -> String {
        if applied, let tag {
            return "Orientation \(tag). Redressement oui."
        }
        return "Redressement non."
    }

    public static func formula(_ formulaID: String) -> String {
        "Formule \(formulaID)."
    }

    public static func parameters(_ parameterID: String) -> String {
        "Paramètres \(parameterID)."
    }

    public static func summary(sharpness badge: String) -> String {
        "\(sharpnessLabel) : \(badge)"
    }

    public static func format(_ value: Double) -> String {
        let digits = value >= 100 ? 0 : 3
        let number = value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "fr_FR")))
        return number
    }

    /// Indice compact : les zéros finaux tombent, sans plafond.
    public static func compact(_ value: Double) -> String {
        let upper = value >= 100 ? 0 : 3
        return value.formatted(.number.precision(.fractionLength(0...upper)).locale(Locale(identifier: "fr_FR")))
    }
}

/// Libellé du bouton. Il décrit la sélection entière, pas seulement la photo affichée.
public enum TechnicalReadingAction: Equatable, Sendable {
    case read
    case running
    case reread

    public var title: String {
        switch self {
        case .read: return TechnicalCopy.readAction
        case .running: return TechnicalCopy.runningAction
        case .reread: return TechnicalCopy.rereadAction
        }
    }

    public var isEnabled: Bool { self != .running }
}

public enum TechnicalReadingActionRules {
    /// `readyIDs` sont les photos qui ont déjà une lecture réussie, même périmée.
    /// Une seule dans la sélection suffit pour proposer le recalcul.
    public static func action(selectedIDs: [Int64], readyIDs: Set<Int64>, busy: Bool) -> TechnicalReadingAction {
        if busy { return .running }
        if selectedIDs.contains(where: { readyIDs.contains($0) }) { return .reread }
        return .read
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

public struct TechnicalPresentation: Equatable, Sendable {
    public var rows: [TechnicalMeasureRow]
    public var notice: String?
    public var noticeDetail: String?
    /// Explications, dimensions, orientation, formule et limites. Le panneau les replie.
    public var details: [String]
    public var showsNumbers: Bool
    public var summary: String
    public var noticeIsAlert: Bool

    /// Phrases visibles sans ouvrir les détails : état, erreur, ou rien quand les lignes portent les nombres.
    public var lines: [String] {
        var result: [String] = []
        if let notice { result.append(notice) }
        if let noticeDetail, !noticeDetail.isEmpty { result.append(noticeDetail) }
        return result
    }

    public init(
        rows: [TechnicalMeasureRow], notice: String?, noticeDetail: String?, details: [String],
        showsNumbers: Bool, summary: String, noticeIsAlert: Bool
    ) {
        self.rows = rows
        self.notice = notice
        self.noticeDetail = noticeDetail
        self.details = details
        self.showsNumbers = showsNumbers
        self.summary = summary
        self.noticeIsAlert = noticeIsAlert
    }
}

public enum TechnicalPresentationBuilder {
    /// `waiting` cache les nombres déjà connus pour cette photo, le temps de la demande en cours.
    /// `acceptableParameterIDs` : si la ligne prête n'y est pas, les nombres ne sont pas montrés comme actuels.
    public static func make(
        record: TechnicalRecord?, waiting: Bool, fileSize: Int64?, fileMTime: TimeInterval?,
        acceptableParameterIDs: Set<String>? = nil
    ) -> TechnicalPresentation {
        if waiting {
            return status(TechnicalCopy.waiting, alert: false)
        }
        guard let record else {
            return status(TechnicalCopy.absent, alert: false)
        }
        guard let fileSize, let fileMTime,
              TechnicalJobRules.sameFile(size: record.inputSize, mtime: record.inputMTime, fileSize: fileSize, fileMTime: fileMTime)
        else {
            return status(TechnicalCopy.stale, alert: true)
        }
        switch record.state {
        case .failed:
            switch record.errorCode {
            case "deepColor":
                return status(TechnicalCopy.deepColorLimit, alert: true)
            case "undetermined":
                return status(TechnicalCopy.undeterminedLimit, alert: true)
            case "analysisBitmap", "hdrRange", "multipleImages", "systemBranch":
                return status(record.errorText ?? TechnicalCopy.storedRefusal(record.errorCode), alert: true)
            default:
                let detail = record.errorText ?? record.errorCode ?? ""
                return status(TechnicalCopy.failedLead, detail: detail, alert: true)
            }
        case .ready:
            guard let mean = record.meanLuminance, let shadow = record.shadowProportion,
                  let highlight = record.highlightProportion,
                  let width = record.analyzedWidth, let height = record.analyzedHeight,
                  let luminanceBadge = TechnicalChipRules.luminanceBadge(mean),
                  let shadowBadge = TechnicalChipRules.toneBadge(shadow),
                  let highlightBadge = TechnicalChipRules.toneBadge(highlight)
            else {
                return status(TechnicalCopy.failedLead, alert: true)
            }
            if let acceptableParameterIDs, !acceptableParameterIDs.contains(record.parameterID) {
                return status(TechnicalCopy.stale, alert: true)
            }
            let sharpness = TechnicalChipRules.sharpnessBadge(record.laplacianVariance)
            var details: [String] = []
            if TechnicalChipRules.varianceIsUsable(record.laplacianVariance) {
                details.append(TechnicalChipRules.sharpnessAvailableLimit)
            }
            details.append(contentsOf: [
                TechnicalChipRules.varianceDetail(record.laplacianVariance),
                TechnicalCopy.sharpnessCaption,
                TechnicalChipRules.luminanceLimit,
                "Luminance moyenne : \(TechnicalCopy.luminanceValue(mean))",
                TechnicalCopy.luminanceCaption,
                TechnicalChipRules.toneLimit,
                "Tons sombres : \(TechnicalCopy.percent(shadow))",
                TechnicalCopy.shadowCaption,
                "Tons clairs : \(TechnicalCopy.percent(highlight))",
                TechnicalCopy.highlightCaption,
                TechnicalCopy.analyzedSize(width: width, height: height),
                TechnicalCopy.orientation(tag: record.orientationTag, applied: record.orientationApplied),
                TechnicalCopy.formula(record.formulaID),
                TechnicalCopy.parameters(record.parameterID),
                TechnicalChipRules.versionLine,
            ])
            if record.parameterID == TechnicalReading.heifParameterID || AnalysisRenderPolicy.isRenderIdentifier(record.parameterID) {
                details.append(TechnicalCopy.heifNotJpeg)
            }
            if AnalysisRenderPolicy.isRenderIdentifier(record.parameterID) {
                details.append(TechnicalCopy.analysisRenderScope)
            }
            details.append(TechnicalReading.statement)
            return TechnicalPresentation(
                rows: [
                    TechnicalMeasureRow(symbol: TechnicalCopy.sharpnessSymbol, label: TechnicalCopy.sharpnessLabel, value: sharpness),
                    TechnicalMeasureRow(symbol: TechnicalCopy.luminanceSymbol, label: TechnicalChipRules.luminanceChipLabel, value: luminanceBadge),
                    TechnicalMeasureRow(symbol: TechnicalCopy.shadowSymbol, label: TechnicalCopy.shadowLabel, value: shadowBadge),
                    TechnicalMeasureRow(symbol: TechnicalCopy.highlightSymbol, label: TechnicalCopy.highlightLabel, value: highlightBadge),
                ],
                notice: nil, noticeDetail: nil,
                details: details,
                showsNumbers: true,
                summary: TechnicalCopy.summary(sharpness: sharpness),
                noticeIsAlert: false
            )
        }
    }

    private static func status(_ notice: String, detail: String? = nil, alert: Bool) -> TechnicalPresentation {
        TechnicalPresentation(
            rows: [], notice: notice, noticeDetail: detail, details: [],
            showsNumbers: false, summary: notice, noticeIsAlert: alert
        )
    }
}
