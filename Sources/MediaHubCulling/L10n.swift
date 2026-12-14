import CullingCore
import Foundation

/// Point d'accès unique aux textes localisés de l'application (catalogue `Localizable`).
enum L10n {
    static let table = "Localizable"

    /// Bundle qui contient le catalogue compilé. Injecté dans les tests.
    static var bundle: Bundle = resolveStringsBundle(main: .main)

    /// Locale de lecture des chaînes — dérivée de `AppLanguage`.
    static var locale: Locale {
        get { AppLanguage.current.presentationLocale }
        set {
            if let lang = AppLanguage.resolvingLocalizationCode(newValue.identifier) {
                AppLanguage.apply(lang)
            }
        }
    }

    /// En debug, déclencher une assertion si un `.app` n'a pas de bundle de localisation (désactivé dans certains tests).
    static var assertOnMissingLocalizationInApp = true

    static func resetForTests() {
        bundle = resolveStringsBundle(main: .main)
        AppLocale.useFrenchForTests()
    }

    /// Libellé simple sans pluriel.
    static func text(_ key: String) -> String {
        String(
            localized: String.LocalizationValue(key),
            table: table,
            bundle: localeBundle,
            locale: locale
        )
    }

    /// Chaîne avec variation de pluriel (`Localizable.stringsdict`).
    static func plural(_ key: String, count: Int) -> String {
        let format = localeBundle.localizedString(forKey: key, value: nil, table: table)
        return String(format: format, locale: locale, count)
    }

    /// Le compte brut sélectionne la variation ; le nombre affiché peut suivre `AppLocale`.
    static func plural(_ key: String, count: Int, arguments: CVarArg...) -> String {
        let format = localeBundle.localizedString(forKey: key, value: nil, table: table)
        return String(format: format, locale: locale, arguments: [count] + arguments)
    }

    static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// « n photo(s) » avec nombre formaté via `AppLocale`.
    static func photoCount(_ count: Int) -> String {
        let number = count.formatted(.number.locale(AppLocale.formatting))
        let format = localeBundle.localizedString(forKey: "Format.photoCount", value: nil, table: table)
        return String(format: format, locale: locale, count, number)
    }

    private static var localeBundle: Bundle {
        let code = locale.language.languageCode?.identifier ?? "fr"
        if let path = bundle.path(forResource: code, ofType: "lproj"),
           let nested = Bundle(path: path) {
            return nested
        }
        return bundle
    }

    private static let auxiliaryBundleNames = ["MediaHubCulling_MediaHubCulling", "MediaHubCulling"]

    /// Résout le bundle des ressources SwiftPM ou copié dans le `.app` assemblé à la main.
    static func resolveStringsBundle(main: Bundle) -> Bundle {
        if let nested = auxiliaryBundle(in: main) { return nested }
        if main.bundleURL.pathExtension == "app",
           let resources = Bundle(url: main.bundleURL.appendingPathComponent("Contents/Resources", isDirectory: true)),
           let nested = auxiliaryBundle(in: resources) {
            return nested
        }
        if main.bundleURL.pathExtension == "app" {
            #if DEBUG
            if assertOnMissingLocalizationInApp {
                assertionFailure(
                    "Bundle de localisation absent dans le .app : \(main.bundleURL.path)"
                )
            }
            #endif
            return main
        }
        return .module
    }

    private static func auxiliaryBundle(in host: Bundle) -> Bundle? {
        for name in auxiliaryBundleNames {
            if let url = host.url(forResource: name, withExtension: "bundle"),
               let nested = Bundle(url: url) {
                return nested
            }
        }
        return nil
    }
}