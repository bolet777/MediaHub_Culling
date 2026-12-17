import CullingCore

// Slice 026 : brouillon et session du panneau « Filtres ». Types **purs** : aucun catalogue, aucune fenêtre.
// `AppModel` les héberge ; la résolution du mot-clé et l'écriture d'une collection restent dans le modèle
// (`specs/026-compact-filter-header/data-model.md`, `contracts/brouillon.md`).

/// Les champs que le panneau prépare. Le nom de fichier n'en fait pas partie : la recherche reste immédiate
/// (FR-003) et « Appliquer » ne l'écrase pas. Slice 081 : les deux bornes de date, telles que saisies.
struct FilterDraft: Equatable {
    var decisions: Set<DecisionChoice>
    var stars: NoteFilterChoice?
    var keyword: [String]?
    var formats: Set<FileFormat>
    var captureFrom: CaptureDay?
    var captureTo: CaptureDay?

    /// Copie des critères appliqués : décisions, étoiles, mot-clé, formats, date.
    init(_ criteria: FilterCriteria) {
        decisions = criteria.decisions
        stars = criteria.stars
        keyword = criteria.keyword
        formats = criteria.formats
        captureFrom = criteria.captureDays?.from
        captureTo = criteria.captureDays?.to
    }

    /// Identique aux critères appliqués une fois appliqué : une borne seule vaut le même jour que deux bornes égales,
    /// des bornes inversées valent les mêmes échangées. Le nom appliqué ne participe pas.
    func isSame(as criteria: FilterCriteria) -> Bool {
        replacingFields(of: criteria) == criteria
    }

    /// Les critères appliqués dont les champs sont remplacés par ceux-ci. Le nom est conservé. Les bornes deviennent
    /// un intervalle : une seule, ce jour-là ; inversées, échangées (décision Q3).
    func replacingFields(of criteria: FilterCriteria) -> FilterCriteria {
        var next = criteria
        next.decisions = decisions
        next.stars = stars
        next.keyword = keyword
        next.formats = formats
        next.captureDays = CaptureDayRange(from: captureFrom, to: captureTo)
        return next
    }
}

/// État du panneau : **absente** (fermé, rien à retrouver), **ouverte** (le panneau montre le brouillon), **tenue**
/// (le brouillon existe, la surface est couverte par le dialogue, la feuille de nom, ou masquée par la vue agrandie
/// ou la comparaison).
///
/// Trois issues explicites, jamais un simple booléen inversé : appliquer, abandonner, tenir.
struct FilterPanelSession: Equatable {
    enum Phase: Equatable { case absent, open, held }

    /// Ce qui tient la session.
    enum Cover: Equatable {
        /// Le dialogue « Quels critères souhaitez-vous enregistrer ? ».
        case prompt
        /// La feuille de nom d'une collection intelligente.
        case sheet
        /// La vue agrandie ou la comparaison, qui retirent l'en-tête.
        case hidden
    }

    /// Ce que demande un bouton d'enregistrement.
    enum SaveRequest: Equatable {
        /// Session absente ou brouillon identique : la feuille de nom actuelle, directement.
        case openSheet
        /// Brouillon différent : le dialogue à trois choix.
        case askWhichCriteria
    }

    enum PromptChoice: Equatable { case applyThenSave, saveApplied, cancel }

    /// Ce que le modèle doit faire après le choix du dialogue.
    enum PromptResult: Equatable {
        /// Appliquer le brouillon, puis ouvrir la feuille si la combinaison reste enregistrable.
        case applyThenSave
        /// Ouvrir la feuille sur les critères déjà appliqués ; le brouillon reste.
        case openSheetOnApplied
        /// Rien d'appliqué ni d'enregistré : le panneau, le même brouillon.
        case backToPanel
    }

    private(set) var phase: Phase = .absent
    private(set) var cover: Cover?
    private(set) var draft: FilterDraft?

    /// Une session existe : ouverte ou tenue.
    var isPresent: Bool { phase != .absent }
    var isOpen: Bool { phase == .open }
    var isShowingPrompt: Bool { phase == .held && cover == .prompt }

    /// Le brouillon diffère des critères appliqués (sur les quatre champs). Sans session : non.
    func differs(from applied: FilterCriteria) -> Bool {
        guard let draft else { return false }
        return !draft.isSame(as: applied)
    }

    // MARK: - Ouvrir, éditer

    /// Ouvre le panneau : le brouillon est une copie des critères appliqués. Une session déjà présente ne se
    /// recopie pas (le brouillon en cours d'édition est gardé).
    mutating func open(from applied: FilterCriteria) {
        guard phase == .absent else { return }
        phase = .open
        cover = nil
        draft = FilterDraft(applied)
    }

    /// Modifie le brouillon. Sans effet hors d'une session ouverte : un brouillon tenu n'est pas modifiable.
    mutating func edit(_ change: (inout FilterDraft) -> Void) {
        guard phase == .open, var next = draft else { return }
        change(&next)
        draft = next
    }

    // MARK: - Les issues

    /// « Appliquer » : les quatre champs remplacent ceux des critères appliqués, le nom est conservé, la session
    /// prend fin. `true` si les critères ont changé. Sans session, rien : un brouillon abandonné ne revient pas.
    @discardableResult
    mutating func apply(to applied: inout FilterCriteria) -> Bool {
        guard phase != .absent, let draft else { return false }
        let next = draft.replacingFields(of: applied)
        let changed = next != applied
        if changed { applied = next }
        end()
        return changed
    }

    /// Fermer, Échap, second clic sur « Filtres », clic sur le voile : rien n'est écrit, la session prend fin.
    mutating func abandon() {
        end()
    }

    /// Retirer une pastille, « Tout effacer », la recherche : l'appelant a **d'abord** écrit l'effet immédiat sur les
    /// critères appliqués ; la session prend fin sans rien réécrire, et un « Appliquer » ultérieur n'existe plus.
    mutating func finishAfterImmediateGesture() {
        end()
    }

    /// Un enregistrement réussi : la collection devient la vue, `discardFilters` a effacé les critères ; le brouillon
    /// ne les recrée pas.
    mutating func saveSucceeded() {
        end()
    }

    // MARK: - Enregistrer

    /// Un des deux boutons d'enregistrement. Ouvrir le dialogue ou la feuille ne termine pas la session : elle est
    /// tenue. Sans effet si la session est déjà tenue (une surface en couvre une autre).
    mutating func requestSave(applied: FilterCriteria) -> SaveRequest? {
        switch phase {
        case .absent:
            return .openSheet
        case .held:
            return nil
        case .open:
            if differs(from: applied) {
                phase = .held
                cover = .prompt
                return .askWhichCriteria
            }
            phase = .held
            cover = .sheet
            return .openSheet
        }
    }

    /// Les trois issues du dialogue. Le dialogue n'est pas une surface de plus : « Annuler » et Échap réaffichent le
    /// panneau avec le même brouillon.
    mutating func resolvePrompt(_ choice: PromptChoice) -> PromptResult {
        guard isShowingPrompt else { return .backToPanel }
        switch choice {
        case .cancel:
            phase = .open
            cover = nil
            return .backToPanel
        case .saveApplied:
            cover = .sheet
            return .openSheetOnApplied
        case .applyThenSave:
            return .applyThenSave
        }
    }

    /// Annuler la feuille de nom. Un brouillon gardé sous la feuille réapparaît ; après « Appliquer puis
    /// enregistrer » la session est absente et les filtres restent appliqués.
    mutating func sheetCancelled() {
        guard phase == .held, cover == .sheet else { return }
        phase = .open
        cover = nil
    }

    /// « Appliquer puis enregistrer » n'a pas pu appliquer (mot-clé non résolu) : rien n'est écrit, le panneau revient
    /// avec le même brouillon.
    mutating func applyFailed() {
        guard phase == .held, cover == .prompt else { return }
        phase = .open
        cover = nil
    }

    // MARK: - Vue agrandie et comparaison

    /// La vue agrandie ou la comparaison retirent l'en-tête : la session est tenue, pas vidée.
    mutating func hideBehindSurface() {
        guard phase == .open else { return }
        phase = .held
        cover = .hidden
    }

    /// Retour à la grille : le panneau est de nouveau visible s'il était ouvert. Ne touche ni un dialogue ni une
    /// feuille.
    mutating func revealAfterSurface() {
        guard phase == .held, cover == .hidden else { return }
        phase = .open
        cover = nil
    }

    private mutating func end() {
        phase = .absent
        cover = nil
        draft = nil
    }
}
