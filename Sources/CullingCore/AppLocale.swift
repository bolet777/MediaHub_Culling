import Foundation

/// Locale partagée pour formats affichés (nombres, dates). Injectable pour les tests.
public enum AppLocale {
    private final class Storage: @unchecked Sendable {
        static let shared = Storage()
        var formatting = Locale(identifier: "fr_FR")
    }

    /// Locale utilisée pour `FormatStyle`, `NumberFormatter`, comparaisons sensibles à la locale, etc.
    public static var formatting: Locale {
        get { Storage.shared.formatting }
        set { Storage.shared.formatting = newValue }
    }

    /// Réinitialise la locale française déterministe (suite de tests).
    public static func useFrenchForTests() {
        formatting = Locale(identifier: "fr_FR")
    }
}