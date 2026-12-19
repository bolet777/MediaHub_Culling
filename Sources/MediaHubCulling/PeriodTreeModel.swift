import Combine
import CullingCore

/// Arbre des périodes de la bibliothèque affichée (chantier A3, extrait d'`AppModel`). Sous-modèle observé : l'arbre
/// de la barre latérale l'affiche ; `AppModel` relaie ses changements aux vues qui l'observent, et la projection de la
/// grille lit son index.
///
/// Classement par **dossiers** des photos (slice 007), reconstruit en mémoire à chaque nouvelle liste de photos :
/// aucune requête, aucun fichier lu. Le dépliage est en mémoire seulement, jamais enregistré. La période affichée
/// (`activePeriod`) est une portée, tenue par `ViewScopeModel`.
@MainActor
final class PeriodTreeModel: ObservableObject {
    /// Arbre des périodes (slice 007) : classement par **dossiers** des photos, reconstruit à chaque
    /// émission des photos (en mémoire : aucune requête, aucun fichier lu).
    @Published private(set) var index: PeriodIndex = .empty
    /// Années dépliées dans l'arbre ; en mémoire, remises à zéro au changement de bibliothèque, jamais enregistrées.
    @Published private(set) var expandedYears: Set<Int> = []
    /// Tout l'arbre est replié sous la ligne de la bibliothèque (chevron de la ligne).
    @Published private(set) var isCollapsed = false

    func isYearExpanded(_ year: Int) -> Bool { expandedYears.contains(year) }

    /// Reconstruit l'arbre depuis les photos. Une année qui n'a plus de photo sort des années dépliées.
    func rebuild(from photos: [Photo]) {
        let index = PeriodIndex.build(from: photos)
        self.index = index
        let present = Set(index.years.map(\.year))
        if !expandedYears.isSubset(of: present) { expandedYears.formIntersection(present) }
    }

    /// Plus de photos : plus d'arbre. Le dépliage, lui, reste.
    func clearIndex() {
        index = .empty
    }

    /// Changement de bibliothèque : années repliées, arbre montré.
    func resetFolding() {
        expandedYears = []
        isCollapsed = false
    }

    /// Une période vient d'être choisie : son année est dépliée et l'arbre est montré.
    func reveal(_ selection: PeriodSelection) {
        switch selection {
        case let .year(year), let .yearWithoutMonth(year), let .month(year, _):
            expandedYears.insert(year)
            isCollapsed = false
        case .outside:
            isCollapsed = false
        }
    }

    /// Chevron d'une année : plie ou déplie ses mois. Ne choisit pas de période, ne déplace pas le clavier.
    func toggleYear(_ year: Int) {
        if expandedYears.contains(year) { expandedYears.remove(year) } else { expandedYears.insert(year) }
    }

    /// Chevron de la ligne de la bibliothèque : plie ou déplie tout l'arbre. Ne change pas la vue.
    func toggleCollapsed() {
        isCollapsed.toggle()
    }
}
