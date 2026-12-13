import CullingCore
import CullingMedia
import Foundation

/// Tests `CullingMediaTests` : chaînes et builder français (prod → `TechnicalL10n`).
import Foundation

/// Mots de l'affichage `chips-v1`. Aucun décodage, aucune écriture.
/// Les coupures décrivent les nombres déjà enregistrés. Elles ne notent pas une photo.
public enum TechnicalFrenchChipRules {
    public static let version = "chips-v1"
    public static let luminanceLowerCut = 0.40
    public static let luminanceUpperCut = 0.60
    public static let toneFewCut = 0.05
    public static let toneLargeCut = 0.20

    public static let sharpnessUnevaluated = "Non évaluée"
    public static let sharpnessUnavailable = "Indisponible"
    public static let luminanceChipLabel = "Luminosité"
    public static let luminanceDark = "Plutôt sombre"
    public static let luminanceMiddle = "Intermédiaire"
    public static let luminanceBright = "Plutôt claire"
    public static let toneNone = "Aucun"
    public static let toneFew = "Peu"
    public static let toneSome = "Modérés"
    public static let toneLarge = "Nombreux"

    public static let disclaimer = "Description des mesures, pas un verdict."
    public static let sharpnessAvailableLimit = "Indice technique disponible ; qualification de netteté non disponible dans cette version"
    public static let luminanceLimit = "La luminance moyenne décrit le niveau des codes."
    public static let toneLimit = "La part compte les pixels de cette zone de codes. Les seuils 29 et 225 ne sont pas les extrêmes 0 et 255."
    public static let versionLine = "Affichage chips-v1."

    /// Une variance absente, négative ou non finie n'est pas une qualification.
    public static func varianceIsUsable(_ variance: Double?) -> Bool {
        guard let variance else { return false }
        return variance.isFinite && variance >= 0
    }

    public static func sharpnessBadge(_ variance: Double?) -> String {
        varianceIsUsable(variance) ? sharpnessUnevaluated : sharpnessUnavailable
    }

    /// `nil` : nombre absent, non fini, ou hors de 0 à 1. Pas un mot de catégorie.
    public static func luminanceBadge(_ value: Double) -> String? {
        guard unit(value) else { return nil }
        if value < luminanceLowerCut { return luminanceDark }
        if value > luminanceUpperCut { return luminanceBright }
        return luminanceMiddle
    }

    /// Même échelle pour les tons sombres et les tons clairs.
    public static func toneBadge(_ proportion: Double) -> String? {
        guard unit(proportion) else { return nil }
        if proportion == 0 { return toneNone }
        if proportion < toneFewCut { return toneFew }
        if proportion > toneLargeCut { return toneLarge }
        return toneSome
    }

    public static func varianceDetail(_ variance: Double?) -> String {
        guard let variance, varianceIsUsable(variance) else {
            return "Variance : \(TechnicalCopy.unavailableSharpness)"
        }
        return "Variance : \(TechnicalCopy.compact(variance))"
    }

    private static func unit(_ value: Double) -> Bool {
        value.isFinite && value >= 0 && value <= 1
    }
}


public enum TechnicalCopy {
    public static let title = "Détails techniques"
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
        let number = tenths.formatted(.number.precision(.fractionLength(digits)).locale(AppLocale.formatting))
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
        let number = value.formatted(.number.precision(.fractionLength(digits)).locale(AppLocale.formatting))
        return number
    }

    /// Indice compact : les zéros finaux tombent, sans plafond.
    public static func compact(_ value: Double) -> String {
        let upper = value >= 100 ? 0 : 3
        return value.formatted(.number.precision(.fractionLength(0...upper)).locale(AppLocale.formatting))
    }
}

/// Libellé du bouton. Il décrit la sélection entière, pas seulement la photo affichée.
enum TechnicalReadingAction: Equatable, Sendable {
    case read
    case running
    case reread

    var title: String {
        switch self {
        case .read: return TechnicalCopy.readAction
        case .running: return TechnicalCopy.runningAction
        case .reread: return TechnicalCopy.rereadAction
        }
    }

    var isEnabled: Bool { self != .running }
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
                  let luminanceBadge = TechnicalFrenchChipRules.luminanceBadge(mean),
                  let shadowBadge = TechnicalFrenchChipRules.toneBadge(shadow),
                  let highlightBadge = TechnicalFrenchChipRules.toneBadge(highlight)
            else {
                return status(TechnicalCopy.failedLead, alert: true)
            }
            if let acceptableParameterIDs, !acceptableParameterIDs.contains(record.parameterID) {
                return status(TechnicalCopy.stale, alert: true)
            }
            let sharpness = TechnicalFrenchChipRules.sharpnessBadge(record.laplacianVariance)
            var details: [String] = []
            if TechnicalFrenchChipRules.varianceIsUsable(record.laplacianVariance) {
                details.append(TechnicalFrenchChipRules.sharpnessAvailableLimit)
            }
            details.append(contentsOf: [
                TechnicalFrenchChipRules.varianceDetail(record.laplacianVariance),
                TechnicalCopy.sharpnessCaption,
                TechnicalFrenchChipRules.luminanceLimit,
                "Luminance moyenne : \(TechnicalCopy.luminanceValue(mean))",
                TechnicalCopy.luminanceCaption,
                TechnicalFrenchChipRules.toneLimit,
                "Tons sombres : \(TechnicalCopy.percent(shadow))",
                TechnicalCopy.shadowCaption,
                "Tons clairs : \(TechnicalCopy.percent(highlight))",
                TechnicalCopy.highlightCaption,
                TechnicalCopy.analyzedSize(width: width, height: height),
                TechnicalCopy.orientation(tag: record.orientationTag, applied: record.orientationApplied),
                TechnicalCopy.formula(record.formulaID),
                TechnicalCopy.parameters(record.parameterID),
                TechnicalFrenchChipRules.versionLine,
            ])
            if record.parameterID == TechnicalReading.heifParameterID || AnalysisRenderPolicy.isRenderIdentifier(record.parameterID) {
                details.append(TechnicalCopy.heifNotJpeg)
            }
            if AnalysisRenderPolicy.isRenderIdentifier(record.parameterID) {
                details.append(TechnicalCopy.analysisRenderScope)
            }
            details.append("Variance du laplacien et proportions de tons. Ce n'est pas une décision.")
            return TechnicalPresentation(
                rows: [
                    TechnicalMeasureRow(symbol: TechnicalCopy.sharpnessSymbol, label: TechnicalCopy.sharpnessLabel, value: sharpness),
                    TechnicalMeasureRow(symbol: TechnicalCopy.luminanceSymbol, label: TechnicalFrenchChipRules.luminanceChipLabel, value: luminanceBadge),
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