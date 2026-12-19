import CullingCore
import SwiftUI

// MARK: - Textes

enum LibraryText {
    static var sectionTitle: String { L10n.text("LibraryText.sectionTitle") }
    static var addFolderAccessibility: String { L10n.text("LibraryText.addFolderAccessibility") }
    static var addFolderHelp: String { L10n.text("LibraryText.addFolderHelp") }
    static var withdrawMenu: String { L10n.text("LibraryText.withdrawMenu") }
    static var withdraw: String { L10n.text("LibraryText.withdraw") }
    static var cancel: String { L10n.text("LibraryText.cancel") }

    static func withdrawalTitle(_ name: String) -> String { L10n.text("LibraryText.withdrawalTitle", name) }

    /// Fichiers intacts, données de Culling conservées. Ne promet pas qu'un chemin
    /// suffirait à retrouver la bibliothèque : le volume peut contredire le chemin.
    static var withdrawalMessage: String { L10n.text("LibraryText.withdrawalMessage") }

    /// Dossier vide : le DNG est accepté, les autres RAW ne le sont pas.
    static var emptyFolderDetail: String { L10n.text("LibraryText.emptyFolderDetail") }

    static var volumeRefusal: String { L10n.text("LibraryText.volumeRefusal") }

    /// L'accueil ne promet pas un dossier figé : la lecture vient d'abord,
    /// puis chaque écriture après son propre accord.
    static var welcomeDetail: String { L10n.text("LibraryText.welcomeDetail") }
}
