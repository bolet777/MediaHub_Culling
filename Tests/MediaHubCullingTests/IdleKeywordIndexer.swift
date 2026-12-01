import CullingCore
import CullingMedia
import Foundation

/// Indexeur qui ne lit rien et n'écrit rien dans le catalogue.
///
/// Pour les suites qui ouvrent une seconde connexion SQLite brute pendant que
/// le modèle tourne (`TestCatalog.rawExecute`, `rawQuery`) : la lecture des
/// mots-clés écrit en arrière-plan, et une connexion de test pouvait tomber sur
/// son verrou d'écriture (« database is locked »). Plutôt que de faire attendre
/// la connexion de test, ces suites n'ont simplement pas d'écrivain concurrent :
/// elles ne testent pas les mots-clés.
struct IdleKeywordIndexer: KeywordIndexing {
    func run(
        library: Bibliotheque, root: URL, sidecarFiles: [SidecarFile], retryUnreadable: Bool,
        progress: @Sendable (Int, Int) -> Void
    ) async -> KeywordIndexOutcome {
        .completed(read: 0, failedPhotos: 0)
    }
}
