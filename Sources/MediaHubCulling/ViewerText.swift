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
    static let backToGrid = "Retour à la grille"
    static let provisional = "Vignette provisoire"
    static let loadingFull = "Chargement de la pleine résolution…"
    static let actual = "100 % : 1 pixel de l'image = 1 pixel physique de l'écran."
    static let actualSmallerThanZone = "L'image est plus petite que la zone : elle n'est pas agrandie."
    static let alreadyActual = "Cette photo est déjà à 100 %."
    static let zoomUnavailable = "Cette photo n'a pas de pleine résolution à afficher."
    static let fullFailed = "100 % indisponible : la pleine résolution n'a pas pu être lue."
    static let fittedHelp = "Image réduite à la taille de la fenêtre. Passez à 100 % (Z) pour examiner les détails."
    static let scaleHelp = "100 % est relatif à l'affichage du système ; en mode d'échelle non natif, le panneau peut rééchantillonner."
    static let loadingFit = "Chargement de l'image…"

    // Textes existants de l'aperçu, repris tels quels.
    static let unreadableTitle = "Image illisible"
    static let unreadableDetail = "Ce fichier a une extension prise en charge mais ImageIO n'y trouve pas d'image. Il est conservé dans la liste."
    static let unavailableTitle = "Photo indisponible"
    static let unavailableAbsent = "Photo indisponible : le dossier est absent."
    static let unavailableDenied = "Photo indisponible : l'accès au dossier est refusé."
    static let goneMessage = "Ce fichier ne peut pas être affiché. Il reste dans la liste."

    /// Mots qui jugeraient la photo : jamais dans l'interface de cette slice.
    static let forbiddenWords = ["net", "nette", "flou", "floue", "netteté vérifiée", "HD", "qualité"]

    private static let french = AppLocale.formatting

    private static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = french
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// « IMG_1015.jpg · 12 sur 240 »
    static func nameAndPosition(name: String, position: Int, count: Int) -> String {
        "\(name) · \(grouped(position)) sur \(grouped(count))"
    }

    /// « 6 000 × 4 000 px » (image **orientée**).
    static func dimensions(width: Int, height: Int) -> String {
        "\(grouped(width)) × \(grouped(height)) px"
    }

    /// « Ajusté : 38 % »
    static func fitted(percent: Int) -> String { "Ajusté : \(percent) %" }

    /// « 100 % indisponible : image trop grande (108 millions de pixels, limite 100 millions). »
    /// Le nombre de pixels est arrondi **vers le haut**, la limite **vers le bas** : on ne lit jamais
    /// « 100 millions, limite 100 millions » pour un refus.
    static func refusedTooLarge(pixels: Int, limit: Int) -> String {
        let shown = Int((Double(pixels) / 1_000_000).rounded(.up))
        let allowed = Int((Double(limit) / 1_000_000).rounded(.down))
        return "100 % indisponible : image trop grande (\(millions(shown)) de pixels, limite \(millions(allowed)))."
    }

    private static func millions(_ value: Int) -> String {
        value <= 1 ? "\(value) million" : "\(grouped(value)) millions"
    }

    /// Libellé VoiceOver du bouton : « Retour à la grille, photo 12 sur 240 »
    static func backAccessibility(position: Int, count: Int) -> String {
        "\(backToGrid), photo \(grouped(position)) sur \(grouped(count))"
    }

    /// Texte de l'indication de niveau.
    static func indication(for level: ViewerLevel) -> String {
        switch level {
        case .loading: return loadingFit
        case .provisional: return provisional
        case let .fitted(percent): return fitted(percent: percent)
        case let .scaled(percent): return "\(percent) %"
        case .loadingFull: return loadingFull
        case .actual: return "100 %"
        case let .actualRefused(pixels, limit): return refusedTooLarge(pixels: pixels, limit: limit)
        case let .actualRefusedBudget(requested, others, total): return CompareText.budgetRefusal(requested: requested, others: others, total: total)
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

    /// Le mot interdit trouvé dans `text`, s'il y en a un (mot entier, sans tenir compte de la casse).
    static func forbiddenWord(in text: String) -> String? {
        for word in forbiddenWords {
            let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}])"
            if text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return word }
        }
        return nil
    }
}
