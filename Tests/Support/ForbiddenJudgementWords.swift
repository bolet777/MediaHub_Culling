import CullingCore
import Foundation

/// Mots de jugement interdits dans l'interface, par langue déclarée du produit.
/// Les listes ne vivent pas dans `Sources/` ; les tests parcourent `declaredLanguages()`.
public enum ForbiddenJudgementWords {
    public enum Domain: String, CaseIterable, Sendable {
        case viewer
        case compare
        case contentSearch
        case similarPhotoSearch
        case technical
    }

    /// Langues du catalogue produit (aligné sur `LocalizationCatalogTests`).
    public static func declaredLanguages() -> [String] {
        AppLanguage.shippedLanguages.map(\.languageCode)
    }

    public static func words(for language: String, domain: Domain) -> [String] {
        switch language {
        case "fr":
            return frenchWords(domain)
        case "en":
            return englishWords(domain)
        default:
            return []
        }
    }

    private static func englishWords(_ domain: Domain) -> [String] {
        switch domain {
        case .viewer:
            return ["sharp", "sharpness", "blurry", "blur", "HD", "quality", "best", "worst", "bad", "good"]
        case .compare:
            return [
                "sharp", "sharpness", "blurry", "blur", "HD", "quality",
                "best", "worst", "bad", "good", "recommended", "winner",
            ]
        case .contentSearch, .similarPhotoSearch:
            return [
                "probability", "confidence", "certainty", "recognized", "identified", "correspond",
                "percentage", "%", "score", "best", "worst", "bad", "good", "blurry", "quality",
            ]
        case .technical:
            return [
                "bad", "blurry", "sharp", "underexposed", "overexposed",
                "best", "worst", "quality", "blown", "clipped", "keep", "reject",
            ]
        }
    }

    private static func frenchWords(_ domain: Domain) -> [String] {
        switch domain {
        case .viewer:
            return ["net", "nette", "flou", "floue", "netteté vérifiée", "HD", "qualité"]
        case .compare:
            return [
                "meilleure", "meilleur", "gagnante", "gagnant", "recommandée", "recommandé",
                "net", "nette", "flou", "floue", "netteté vérifiée", "qualité", "HD",
            ]
        case .contentSearch, .similarPhotoSearch:
            return [
                "probabilité", "confiance", "certitude", "reconnu", "identifié", "correspond",
                "pourcentage", "%", "score",
            ]
        case .technical:
            return [
                "mauvaise", "ratée", "floue", "mal exposée", "sous-exposée", "surexposée",
                "meilleure", "garder", "rejeter", "conserver", "bouchée", "bouché", "brûlée", "brûlé",
            ]
        }
    }
}

/// Détecte un mot de jugement entier dans un texte (insensible à la casse).
public enum ForbiddenJudgementScan {
    public static func forbiddenWord(in text: String, words: [String]) -> String? {
        for word in words {
            let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}])"
            if text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                return word
            }
        }
        return nil
    }
}