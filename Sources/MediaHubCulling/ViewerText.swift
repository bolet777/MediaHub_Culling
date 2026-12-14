import CullingCore
import Foundation

/// Ce que la vue agrandie montre comme **niveau d'image** (`data-model.md`, section 1) : **dérivé**, jamais stocké.
/// Dit toujours ce qui est réellement affiché, jamais mieux.
enum ViewerLevel: Equatable {
    /// Rien n'est encore prêt (ni vignette ni image ajustée).
    case loading
    /// Vignette déjà en mémoire, agrandie à la zone : **provisoire**, jamais un contrôle de netteté.
    case provisional
    /// Image ajustée à la zone, réduite : `percent` est le zoom réel (jamais 100).
    case fitted(percent: Int)
    /// Zoom continu entre ajusté et 100 % (slice 033).
    case scaled(percent: Int)
    /// 100 % demandé, pleine résolution en cours de lecture ; l'image ajustée reste, non agrandie.
    case loadingFull
    /// 100 % : image décodée sans réduction, dessinée à zoom 1, un pixel d'image par pixel physique.
    case actual
    case actualRefused(pixels: Int, limit: Int)
    /// Slice 010 : les deux pleines résolutions dépasseraient le budget **partagé** de la comparaison.
    case actualRefusedBudget(requested: Int, others: Int, total: Int)
    case actualFailed
    /// ImageIO ne trouve pas d'image dans le fichier.
    case unreadable
    /// Dossier absent ou accès refusé.
    case unavailable(denied: Bool)
    /// Le fichier n'existe plus depuis la liste.
    case gone
}

/// Textes de la vue agrandie (`contracts/vue-agrandie.md`, section 3). **Pur** : aucun accès à AppKit, testé
/// comme texte. La slice **permet de regarder** ; elle ne juge pas : aucun mot de jugement (FR-019).
enum ViewerText {
    static var backToGrid: String { L10n.text("ViewerText.backToGrid") }
    static var provisional: String { L10n.text("ViewerText.provisional") }
    static var loadingFull: String { L10n.text("ViewerText.loadingFull") }
    static var actual: String { L10n.text("ViewerText.actual") }
    static var actualSmallerThanZone: String { L10n.text("ViewerText.actualSmallerThanZone") }
    static var alreadyActual: String { L10n.text("ViewerText.alreadyActual") }
    static var zoomUnavailable: String { L10n.text("ViewerText.zoomUnavailable") }
    static var fullFailed: String { L10n.text("ViewerText.fullFailed") }
    static var fittedHelp: String { L10n.text("ViewerText.fittedHelp") }
    static var scaleHelp: String { L10n.text("ViewerText.scaleHelp") }
    static var loadingFit: String { L10n.text("ViewerText.loadingFit") }

    static var unreadableTitle: String { L10n.text("ViewerText.unreadableTitle") }
    static var unreadableDetail: String { L10n.text("ViewerText.unreadableDetail") }
    static var unavailableTitle: String { L10n.text("ViewerText.unavailableTitle") }
    static var unavailableAbsent: String { L10n.text("ViewerText.unavailableAbsent") }
    static var unavailableDenied: String { L10n.text("ViewerText.unavailableDenied") }
    static var goneMessage: String { L10n.text("ViewerText.goneMessage") }

    /// « IMG_1015.jpg · 12 sur 240 »
    static func nameAndPosition(name: String, position: Int, count: Int) -> String {
        L10n.text("ViewerText.nameAndPosition", name, L10n.number(position), L10n.number(count))
    }

    /// « 6 000 × 4 000 px » (image **orientée**).
    static func dimensions(width: Int, height: Int) -> String {
        L10n.text("ViewerText.dimensions", L10n.number(width), L10n.number(height))
    }

    /// « Ajusté : 38 % »
    static func fitted(percent: Int) -> String { L10n.text("ViewerText.fitted", percent) }

    /// « 100 % indisponible : image trop grande (108 millions de pixels, limite 100 millions). »
    static func refusedTooLarge(pixels: Int, limit: Int) -> String {
        let shown = Int((Double(pixels) / 1_000_000).rounded(.up))
        let allowed = Int((Double(limit) / 1_000_000).rounded(.down))
        return L10n.text(
            "ViewerText.refusedTooLarge",
            millionsLabel(shown),
            millionsLabel(allowed)
        )
    }

    private static func millionsLabel(_ value: Int) -> String {
        value <= 1
            ? L10n.text("ViewerText.millions.one", value)
            : L10n.text("ViewerText.millions.many", L10n.number(value))
    }

    /// Libellé VoiceOver du bouton : « Retour à la grille, photo 12 sur 240 »
    static func backAccessibility(position: Int, count: Int) -> String {
        L10n.text("ViewerText.backAccessibility", backToGrid, L10n.number(position), L10n.number(count))
    }

    /// Texte de l'indication de niveau.
    static func indication(for level: ViewerLevel) -> String {
        switch level {
        case .loading: return loadingFit
        case .provisional: return provisional
        case let .fitted(percent): return fitted(percent: percent)
        case let .scaled(percent): return L10n.text("ViewerText.scaledPercent", percent)
        case .loadingFull: return loadingFull
        case .actual: return L10n.text("ViewerText.actualShort")
        case let .actualRefused(pixels, limit): return refusedTooLarge(pixels: pixels, limit: limit)
        case let .actualRefusedBudget(requested, others, total):
            return CompareText.budgetRefusal(requested: requested, others: others, total: total)
        case .actualFailed: return fullFailed
        case .unreadable: return unreadableTitle
        case .unavailable: return unavailableTitle
        case .gone: return goneMessage
        }
    }

    /// Aide qui accompagne l'indication (info-bulle, ligne secondaire).
    static func help(for level: ViewerLevel, imageFitsZone: Bool = false) -> String? {
        switch level {
        case .fitted, .scaled: return fittedHelp
        case .actual: return imageFitsZone ? actual + " " + actualSmallerThanZone : actual
        case .provisional, .loadingFull: return nil
        case .unreadable: return unreadableDetail
        case let .unavailable(denied): return denied ? unavailableDenied : unavailableAbsent
        case .gone: return nil
        case .loading, .actualRefused, .actualRefusedBudget, .actualFailed: return nil
        }
    }

    /// Texte de Z quand il n'a pas d'effet : photo illisible, indisponible ou disparue.
    static func zoomNotice(for level: ViewerLevel) -> String? {
        switch level {
        case .unreadable, .unavailable, .gone: return zoomUnavailable
        default: return nil
        }
    }
}