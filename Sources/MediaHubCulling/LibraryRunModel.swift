import Combine
import CullingMedia
import Foundation

/// Chantier C15 : état de la découverte et de la lecture des mots-clés de la bibliothèque affichée (avancement,
/// relance en cours, fraîcheur, bilan d'actualisation). `AppModel` lance la tâche, garde la portée de travail et
/// applique la fin de la découverte ; ce modèle garde ce que les vues affichent et ses transitions.
@MainActor
final class LibraryRunModel: ObservableObject {
    @Published private(set) var discovery: DiscoveryStatus = .idle
    /// Avancement de la lecture des mots-clés de la bibliothèque affichée.
    @Published private(set) var keywordIndexing: KeywordIndexingStatus = .idle
    /// Découverte et lecture de la bibliothèque affichée en cours, et d'où elles viennent
    /// (`nil` : aucune). Posé **de façon synchrone** au lancement et levé à la toute fin,
    /// entre la découverte et la lecture comprises : une demande d'actualisation qui
    /// arrive entre les deux phases est donc ignorée, jamais doublée.
    @Published private(set) var activeRun: LibraryRunKind? {
        didSet { activeRunChanged?() }
    }
    /// Les mots-clés affichés viennent-ils de la dernière lecture réussie ?
    /// Remis à « à jour » seulement par une lecture qui va au bout ; un échec le
    /// marque « ancien » avec sa cause, jamais « aucun mot-clé ».
    @Published private(set) var keywordFreshness: KeywordFreshness = .current
    /// Bilan de la dernière actualisation (fermable). Effacé par la suivante et par un changement de bibliothèque.
    @Published private(set) var refreshReport: KeywordRefreshReport?
    /// Geste « Retirer quand même » : la prochaine découverte n'applique pas l'heuristique du dossier suspect.
    private var bypassSuspectGuardOnce = false
    /// Rapprochement prévenu à chaque changement de `activeRun`, posé une fois dans l'`init` d'`AppModel`.
    private var activeRunChanged: (() -> Void)?

    func connect(activeRunChanged: @escaping () -> Void) {
        self.activeRunChanged = activeRunChanged
    }

    /// Lancement : la relance est posée et le bilan précédent effacé.
    func begin(_ kind: LibraryRunKind) {
        activeRun = kind
        refreshReport = nil
    }

    /// Plus aucune relance : bibliothèque changée, relancée ou retirée.
    func reset() {
        activeRun = nil
        refreshReport = nil
        discovery = .idle
        keywordIndexing = .idle
    }

    func setDiscovery(_ status: DiscoveryStatus) {
        discovery = status
    }

    /// Progrès de la découverte en cours ; `false` si elle ne l'est plus.
    func discoveryProgress(_ found: Int) -> Bool {
        guard case .running = discovery else { return false }
        discovery = .running(found: found)
        return true
    }

    func setFreshness(_ freshness: KeywordFreshness) {
        keywordFreshness = freshness
    }

    func dismissRefreshReport() {
        refreshReport = nil
    }

    func armSuspectGuardBypass() {
        bypassSuspectGuardOnce = true
    }

    /// La garde est levée pour une seule découverte.
    func takeSuspectGuardBypass() -> Bool {
        let bypass = bypassSuspectGuardOnce
        bypassSuspectGuardOnce = false
        return bypass
    }

    func keywordIndexingStarted() {
        keywordIndexing = .running(done: 0, total: 0)
    }

    func keywordProgress(done: Int, total: Int) {
        guard case .running = keywordIndexing else { return }
        keywordIndexing = .running(done: done, total: total)
    }

    func keywordIndexingEnded(_ outcome: KeywordIndexOutcome) {
        keywordIndexing = .idle
        switch outcome {
        case let .completed(read, failed, notReread):
            // Une lecture qui va au bout rend les données à jour, sauf pour les photos
            // dont le fichier n'était plus là : leurs mots-clés datent d'avant.
            keywordFreshness = notReread > 0 ? .stale(.filesNotReread(notReread)) : .current
            if activeRun == .refresh {
                refreshReport = KeywordRefreshReport(reread: read, unreadablePhotos: failed, notReread: notReread)
            }
        case let .catalogFailed(read, _):
            keywordFreshness = .stale(.readStopped(read: read))
        case .cancelled:
            // Arrêtée avant la fin : ce qui est affiché peut dater d'avant.
            keywordFreshness = .stale(.readStopped(read: 0))
        }
    }

    /// Fin de la tâche de lecture de cette portée, quelle que soit la sortie.
    func finish() {
        activeRun = nil
    }
}
