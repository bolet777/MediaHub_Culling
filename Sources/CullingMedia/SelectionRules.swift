import Foundation

/// Sélection en mémoire (`data-model.md`, section 1). L'ordre est celui des ajouts :
/// le dernier est la photo principale. Aucune photo n'y figure deux fois.
public struct SelectionState: Equatable, Sendable {
    public var order: [Int64]
    public var anchor: Int64?

    public init(order: [Int64], anchor: Int64?) {
        self.order = order
        self.anchor = anchor
    }

    public static let empty = SelectionState(order: [], anchor: nil)

    /// Une seule photo, ou rien. C'est ce que produit une écriture directe de la photo principale.
    public static func single(_ id: Int64?) -> SelectionState {
        guard let id else { return .empty }
        return SelectionState(order: [id], anchor: id)
    }

    public var primary: Int64? { order.last }
    public var ids: Set<Int64> { Set(order) }
    public var count: Int { order.count }
}

/// Geste de sélection. Le calcul est pur : il ne lit ni la souris ni le catalogue.
public enum SelectionGesture: Equatable, Sendable {
    case click(Int64)
    case command(Int64)
    case shift(Int64)
    case commandShift(Int64)
    /// Clic dans la zone vide. `true` : ⌘ ou ⇧ est tenu, la sélection ne change pas.
    case emptyArea(commandOrShiftHeld: Bool)
    case selectAll
    case escape
    case collapse
}

/// Règles de sélection (`data-model.md`, section 2). `displayed` est l'ordre de la grille affichée.
public enum SelectionRules {
    public static func apply(
        _ gesture: SelectionGesture, to state: SelectionState, displayed: [Int64]
    ) -> SelectionState {
        switch gesture {
        case let .click(id):
            return replace(with: id, displayed: displayed, state: state)
        case let .command(id):
            guard displayed.contains(id) else { return state }
            if state.ids.contains(id) {
                let order = state.order.filter { $0 != id }
                return SelectionState(order: order, anchor: order.last)
            }
            return SelectionState(order: state.order + [id], anchor: id)
        case let .shift(id):
            return replaceWithRange(id, state: state, displayed: displayed, adding: false)
        case let .commandShift(id):
            return replaceWithRange(id, state: state, displayed: displayed, adding: true)
        case let .emptyArea(held):
            return held ? state : .empty
        case .selectAll:
            return selectAll(state, displayed: displayed)
        case .escape, .collapse:
            guard let primary = state.primary else { return state }
            return .single(primary)
        }
    }

    /// Changement de vue voulu : la principale seule si elle est encore affichée, sinon rien.
    public static func afterViewChange(_ state: SelectionState, displayed: [Int64]) -> SelectionState {
        guard let primary = state.primary, displayed.contains(primary) else { return .empty }
        return .single(primary)
    }

    /// Actualisation : intersection, dans l'ordre d'ajout. Rien n'est ajouté.
    /// L'ancre reste si elle est encore là ; sinon elle devient la nouvelle principale.
    public static func afterRefresh(_ state: SelectionState, displayed: [Int64]) -> SelectionState {
        let visible = Set(displayed)
        let order = state.order.filter { visible.contains($0) }
        guard !order.isEmpty else { return .empty }
        let anchor = state.anchor.flatMap { order.contains($0) ? $0 : order.last }
        return SelectionState(order: order, anchor: anchor)
    }

    /// Cible d'une action groupée : les photos sélectionnées, dans l'ordre de la grille, sans doublon.
    public static func target(_ state: SelectionState, displayed: [Int64]) -> [Int64] {
        let ids = state.ids
        return displayed.filter { ids.contains($0) }
    }

    private static func replace(with id: Int64, displayed: [Int64], state: SelectionState) -> SelectionState {
        guard displayed.contains(id) else { return state }
        return .single(id)
    }

    private static func replaceWithRange(
        _ id: Int64, state: SelectionState, displayed: [Int64], adding: Bool
    ) -> SelectionState {
        guard displayed.contains(id) else { return state }
        guard let anchor = state.anchor, state.ids.contains(anchor), displayed.contains(anchor),
              let ranged = range(from: anchor, to: id, displayed: displayed)
        else { return .single(id) }
        if adding {
            let covered = Set(ranged)
            return SelectionState(order: state.order.filter { !covered.contains($0) } + ranged, anchor: anchor)
        }
        return SelectionState(order: ranged, anchor: anchor)
    }

    /// Plage inclusive, dans l'ordre de la grille, avec `id` déplacé en dernier.
    private static func range(from anchor: Int64, to id: Int64, displayed: [Int64]) -> [Int64]? {
        guard let start = displayed.firstIndex(of: anchor), let end = displayed.firstIndex(of: id) else { return nil }
        var slice = Array(displayed[min(start, end)...max(start, end)])
        if let index = slice.firstIndex(of: id) { slice.remove(at: index) }
        slice.append(id)
        return slice
    }

    /// Remplace la sélection par le résultat affiché. La principale actuelle le reste si elle y figure ;
    /// sinon c'est la première photo. Une photo absente du résultat n'est pas conservée.
    /// Résultat vide : la sélection devient vide.
    private static func selectAll(_ state: SelectionState, displayed: [Int64]) -> SelectionState {
        guard let first = displayed.first else { return .empty }
        let primary = state.primary.flatMap { displayed.contains($0) ? $0 : nil } ?? first
        return SelectionState(order: displayed.filter { $0 != primary } + [primary], anchor: primary)
    }
}
