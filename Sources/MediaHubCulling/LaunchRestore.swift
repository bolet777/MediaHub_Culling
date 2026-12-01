import CullingCore
import Foundation

/// Au lancement : rouvre l'accès conservé de chaque bibliothèque, sans nouveau
/// panneau de choix (FR-006). Le catalogue reçoit l'état résultant : `online`,
/// `missing` ou `inaccessible`.
enum LaunchRestore {
    /// Renvoie les sessions ouvertes, par identifiant de bibliothèque. Une
    /// bibliothèque absente ou inaccessible n'a pas de session mais reste dans
    /// le catalogue, photos incluses.
    static func restore(
        libraries: [Bibliotheque], access: LibraryAccess
    ) async -> [Int64: FolderSession] {
        await Task.detached(priority: .userInitiated) {
            var sessions: [Int64: FolderSession] = [:]
            for library in libraries {
                if let session = try? access.reopen(library) {
                    sessions[library.id] = session
                }
            }
            return sessions
        }.value
    }
}
