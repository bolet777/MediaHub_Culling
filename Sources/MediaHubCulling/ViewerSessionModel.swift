import Combine
import CullingMedia
import Foundation

/// Chantier C7 : état de la vue agrandie et de la comparaison (ouverte, comparaison, marque `C`). Les contrôleurs de
/// rendu (`ViewerController`, `CompareController`) restent des références d'`AppModel`, qui coordonne aussi la
/// sélection, le panneau de filtres et le focus clavier à l'ouverture et à la fermeture.
@MainActor
final class ViewerSessionModel: ObservableObject {
    /// La vue agrandie remplace la grille au centre de la fenêtre. Ouverte ⇔ `true` **et** une photo sélectionnée.
    @Published private(set) var isViewerOpen = false
    /// La comparaison remplace la grille ou la vue agrandie au centre. Ouverte ⇔ `true` **et** une photo sélectionnée.
    @Published private(set) var isComparing = false
    /// La première photo choisie avec `C`, en attente d'une seconde : **en mémoire seulement**, jamais enregistrée,
    /// jamais une décision, une collection ni une sélection. Une seule à la fois.
    @Published private(set) var compareMark: Int64?

    /// Ouvre la vue agrandie ; `false` si elle l'était déjà.
    func openViewer() -> Bool {
        guard !isViewerOpen else { return false }
        isViewerOpen = true
        return true
    }

    /// Ferme la vue agrandie ; `false` si elle l'était déjà.
    func closeViewer() -> Bool {
        guard isViewerOpen else { return false }
        isViewerOpen = false
        return true
    }

    /// `C` sur la photo `selected` : marque, retire la marque, ou rend la paire à comparer.
    func markOrPair(selected: Int64) -> (left: Int64, right: Int64)? {
        switch ComparePairRules.markAction(mark: compareMark, selected: selected) {
        case let .mark(photo):
            compareMark = photo
        case .unmark:
            compareMark = nil
        case let .open(left, right):
            return (left, right)
        }
        return nil
    }

    /// Échap dans la grille : retire la marque, s'il y en a une, hors comparaison.
    func cancelMark() -> Bool {
        guard compareMark != nil, !isComparing else { return false }
        compareMark = nil
        return true
    }

    func clearMark() {
        compareMark = nil
    }

    /// La marque qui n'est plus dans la grille affichée est effacée.
    func keepMark(in ids: Set<Int64>) {
        if let mark = compareMark, !ids.contains(mark) { compareMark = nil }
    }

    func beginComparing() {
        isComparing = true
    }

    /// Ferme la comparaison ; `false` si elle l'était déjà.
    func endComparing() -> Bool {
        guard isComparing else { return false }
        isComparing = false
        return true
    }
}
