import Foundation

/// Un des deux volets de la comparaison (slice 010) : la photo **marquée** est à gauche, celle choisie **en second**
/// à droite. Les volets ne s'échangent pas.
public enum ViewerPane: Hashable, Sendable, CaseIterable {
    case left, right

    public var other: ViewerPane { self == .left ? .right : .left }
}

/// Règles **pures** de la comparaison (`data-model.md`, section 2) : sans AppKit, sans catalogue, testables sans
/// fenêtre. Elles ne lisent ni n'écrivent rien ; elles disent quoi faire, l'appelant le fait.
public enum ComparePairRules {
    /// Effet de `C` sur la photo sélectionnée, selon la marque en attente.
    public enum MarkAction: Equatable, Sendable {
        /// Aucune marque : la photo sélectionnée devient la marque.
        case mark(Int64)
        /// La marque est sur la photo sélectionnée : on la retire (on ne compare jamais une photo avec elle-même).
        case unmark
        /// La marque est sur une **autre** photo : ouvrir la comparaison (marquée à gauche, sélectionnée à droite).
        case open(left: Int64, right: Int64)
    }

    public static func markAction(mark: Int64?, selected: Int64) -> MarkAction {
        guard let mark else { return .mark(selected) }
        return mark == selected ? .unmark : .open(left: mark, right: selected)
    }

    /// La photo qui suit (`step > 0`) ou précède (`step < 0`) `active` dans `displayed`, **en sautant** `other`.
    /// `nil` aux extrémités, si `active` n'est pas affichée, si `step` est nul, ou s'il ne reste aucune autre photo :
    /// jamais `other`, jamais `active` (invariant C1 : les deux volets ne montrent jamais la même photo).
    public static func neighbour(of active: Int64, other: Int64, in displayed: [Int64], step: Int) -> Int64? {
        guard step != 0, active != other, let start = displayed.firstIndex(of: active) else { return nil }
        let direction = step > 0 ? 1 : -1
        var index = start + direction
        while displayed.indices.contains(index) {
            let candidate = displayed[index]
            if candidate != other, candidate != active { return candidate }
            index += direction
        }
        return nil
    }

    /// Ce que le modèle doit faire quand la sélection change **par un autre chemin que la comparaison**.
    public enum ExternalSelection: Equatable, Sendable {
        /// Rien : la sélection est déjà celle de la photo active.
        case none
        /// La sélection est la photo de l'autre volet : activer ce volet.
        case activate(ViewerPane)
        /// Une autre photo : elle remplace la photo du volet actif.
        case replace(active: ViewerPane, with: Int64)
        /// Plus de sélection : la comparaison se ferme.
        case close
    }

    public static func afterExternalSelection(
        newID: Int64?, left: Int64, right: Int64, active: ViewerPane
    ) -> ExternalSelection {
        guard let newID else { return .close }
        let activeID = active == .left ? left : right
        let inactiveID = active == .left ? right : left
        if newID == activeID { return .none }
        if newID == inactiveID { return .activate(active.other) }
        return .replace(active: active, with: newID)
    }
}
