import CullingCore
import CullingMedia

/// Textes exacts de la sélection multiple (`contracts/selection-groupee.md`, sections 3 et 4).
/// Purs : aucun accès à la fenêtre ni au catalogue.
enum GroupActionText {
    static let escapeHelp = "Échap : revenir à une seule photo"
    static let noAdvance = "Sans effet d'avance automatique."
    static let removeNeedsOnePhoto = "Sélectionnez une seule photo pour la retirer d'une collection."
    static let addMenu = "Ajouter la sélection à une collection…"
    static let undoButton = "Annuler"
    static let closeResult = "Fermer le message"
    static let noManualCollection = "Aucune collection manuelle"

    static func counter(selected: Int, displayed: Int) -> String {
        "\(selected) photos sélectionnées sur \(displayed) affichées"
    }

    /// Valeur accessible du compteur, sans le mot « affichées ».
    static func counterValue(selected: Int, displayed: Int) -> String {
        "\(selected) photos sélectionnées sur \(displayed)"
    }

    static func panelTitle(count: Int) -> String {
        count <= 1 ? "1 photo sélectionnée" : "\(count) photos sélectionnées"
    }

    static func primaryTitle(fileName: String) -> String {
        "Photo principale : \(fileName)"
    }

    static func groupState(_ summary: GroupDecisionSummary) -> String {
        guard summary.total > 0 else { return "Décisions variées" }
        if summary.isUniform {
            switch summary.uniformDecision {
            case .some(.some(.keep)): return "Toutes : conservées"
            case .some(.some(.maybe)): return "Toutes : à revoir"
            case .some(.some(.reject)): return "Toutes : rejetées"
            case .some(.none): return "Toutes : sans décision"
            default: break
            }
        }
        var parts: [String] = []
        if summary.kept > 0 { parts.append("conservées \(summary.kept)") }
        if summary.maybe > 0 { parts.append("à revoir \(summary.maybe)") }
        if summary.rejected > 0 { parts.append("rejetées \(summary.rejected)") }
        if summary.undecided > 0 { parts.append("sans décision \(summary.undecided)") }
        return "Décisions variées : " + parts.joined(separator: " · ")
    }

    static func decisionResult(
        action: DecisionAction, total: Int, changed: Int, already: Int, missing: Int
    ) -> String {
        if changed == 0, already == 0, missing == total, total > 0 {
            return total == 1
                ? "La photo n'existe plus. Rien n'a été modifié."
                : "Aucune des \(total) photos n'existe plus. Rien n'a été modifié."
        }
        if changed == 0 {
            let subject = already > 0 ? already : total
            let head = nothingToChange(action: action, count: subject)
            return join(head, missing: missing)
        }
        let head = action == .clear
            ? "Décision retirée de \(changed) \(photoWord(changed))."
            : "\(changed) \(photoWord(changed)) \(past(action, count: changed))."
        return join(join(head, already: already), missing: missing)
    }

    static func decisionError(cause: String, count: Int) -> String {
        let tail = count <= 1
            ? "La photo n'a pas été modifiée."
            : "Aucune des \(count) photos n'a été modifiée."
        return "Les décisions n'ont pas pu être enregistrées : \(plain(cause)). \(tail)"
    }

    static func addResult(name: String, total: Int, added: Int, already: Int, missing: Int) -> String {
        if added == 0, already == 0, missing == total, total > 0 {
            let head = total == 1
                ? "La photo n'existe plus. Rien n'a été ajouté."
                : "Aucune des \(total) photos n'existe plus. Rien n'a été ajouté."
            return head
        }
        if added == 0 {
            let subject = already > 0 ? already : total
            let head = subject <= 1
                ? "Rien à ajouter : la photo est déjà dans « \(name) »."
                : "Rien à ajouter : les \(subject) photos sont déjà dans « \(name) »."
            return join(head, missing: missing)
        }
        let verb = added <= 1 ? "ajoutée" : "ajoutées"
        let head = "\(added) \(photoWord(added)) \(verb) à « \(name) »."
        let withAlready = already <= 0
            ? head
            : head + " " + (already == 1 ? "1 y était déjà." : "\(already) y étaient déjà.")
        return join(withAlready, missing: missing)
    }

    static func addError(cause: String) -> String {
        "Les photos n'ont pas pu être ajoutées à la collection : \(plain(cause)). Rien n'a été ajouté."
    }

    private static func plain(_ cause: String) -> String {
        var text = cause.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix(".") { text.removeLast() }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func restored(count: Int, missing: Int) -> String {
        join("Décisions précédentes rétablies pour \(count) \(photoWord(count)).", missing: missing)
    }

    /// Nom d'action pour le menu Édition : « Annuler » + ce nom.
    static func undoActionName(action: DecisionAction, count: Int) -> String {
        "\(action.label) \(count) \(photoWord(count))"
    }

    private static func photoWord(_ count: Int) -> String { count <= 1 ? "photo" : "photos" }

    private static func past(_ action: DecisionAction, count: Int) -> String {
        switch action {
        case .keep: return count <= 1 ? "conservée" : "conservées"
        case .maybe: return "à revoir"
        case .reject: return count <= 1 ? "rejetée" : "rejetées"
        case .clear: return ""
        }
    }

    private static func nothingToChange(action: DecisionAction, count: Int) -> String {
        if action == .clear {
            return count <= 1
                ? "Rien à changer : la photo n'avait déjà aucune décision."
                : "Rien à changer : les \(count) photos n'avaient déjà aucune décision."
        }
        let state = past(action, count: count)
        return count <= 1
            ? "Rien à changer : la photo était déjà \(state)."
            : "Rien à changer : les \(count) photos étaient déjà \(state)."
    }

    private static func join(_ head: String, already: Int) -> String {
        guard already > 0 else { return head }
        let suffix = already == 1 ? "1 l'était déjà." : "\(already) l'étaient déjà."
        return "\(head) \(suffix)"
    }

    private static func join(_ head: String, missing: Int) -> String {
        guard missing > 0 else { return head }
        let suffix = missing == 1
            ? "1 photo n'existe plus : ignorée."
            : "\(missing) photos n'existent plus : ignorées."
        return "\(head) \(suffix)"
    }
}
