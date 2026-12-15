import Combine
import CullingCore

/// Session du panneau « Filtres » et ses jetons de focus (slice 065). Sous-modèle observé : le panneau, son voile et
/// le bouton « Filtres » l'affichent. Les règles de phase sont celles de `FilterPanelSession` (slice 026) ; ce type
/// y ajoute seulement le jeton de focus associé à chaque issue.
///
/// Les effets restent dans `AppModel` : critères appliqués, résolution du mot-clé, recalcul de la grille, feuille de
/// collection, focus de la grille. Ce type ne lit ni catalogue, ni fichier, ni `AppModel`.
@MainActor
final class FilterPanelModel: ObservableObject {
    @Published private(set) var session = FilterPanelSession()
    /// Le panneau reprend le clavier (ouverture, retour d'un dialogue, d'une feuille ou d'une vue agrandie).
    @Published private(set) var focusToken = 0
    /// Le bouton « Filtres » reprend le clavier (abandon).
    @Published private(set) var filtersButtonFocusToken = 0

    var isPresent: Bool { session.isPresent }
    var isOpen: Bool { session.isOpen }
    var isShowingPrompt: Bool { session.isShowingPrompt }
    var draft: FilterDraft? { session.draft }

    // MARK: - Ouvrir, éditer

    /// Ouvre sur une copie des critères appliqués. `false` si une session existe déjà.
    @discardableResult
    func open(from applied: FilterCriteria) -> Bool {
        guard !session.isPresent else { return false }
        session.open(from: applied)
        focusToken &+= 1
        return true
    }

    /// Modifie le brouillon ; sans effet hors d'une session ouverte.
    func edit(_ change: (inout FilterDraft) -> Void) {
        session.edit(change)
    }

    func toggleDecision(_ choice: DecisionChoice) {
        edit { draft in
            if draft.decisions.contains(choice) { draft.decisions.remove(choice) } else { draft.decisions.insert(choice) }
        }
    }

    func setStars(_ choice: NoteFilterChoice?) {
        edit { $0.stars = choice }
    }

    func toggleFormat(_ format: FileFormat) {
        edit { draft in
            if draft.formats.contains(format) { draft.formats.remove(format) } else { draft.formats.insert(format) }
        }
    }

    /// Le chemin seulement ; la résolution a lieu à « Appliquer ». `nil` retire le critère.
    func setKeyword(_ components: [String]?) {
        edit { $0.keyword = components }
    }

    // MARK: - Les issues

    /// Fermer, Échap, second clic, voile, autre volet de l'en-tête. Seulement une session ouverte. `true` si elle a
    /// pris fin.
    @discardableResult
    func abandon(returnFocusToFiltersButton: Bool) -> Bool {
        guard session.isOpen else { return false }
        session.abandon()
        if returnFocusToFiltersButton { filtersButtonFocusToken &+= 1 }
        return true
    }

    /// Fin après un geste immédiat (pastille, recherche, remise à zéro). `true` si une session a pris fin.
    @discardableResult
    func finish() -> Bool {
        guard session.isPresent else { return false }
        session.finishAfterImmediateGesture()
        return true
    }

    /// « Appliquer » sur une copie des critères ; `true` si elle a changé. La session prend fin.
    @discardableResult
    func apply(to criteria: inout FilterCriteria) -> Bool {
        session.apply(to: &criteria)
    }

    /// Vue agrandie ou comparaison ouvertes : la session est tenue. Fermées : le panneau revient, et reprend le
    /// clavier, seulement s'il avait été tenu par elles.
    func follow(viewerOrComparisonOpen covered: Bool) {
        if covered {
            session.hideBehindSurface()
        } else if session.cover == .hidden {
            session.revealAfterSurface()
            focusToken &+= 1
        }
    }

    // MARK: - Enregistrer

    func requestSave(applied: FilterCriteria) -> FilterPanelSession.SaveRequest? {
        session.requestSave(applied: applied)
    }

    /// Issue du dialogue. Le retour au panneau lui rend le clavier.
    func resolvePrompt(_ choice: FilterPanelSession.PromptChoice) -> FilterPanelSession.PromptResult {
        let result = session.resolvePrompt(choice)
        if result == .backToPanel { focusToken &+= 1 }
        return result
    }

    /// La feuille de nom n'a pas pu s'ouvrir : le panneau revient.
    func sheetCouldNotOpen() {
        session.sheetCancelled()
        focusToken &+= 1
    }

    /// « Appliquer puis enregistrer » n'a pas pu appliquer : le panneau revient avec le même brouillon.
    func applyFailed() {
        session.applyFailed()
        focusToken &+= 1
    }

    /// La feuille de nom s'est fermée sans enregistrement. Si elle tenait la session, le panneau revient dessous avec
    /// son brouillon et reprend le clavier.
    func collectionSheetClosed() {
        guard session.phase == .held, session.cover == .sheet else { return }
        session.sheetCancelled()
        focusToken &+= 1
    }
}
