import Foundation

/// Locale partagée pour formats affichés (nombres, dates). Dérivée de `AppLanguage`.
public enum AppLocale {
    /// Locale utilisée pour `FormatStyle`, `NumberFormatter`, comparaisons sensibles à la locale, etc.
    public static var formatting: Locale {
        AppLanguage.current.presentationLocale
    }

    /// Réinitialise la langue française déterministe (suite de tests).
    public static func useFrenchForTests() {
        AppLanguage.apply(.fr)
        AppLanguage.resetResolutionStateForTests()
    }
}