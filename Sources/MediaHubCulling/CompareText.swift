import CullingCore
import Foundation

/// Textes de la comparaison de deux photos (slice 010, `contracts/comparaison.md`, section 2). **Pur** : aucun accès
/// à AppKit, testé comme texte (jamais écouté avec VoiceOver). La slice **permet de regarder** ; elle ne juge pas et
/// ne recommande jamais une photo : aucun mot de jugement (FR-019).
enum CompareText {
    static let title = "Comparaison"
    static let backToGrid = ViewerText.backToGrid
    static let activeLabel = "Active"
    static let inactiveAccessibility = "photo inactive"
    static let removedFromList = "Cette photo n'est plus dans la liste."
    /// Raison affichée à côté de l'option d'avance automatique pendant la comparaison (valeur non modifiée).
    static let advanceDisabled = "Inactif pendant la comparaison"
    static let advanceDisabledHelp = "L'option garde sa valeur : elle agit de nouveau au retour à la grille."

    /// Aide de la barre. Tab agit **seulement** quand le clavier est dans la zone de comparaison.
    static let help = "Tab : changer de photo active · ← → : remplacer la photo active · Z : 100 % · Échap : retour"
    static let helpDetail = """
        Tab (ou un clic sur un volet) change la photo active, seulement quand le clavier est dans la zone de \
        comparaison ; Contrôle + Tab ou un clic ailleurs rend le clavier aux autres contrôles. Z, le déplacement \
        (glisser, molette, Maj + flèches) et les décisions (P, R, X, U) agissent sur la photo active seulement.
        """

    /// Bandeau de la grille : « Photo à comparer : nom. Sélectionnez-en une autre et appuyez sur C. Échap annule. »
    static func markBannerGrid(name: String, unavailable: Bool = false) -> String {
        "Photo à comparer : \(name)\(unavailable ? " (indisponible)" : ""). Sélectionnez-en une autre et appuyez sur C. Échap annule."
    }

    /// Bandeau de la vue agrandie.
    static func markBannerViewer(name: String, unavailable: Bool = false) -> String {
        "À comparer : \(name)\(unavailable ? " (indisponible)" : ""). Allez à une autre photo et appuyez sur C."
    }

    /// Ce qu'une photo **marquée mais devenue indisponible** devient : la marque reste (la photo est toujours dans la
    /// liste), le bandeau le dit, et la comparaison l'ouvrira avec son volet « indisponible ».
    static let markedUnavailableNote = "La marque reste tant que la photo est dans la liste ; C sur elle ou Échap l'annule."

    private static let french = AppLocale.formatting

    private static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = french
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private static func millions(_ value: Int) -> String {
        value <= 1 ? "\(value) million" : "\(grouped(value)) millions"
    }

    /// « 100 % indisponible pour cette photo : 56 millions de pixels, plus 48 millions déjà chargés pour l'autre photo,
    /// dépassent les 100 millions disponibles pour deux photos. Repassez l'autre photo en mode ajusté (Z), puis
    /// réessayez. » Les pixels de la photo et ceux déjà chargés sont arrondis **vers le haut**, le total **vers le
    /// bas** : on ne lit jamais un refus qui n'en serait pas un. Ce sont des **pixels pondérés**, pas des octets.
    static func budgetRefusal(requested: Int, others: Int, total: Int) -> String {
        let shown = Int((Double(requested) / 1_000_000).rounded(.up))
        let loaded = Int((Double(others) / 1_000_000).rounded(.up))
        let allowed = Int((Double(total) / 1_000_000).rounded(.down))
        return "100 % indisponible pour cette photo : \(millions(shown)) de pixels, plus \(millions(loaded)) déjà chargés pour l'autre photo, dépassent les \(millions(allowed)) disponibles pour deux photos. Repassez l'autre photo en mode ajusté (Z), puis réessayez."
    }

    /// Libellé du côté, pour l'accessibilité.
    static func paneName(left: Bool) -> String { left ? "Photo de gauche" : "Photo de droite" }

    /// « Photo de droite, active : IMG_1.jpg · 3 sur 30. Décision : Conserver. Ajusté : 31 % »
    static func paneAccessibility(
        left: Bool, isActive: Bool, name: String, position: Int?, count: Int, decision: String, indication: String
    ) -> String {
        var parts = [paneName(left: left) + (isActive ? ", active" : ", " + inactiveAccessibility)]
        var title = name
        if let position { title = ViewerText.nameAndPosition(name: name, position: position, count: count) }
        parts.append(title)
        parts.append("Décision : \(decision)")
        parts.append(indication)
        return parts.joined(separator: ". ")
    }

    /// Libellé VoiceOver du bouton de retour.
    static func backAccessibility(activeName: String) -> String {
        "\(backToGrid), photo active : \(activeName)"
    }

    /// Mots qui jugeraient ou recommanderaient une photo : jamais dans l'interface de cette slice.
    static let forbiddenWords = [
        "meilleure", "meilleur", "gagnante", "gagnant", "recommandée", "recommandé", "net", "nette", "flou", "floue",
        "netteté vérifiée", "qualité", "HD",
    ]

    static func forbiddenWord(in text: String) -> String? {
        for word in forbiddenWords {
            let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}])"
            if text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return word }
        }
        return nil
    }
}
