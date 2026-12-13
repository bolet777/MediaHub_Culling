import Foundation

/// Mots de l'affichage `chips-v1`. Aucun décodage, aucune écriture.
/// Les coupures décrivent les nombres déjà enregistrés. Elles ne notent pas une photo.
public enum TechnicalChipRules {
    public static let version = "chips-v1"
    public static let luminanceLowerCut = 0.40
    public static let luminanceUpperCut = 0.60
    public static let toneFewCut = 0.05
    public static let toneLargeCut = 0.20

    public enum SharpnessBadge: String, Sendable {
        case unevaluated
        case unavailable
    }

    public enum LuminanceBadge: String, Sendable {
        case dark
        case middle
        case bright
    }

    public enum ToneBadge: String, Sendable {
        case none
        case few
        case some
        case large
    }

    /// Une variance absente, négative ou non finie n'est pas une qualification.
    public static func varianceIsUsable(_ variance: Double?) -> Bool {
        guard let variance else { return false }
        return variance.isFinite && variance >= 0
    }

    public static func sharpnessBadge(_ variance: Double?) -> SharpnessBadge {
        varianceIsUsable(variance) ? .unevaluated : .unavailable
    }

    /// `nil` : nombre absent, non fini, ou hors de 0 à 1.
    public static func luminanceBadge(_ value: Double) -> LuminanceBadge? {
        guard unit(value) else { return nil }
        if value < luminanceLowerCut { return .dark }
        if value > luminanceUpperCut { return .bright }
        return .middle
    }

    public static func toneBadge(_ proportion: Double) -> ToneBadge? {
        guard unit(proportion) else { return nil }
        if proportion == 0 { return ToneBadge.none }
        if proportion < toneFewCut { return .few }
        if proportion > toneLargeCut { return .large }
        return .some
    }

    public struct VarianceFact: Equatable, Sendable {
        public var usable: Bool
        public var value: Double?

        public init(variance: Double?) {
            usable = varianceIsUsable(variance)
            value = variance
        }
    }

    public static func varianceFact(_ variance: Double?) -> VarianceFact {
        VarianceFact(variance: variance)
    }

    private static func unit(_ value: Double) -> Bool {
        value.isFinite && value >= 0 && value <= 1
    }
}