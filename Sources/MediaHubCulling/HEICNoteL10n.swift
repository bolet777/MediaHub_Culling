import Foundation

enum HEICNoteL10n {
    static func message(forLocalizationKey key: String) -> String? {
        guard key.hasPrefix("HEICNoteRefusal.") else { return nil }
        return L10n.text(key)
    }

    static func localizedDiagnostic(_ detail: String?) -> String? {
        guard let detail else { return nil }
        return message(forLocalizationKey: detail) ?? detail
    }
}