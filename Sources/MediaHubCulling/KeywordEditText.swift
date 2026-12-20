import Foundation

/// Slice 098 : textes du retrait, de l'historique, des pastilles et du menu d'ajout des mots-clés.
/// Tout passe par `Localizable.xcstrings`.
enum KeywordEditText {
    // MARK: Historique (menu Édition)

    static func addActionName(_ keyword: String) -> String {
        L10n.text("KeywordEditText.addActionName", keyword)
    }

    static func removeActionName(_ keyword: String) -> String {
        L10n.text("KeywordEditText.removeActionName", keyword)
    }

    // MARK: Avis

    /// Retrait demandé sur des photos dont le fichier porte le mot-clé : il y reste, le fichier n'est pas modifié.
    static func keptInFile(count: Int) -> String {
        L10n.plural("KeywordEditText.keptInFile", count: count, arguments: L10n.number(count))
    }

    static var notSaved: String { AppShellText.keywordAssociationNotSaved }

    // MARK: Pastilles

    static func removeLabel(_ keyword: String) -> String {
        L10n.text("KeywordEditText.removeLabel", keyword)
    }

    /// `count` : photos ciblées d'où la croix retire vraiment le mot-clé.
    static func removeHelp(count: Int) -> String {
        L10n.plural("KeywordEditText.removeHelp", count: count, arguments: L10n.number(count))
    }

    static var removeUnavailable: String { L10n.text("KeywordEditText.removeUnavailable") }

    /// Infobulle d'une pastille partielle : nom, provenance, couverture, puis le geste du clic.
    static func partialChipHelp(_ keyword: String, source: String, present: Int, targeted: Int) -> String {
        L10n.text("KeywordEditText.partialChipHelp", keyword, source, L10n.number(present), L10n.number(targeted))
    }

    // MARK: Menu d'ajout

    static var searchHelp: String { L10n.text("KeywordEditText.searchHelp") }
    static var addHelp: String { L10n.text("KeywordEditText.addHelp") }
    static var partialHelp: String { L10n.text("KeywordEditText.partialHelp") }
    static var commonHelp: String { L10n.text("KeywordEditText.commonHelp") }
    static var emptyLibrary: String { L10n.text("KeywordEditText.emptyLibrary") }
    static var noMatch: String { L10n.text("KeywordEditText.noMatch") }
}
