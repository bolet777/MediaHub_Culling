import CullingMedia
import Foundation

/// Slice 100 (G7a) : cadence bornée des publications d'avancement **intermédiaire** de l'analyse.
///
/// Chaque publication de `SemanticSearchSession.status` réévalue la fenêtre (relais d'`AppModel`). L'indexeur en
/// produit trois par photo ; le banc 099 a mesuré leur effet sur le défilement. Ici, un avancement intermédiaire
/// publié moins de `interval` après la publication précédente est mis en attente ; seule la dernière valeur en attente
/// est publiée à l'échéance. Tout le reste (repos, premier avancement d'un run, fin, changement de total) est publié
/// immédiatement par l'appelant, et annule l'attente.
///
/// Propriétaire : `SemanticSearchSession`, seule à publier `status`. État du fil principal seulement.
@MainActor
final class SemanticProgressThrottle {
    /// Deux publications par seconde au plus : même cadence que le panneau d'analyse (`panelRefreshDue`, 044). Choix
    /// mesuré sur le banc 099 contre 0,1 et 0,25 s : `specs/100-cadence-avancement-analyse/measures.md`.
    static let defaultInterval: TimeInterval = 0.5

    var interval: TimeInterval = SemanticProgressThrottle.defaultInterval
    /// Horloge remplaçable par les tests.
    var now: () -> CFAbsoluteTime = CFAbsoluteTimeGetCurrent

    private var lastPublication: CFAbsoluteTime = -.infinity
    private var pending: SemanticIndexingStatus?
    private var flushTask: Task<Void, Never>?

    var hasPending: Bool { pending != nil }
    var hasLiveTask: Bool { flushTask != nil }

    /// Vrai si `next` ne fait qu'avancer le compte du même run, sans le terminer.
    static func isIntermediate(_ next: SemanticIndexingStatus, after current: SemanticIndexingStatus) -> Bool {
        guard let nextCounts = next.phase.progressCounts, let currentCounts = current.phase.progressCounts else {
            return false
        }
        return nextCounts.total > 0 && nextCounts.total == currentCounts.total && nextCounts.done < nextCounts.total
    }

    /// Publie `status` tout de suite si l'intervalle est écoulé, sinon le garde (la dernière valeur l'emporte) et
    /// planifie sa publication à l'échéance. `publish` doit passer par la publication immédiate de la session.
    func offer(_ status: SemanticIndexingStatus, publish: @escaping @MainActor (SemanticIndexingStatus) -> Void) {
        if flushTask == nil, now() - lastPublication >= interval {
            publish(status)
            return
        }
        pending = status
        guard flushTask == nil else { return }
        let delay = max(0, lastPublication + interval - now())
        flushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.flushTask = nil
            guard let waiting = self.pending else { return }
            self.pending = nil
            publish(waiting)
        }
    }

    /// Appelé par chaque publication de la session : l'échéance repart, l'attente est abandonnée (la valeur publiée
    /// la remplace, ou le run a changé).
    func didPublish() {
        lastPublication = now()
        cancelPending()
    }

    func cancelPending() {
        flushTask?.cancel()
        flushTask = nil
        pending = nil
    }
}

extension SemanticIndexingStatus.Phase {
    /// Compte et total d'un avancement ; `nil` au repos.
    var progressCounts: (done: Int, total: Int)? {
        switch self {
        case let .running(done, total), let .encoding(_, done, total):
            return (done, total)
        case .idle:
            return nil
        }
    }
}
