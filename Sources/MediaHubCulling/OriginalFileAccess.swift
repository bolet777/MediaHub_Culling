import AppKit
import CullingCore
import Foundation

/// Textes visibles de l'accès au fichier original.
enum OriginalFileText {
    static var revealInFinder: String { L10n.text("OriginalFile.revealInFinder") }
    static var open: String { L10n.text("OriginalFile.open") }
}

/// Remet l'original à macOS : le Finder le sélectionne, ou l'application par défaut l'ouvre. L'app ne lit ni
/// n'écrit le fichier (Principe III) ; aucun accès disque sur le fil principal. Remplacé par une sonde dans les tests.
struct OriginalFileWorkspace {
    var reveal: @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
    var open: @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }
}

extension AppModel {
    /// URL de l'original d'un fichier, sous le dossier ouvert de sa bibliothèque. `nil` hors ligne : le fichier
    /// n'est pas atteignable. Un fichier illisible reste montrable : il existe.
    func originalFileURL(of photo: Photo) -> URL? {
        guard let library = libraryList.libraries.first(where: { $0.id == photo.libraryId }),
              PreviewController.effectiveState(of: photo, in: library) != .unavailable,
              let root = sessions[photo.libraryId]?.url
        else { return nil }
        return root.appendingPathComponent(photo.relativePath)
    }

    /// Fichier consulté d'une entrée de la grille : pour un couple, le membre affiché (JPEG ou DNG).
    func originalFileURL(forEntry identity: Int64) -> URL? {
        consultedFile(forEntry: identity).flatMap(originalFileURL(of:))
    }

    /// Menu contextuel de la grille : ouvre le dossier dans le Finder et y sélectionne le fichier.
    func revealOriginalInFinder(entryIdentity: Int64) {
        guard let url = originalFileURL(forEntry: entryIdentity) else { return }
        originalFileWorkspace.reveal(url)
    }

    /// Inspecteur : ouvre le fichier montré dans l'application par défaut de macOS.
    func openOriginal(_ photo: Photo) {
        guard let url = originalFileURL(of: photo) else { return }
        originalFileWorkspace.open(url)
    }
}
