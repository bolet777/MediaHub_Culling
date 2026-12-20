import Combine
import CullingCore
import Foundation

/// Chantier W6 : message de la dernière action groupée, annulation en attente et gestionnaire d'annulation à un
/// niveau. `AppModel` fait les gestes et la restauration (catalogue, écritures, focus) ; ce modèle garde ce que le
/// bandeau et le menu Édition montrent.
@MainActor
final class GroupActionModel: ObservableObject {
    /// Message non modal de la dernière action groupée.
    @Published private(set) var groupResult: GroupResult?
    /// Un seul niveau. Le menu le consulte sur la grille quand elle a le focus ; un champ a le sien.
    let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.levelsOfUndo = 1
        return manager
    }()
    /// Appelé entre la copie de la cible et l'écriture. Les tests s'en servent ; il est nul en usage normal.
    var beforeGroupWrite: (() -> Void)?
    private var pendingGroupUndo: PendingGroupUndo?
    /// Restauration faite par `AppModel`, posée une fois dans son `init`.
    private var performUndo: (() -> Void)?
    /// Slice 098 : une nouvelle annulation groupée prend ⌘Z ; l'historique des mots-clés s'efface.
    private var onRegister: (() -> Void)?

    func connect(performUndo: @escaping () -> Void, onRegister: @escaping () -> Void = {}) {
        self.performUndo = performUndo
        self.onRegister = onRegister
    }

    func show(_ result: GroupResult?) {
        groupResult = result
    }

    /// L'annulation en attente, si aucune décision n'a été enregistrée depuis.
    func pendingUndo(atRevision revision: Int) -> PendingGroupUndo? {
        guard let pending = pendingGroupUndo, pending.revision == revision else { return nil }
        return pending
    }

    func forgetPendingUndo() {
        pendingGroupUndo = nil
    }

    /// Slice 071 : rien sur les écritures réussies, non prises en charge ou gardées dans Culling.
    /// Un bilan seulement pour des échecs ou des fichiers absents.
    func publishBalance(_ ledger: GroupWriteLedger, keepUndo: Bool, retry: Bool = false) {
        guard !ledger.failed.isEmpty || !ledger.missing.isEmpty else { return }
        let balance = FileWriteCopy.groupBalance(
            written: [], failed: ledger.failed, unsupported: [], missing: ledger.missing
        )
        let prefix = groupResult?.text ?? ""
        let text = prefix.isEmpty ? balance : "\(prefix) \(balance)"
        groupResult = GroupResult(text: text, undoAvailable: keepUndo, retryFileWrite: retry)
    }

    func expireUndo() {
        pendingGroupUndo = nil
        undoManager.removeAllActions()
        if var result = groupResult, result.undoAvailable {
            result.undoAvailable = false
            groupResult = result
        }
    }

    func registerUndo(action: DecisionAction, previous: [PreviousDecision], revision: Int) {
        pendingGroupUndo = .decision(revision: revision, previous: previous, action: action)
        undoManager.registerUndo(withTarget: self) { model in
            model.performUndo?()
        }
        undoManager.setActionName(GroupActionText.undoActionName(action: action, count: previous.count))
        onRegister?()
    }

    func registerRatingUndo(
        stars: PhotoRating?, previous: [PreviousRating], decisions: [PreviousDecision], revision: Int
    ) {
        pendingGroupUndo = .rating(
            revision: revision, previous: previous, decisions: decisions, stars: stars
        )
        undoManager.registerUndo(withTarget: self) { model in
            model.performUndo?()
        }
        let count = Set(previous.map(\.photoID)).union(decisions.map(\.photoID)).count
        undoManager.setActionName(RatingText.undoActionName(stars: stars, count: count))
        onRegister?()
    }
}
