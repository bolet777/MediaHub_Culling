import CullingCore
import Foundation

/// Slice 091. Dossier choisi dans le sélecteur d'ajout, et état de la case d'écriture.
struct FolderChoice: Equatable, Sendable {
    var url: URL
    var enablesWrites: Bool
}

/// Avis de l'inspecteur : une valeur est restée dans Culling, faute d'autorisation pour ce type.
struct WriteNotice: Equatable, Sendable {
    var kind: LibraryWriteKinds
    var libraryID: Int64

    var text: String {
        switch kind {
        case .decisions: return WriteAuthorizationText.decisionNotice
        case .keywords: return WriteAuthorizationText.keywordNotice
        default: return WriteAuthorizationText.noteNotice
        }
    }
}

/// Règles de l'avis et du menu de la bibliothèque. Un type à `false` est un choix de la personne :
/// il ne produit ni avis ni activation par ces chemins, seulement par son menu propre.
enum WriteAuthorizationRules {
    /// Jamais accordé, ou accordé mais le signet ne sert plus.
    static func needsNotice(setting: Bool?, bookmarkUsable: Bool) -> Bool {
        switch setting {
        case nil: return true
        case true?: return !bookmarkUsable
        case false?: return false
        }
    }

    /// Types que le menu de la bibliothèque active : ceux jamais accordés.
    static func menuKinds(_ library: Bibliotheque) -> LibraryWriteKinds {
        LibraryWriteKinds(LibraryWriteKinds.all.members.filter { library.writeSetting($0) == nil })
    }

    /// Un type jamais accordé, ou un signet à réparer pour un type accordé.
    static func menuOffered(_ library: Bibliotheque, bookmarkUsable: Bool) -> Bool {
        if !menuKinds(library).isEmpty { return true }
        let granted = LibraryWriteKinds.all.members.contains { library.writeSetting($0) == true }
        return granted && !bookmarkUsable
    }

    /// Hors ligne, le dossier ne peut pas être désigné.
    static func menuEnabled(_ library: Bibliotheque) -> Bool {
        library.state == .online
    }

    /// Retire de la demande les types désactivés par la personne.
    static func requested(_ kinds: LibraryWriteKinds, library: Bibliotheque) -> LibraryWriteKinds {
        LibraryWriteKinds(kinds.members.filter { library.writeSetting($0) != false })
    }
}

enum WriteAuthorizationText {
    static var addCheckbox: String { L10n.text("WriteAuthorization.addCheckbox") }
    static var addExplanation: String { L10n.text("WriteAuthorization.addExplanation") }
    static func alertTitle(libraryName: String) -> String { L10n.text("WriteAuthorization.alertTitle", libraryName) }
    static func alertText(libraryName: String) -> String { L10n.text("WriteAuthorization.alertText", libraryName) }
    static var continueButton: String { L10n.text("WriteAuthorization.continueButton") }
    static func panelTitle(libraryName: String) -> String { L10n.text("WriteAuthorization.panelTitle", libraryName) }
    static func panelMessage(libraryName: String) -> String { L10n.text("WriteAuthorization.panelMessage", libraryName) }
    static var noteNotice: String { L10n.text("WriteAuthorization.noteNotice") }
    static var decisionNotice: String { L10n.text("WriteAuthorization.decisionNotice") }
    static var keywordNotice: String { L10n.text("WriteAuthorization.keywordNotice") }
    static var noticeButton: String { L10n.text("WriteAuthorization.noticeButton") }
    static var libraryMenu: String { L10n.text("WriteAuthorization.libraryMenu") }
}

/// Parcours d'autorisation, hors d'`AppModel`. Signet utilisable : rien ne s'ouvre. Sinon le message
/// préalable, puis le sélecteur placé sur le parent ; le dossier désigné devient le signet d'écriture.
/// Aucune activation n'est faite ici : l'appelant choisit les types.
@MainActor
final class WriteAuthorizationFlow {
    enum Outcome: Equatable {
        /// Le signet s'ouvre, ou vient d'être pris.
        case ready
        /// « Pas maintenant » ou Annuler : rien ne change.
        case declined
        /// Autre dossier, ou signet impossible : texte à montrer.
        case refused(String)
    }

    private let confirm: @MainActor (String) -> Bool
    private let chooseFolder: @MainActor () -> URL?

    init(confirm: @escaping @MainActor (String) -> Bool, chooseFolder: @escaping @MainActor () -> URL?) {
        self.confirm = confirm
        self.chooseFolder = chooseFolder
    }

    func ensureBookmark(
        for library: Bibliotheque,
        opens: () -> Bool,
        grant: (URL) throws -> Void
    ) -> Outcome {
        if opens() { return .ready }
        guard confirm(library.name) else { return .declined }
        FolderPicker.grantContext = (library.name, URL(fileURLWithPath: library.lastPath))
        guard let url = chooseFolder() else { return .declined }
        do {
            try grant(url)
            return .ready
        } catch CatalogError.writeGrantMismatch {
            return .refused(FileWriteCopy.grantMismatch(libraryName: library.name))
        } catch {
            return .refused(FileWriteCopy.blocked(fileName: library.name, reason: .access, detail: nil))
        }
    }
}
