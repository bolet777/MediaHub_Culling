import CullingCore
import CullingMedia

/// Textes exacts de la sélection multiple (`contracts/selection-groupee.md`, sections 3 et 4).
/// Purs : aucun accès à la fenêtre ni au catalogue.
enum GroupActionText {
    static var escapeHelp: String { L10n.text("GroupActionText.escapeHelp") }
    static var noAdvance: String { L10n.text("GroupActionText.noAdvance") }
    static var removeNeedsOnePhoto: String { L10n.text("GroupActionText.removeNeedsOnePhoto") }
    static var addMenu: String { L10n.text("GroupActionText.addMenu") }
    static var undoButton: String { L10n.text("GroupActionText.undoButton") }
    static var closeResult: String { L10n.text("GroupActionText.closeResult") }
    static var noManualCollection: String { L10n.text("GroupActionText.noManualCollection") }

    static func counter(selected: Int, displayed: Int) -> String {
        L10n.text("GroupActionText.counter", selected, displayed)
    }

    /// Valeur accessible du compteur, sans le mot « affichées ».
    static func counterValue(selected: Int, displayed: Int) -> String {
        L10n.text("GroupActionText.counterValue", selected, displayed)
    }

    static func panelTitle(count: Int) -> String {
        L10n.plural("GroupActionText.panelTitle", count: count)
    }

    static func primaryTitle(fileName: String) -> String {
        L10n.text("GroupActionText.primaryTitle", fileName)
    }

    static func groupState(_ summary: GroupDecisionSummary) -> String {
        guard summary.total > 0 else { return L10n.text("GroupActionText.groupState.varied") }
        if summary.isUniform {
            switch summary.uniformDecision {
            case .some(.some(.keep)): return L10n.text("GroupActionText.groupState.allKeep")
            case .some(.some(.maybe)): return L10n.text("GroupActionText.groupState.allMaybe")
            case .some(.some(.reject)): return L10n.text("GroupActionText.groupState.allReject")
            case .some(.none): return L10n.text("GroupActionText.groupState.allUndecided")
            default: break
            }
        }
        var parts: [String] = []
        if summary.kept > 0 {
            parts.append(L10n.text("GroupActionText.groupState.segmentKeep", summary.kept))
        }
        if summary.maybe > 0 {
            parts.append(L10n.text("GroupActionText.groupState.segmentMaybe", summary.maybe))
        }
        if summary.rejected > 0 {
            parts.append(L10n.text("GroupActionText.groupState.segmentReject", summary.rejected))
        }
        if summary.undecided > 0 {
            parts.append(L10n.text("GroupActionText.groupState.segmentUndecided", summary.undecided))
        }
        return L10n.text("GroupActionText.groupState.mixedLead", parts.joined(separator: " · "))
    }

    static func decisionResult(
        action: DecisionAction, total: Int, changed: Int, already: Int, missing: Int
    ) -> String {
        if changed == 0, already == 0, missing == total, total > 0 {
            return total == 1
                ? L10n.text("GroupActionText.decisionResult.allMissingOne")
                : L10n.text("GroupActionText.decisionResult.allMissingMany", total)
        }
        if changed == 0 {
            let subject = already > 0 ? already : total
            let head = nothingToChange(action: action, count: subject)
            return join(head, missing: missing)
        }
        let head = changedHead(action: action, count: changed)
        return join(join(head, already: already), missing: missing)
    }

    static func decisionError(cause: String, count: Int) -> String {
        count <= 1
            ? L10n.text("GroupActionText.decisionError.one", plain(cause))
            : L10n.text("GroupActionText.decisionError.many", plain(cause), count)
    }

    static func addResult(name: String, total: Int, added: Int, already: Int, missing: Int) -> String {
        if added == 0, already == 0, missing == total, total > 0 {
            return total == 1
                ? L10n.text("GroupActionText.addResult.allMissingOne")
                : L10n.text("GroupActionText.addResult.allMissingMany", total)
        }
        if added == 0 {
            let subject = already > 0 ? already : total
            let head = subject <= 1
                ? L10n.text("GroupActionText.addResult.nothingOne", name)
                : L10n.text("GroupActionText.addResult.nothingMany", subject, name)
            return join(head, missing: missing)
        }
        let head = added <= 1
            ? L10n.text("GroupActionText.addResult.addedOne", name)
            : L10n.text("GroupActionText.addResult.addedMany", added, name)
        let withAlready = already <= 0
            ? head
            : head + " " + (already == 1
                ? L10n.text("GroupActionText.addResult.suffix.wasAlreadyOne")
                : L10n.text("GroupActionText.addResult.suffix.wasAlreadyMany", already))
        return join(withAlready, missing: missing)
    }

    static func addError(cause: String) -> String {
        L10n.text("GroupActionText.addError", plain(cause))
    }

    private static func plain(_ cause: String) -> String {
        var text = cause.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix(".") { text.removeLast() }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func restored(count: Int, missing: Int) -> String {
        join(L10n.plural("GroupActionText.restored", count: count), missing: missing)
    }

    /// Nom d'action pour le menu Édition : « Annuler » + ce nom.
    static func undoActionName(action: DecisionAction, count: Int) -> String {
        L10n.text("GroupActionText.undoActionName", action.label, Format.photoCount(count))
    }

    private static func changedHead(action: DecisionAction, count: Int) -> String {
        switch action {
        case .clear:
            return L10n.plural("GroupActionText.decisionResult.cleared", count: count)
        case .keep:
            return L10n.plural("GroupActionText.decisionResult.keep.changed", count: count)
        case .maybe:
            return L10n.plural("GroupActionText.decisionResult.maybe.changed", count: count)
        case .reject:
            return L10n.plural("GroupActionText.decisionResult.reject.changed", count: count)
        }
    }

    private static func nothingToChange(action: DecisionAction, count: Int) -> String {
        if action == .clear {
            return count <= 1
                ? L10n.text("GroupActionText.nothingToChange.clearOne")
                : L10n.text("GroupActionText.nothingToChange.clearMany", count)
        }
        switch action {
        case .keep:
            return count <= 1
                ? L10n.text("GroupActionText.nothingToChange.keep.one")
                : L10n.text("GroupActionText.nothingToChange.keep.many", count)
        case .maybe:
            return count <= 1
                ? L10n.text("GroupActionText.nothingToChange.maybe.one")
                : L10n.text("GroupActionText.nothingToChange.maybe.many", count)
        case .reject:
            return count <= 1
                ? L10n.text("GroupActionText.nothingToChange.reject.one")
                : L10n.text("GroupActionText.nothingToChange.reject.many", count)
        case .clear:
            return count <= 1
                ? L10n.text("GroupActionText.nothingToChange.clearOne")
                : L10n.text("GroupActionText.nothingToChange.clearMany", count)
        }
    }

    private static func join(_ head: String, already: Int) -> String {
        guard already > 0 else { return head }
        let suffix = already == 1
            ? L10n.text("GroupActionText.suffix.wasAlreadyOne")
            : L10n.text("GroupActionText.suffix.wasAlreadyMany", already)
        return "\(head) \(suffix)"
    }

    private static func join(_ head: String, missing: Int) -> String {
        guard missing > 0 else { return head }
        let suffix = missing == 1
            ? L10n.text("GroupActionText.suffix.missingOne")
            : L10n.text("GroupActionText.suffix.missingMany", missing)
        return "\(head) \(suffix)"
    }
}