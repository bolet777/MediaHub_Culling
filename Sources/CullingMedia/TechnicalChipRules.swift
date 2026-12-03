import Foundation

/// Mots de l'affichage `chips-v1`. Aucun décodage, aucune écriture.
/// Les coupures décrivent les nombres déjà enregistrés. Elles ne notent pas une photo.
public enum TechnicalChipRules {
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
