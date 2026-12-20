import CullingCore
import Foundation

// Slice 097 : Entrée dans le champ en mode Contenu (`specs/097-dates-dans-la-recherche/spec.md`, FR-002, FR-003,
// FR-012). La date de la requête devient le filtre de date de la 081 ; le reste part en recherche par contenu.
// La lecture est dans `ContentQueryDate` (`CullingCore`) ; ici, seulement l'enchaînement des intentions existantes.
extension AppModel {
    func submitContentSearchFromField() {
        let typed = filterBar.contentSearchDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let reading = ContentQueryDate.read(typed, currentYear: CaptureDayCalendar.today().year)
        // FR-002 : la date d'abord, pour que le premier classement porte déjà sur la vue datée.
        if let range = reading.range { setCaptureDayFilter(range) }
        if reading.text.isEmpty {
            // Q2 : une requête faite d'une date seule n'a pas de partie contenu ; la recherche active est retirée.
            if isContentSearchActive { removeContentSearchChip() }
        } else {
            if isSimilarPhotoSearchActive {
                similarPhotoSearchController?.removeActiveSearch()
                similarPhotoRankedScope = nil
            }
            contentSearchState.setSessionSort(.proximity)
            validateContentSearch(description: reading.text)
        }
        // Le champ garde le texte saisi : la personne peut y ajouter des guillemets et revalider.
        filterBar.setDraftText(typed)
        filterBar.unfocus()
        requestGridFocus()
    }
}
