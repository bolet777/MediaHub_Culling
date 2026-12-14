import Foundation

/// Langue d'affichage de l'application — source unique pour textes et formats.
public enum AppLanguage: String, Sendable, CaseIterable {
    case fr
    case en

    /// Langues livrées dans le binaire / déclarées dans `CFBundleLocalizations`.
    /// Ajouter `.en` ici quand la slice 054 remplace les valeurs `[TEST en]`.
    public static let shippedLanguages: [AppLanguage] = [.fr]

    public var languageCode: String { rawValue }

    /// Locale de lecture du catalogue et de formatage (`fr` → `fr_FR`, `en` → `en_US`).
    public var presentationLocale: Locale {
        switch self {
        case .fr: Locale(identifier: "fr_FR")
        case .en: Locale(identifier: "en_US")
        }
    }

    public static var current: AppLanguage { Storage.shared.current }

    /// Résout la langue depuis les préférences système (parmi les langues livrées, repli `fr`),
    /// puis applique `AppLocale`. En debug seulement, `CULLING_FORCE_LANGUAGE` peut forcer
    /// une langue du catalogue sans la livrer (ex. `en` pour prévisualiser les `[TEST en]`).
    public static func bootstrapForRunningApp(bundle: Bundle = .main) {
        if let forced = forcedLanguageFromEnvironment() {
            apply(forced)
            return
        }
        let codes = preferredLanguageCodes ?? Locale.preferredLanguages
        apply(resolveDisplayLanguage(preferredLanguageCodes: codes, bundle: bundle))
    }

    public static func apply(_ language: AppLanguage) {
        Storage.shared.current = language
    }

    /// Préférences injectées pour les tests (remplace `Locale.preferredLanguages`).
    public static var preferredLanguageCodes: [String]? {
        get { Storage.shared.preferredLanguageCodes }
        set { Storage.shared.preferredLanguageCodes = newValue }
    }

    public static func resetResolutionStateForTests() {
        preferredLanguageCodes = nil
        #if DEBUG
        forcedLanguageForTests = nil
        #endif
    }

    #if DEBUG
    /// Simule `CULLING_FORCE_LANGUAGE` dans les tests sans relancer le processus.
    public static var forcedLanguageForTests: AppLanguage?
    #endif

    /// Interprète un identifiant de locale ou un code langue du bundle.
    public static func resolvingLocalizationCode(_ code: String) -> AppLanguage? {
        let id = Locale(identifier: code).language.languageCode?.identifier ?? code
        let base = id.split(separator: "-").first.map(String.init) ?? id
        return AppLanguage(rawValue: base)
    }

    public static func resolveDisplayLanguage(
        preferredLanguageCodes: [String],
        shipped: [AppLanguage] = shippedLanguages,
        bundle: Bundle = .main
    ) -> AppLanguage {
        let shippedCodes = localizationCodes(for: shipped, bundle: bundle)
        guard !preferredLanguageCodes.isEmpty else { return .fr }

        // `from:` = langues disponibles (livrées) ; `forPreferences:` = préférences utilisateur.
        let ranked = Bundle.preferredLocalizations(
            from: shippedCodes,
            forPreferences: preferredLanguageCodes
        )
        for code in ranked {
            guard let lang = resolvingLocalizationCode(code), shipped.contains(lang) else { continue }
            if userPreferences(preferredLanguageCodes, include: lang) { return lang }
        }
        return .fr
    }

    /// Codes passés à `Bundle.preferredLocalizations(from:)` — les langues livrées, sans filtrer
    /// `bundle.localizations` (voir `specs/053-infrastructure-multilingue/research.md` § résolution).
    private static func localizationCodes(for shipped: [AppLanguage], bundle: Bundle) -> [String] {
        _ = bundle
        return shipped.map(\.languageCode)
    }

    private static func userPreferences(_ preferredLanguageCodes: [String], include language: AppLanguage) -> Bool {
        preferredLanguageCodes.contains { resolvingLocalizationCode($0) == language }
    }

    private static func forcedLanguageFromEnvironment() -> AppLanguage? {
        #if DEBUG
        if let forced = forcedLanguageForTests { return forced }
        guard let raw = ProcessInfo.processInfo.environment["CULLING_FORCE_LANGUAGE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty
        else { return nil }
        return resolvingLocalizationCode(raw)
        #else
        return nil
        #endif
    }

    private final class Storage: @unchecked Sendable {
        static let shared = Storage()
        var current: AppLanguage = .fr
        var preferredLanguageCodes: [String]?
    }
}

/// Comparaisons de libellés affichés (personnes, collections, rapprochements…).
public enum AppLocaleSorting {
    public static func caseInsensitiveAscending(_ lhs: String, _ rhs: String) -> Bool {
        let order = lhs.compare(rhs, options: [.caseInsensitive], locale: AppLocale.formatting)
        return order == .orderedAscending
    }

    /// Tri des noms de personne : en français, conserve l'ordre binaire sur `.lowercased()` (non-régression) ;
    /// en anglais, ordre selon la locale de formatage.
    public static func personDisplayNameAscending(_ lhs: String, _ rhs: String) -> Bool {
        switch AppLanguage.current {
        case .en:
            return caseInsensitiveAscending(lhs, rhs)
        case .fr:
            let lhsL = lhs.lowercased(), rhsL = rhs.lowercased()
            return lhsL != rhsL ? lhsL < rhsL : lhs < rhs
        }
    }
}