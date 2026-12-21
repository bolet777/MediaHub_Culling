import Combine
import CullingCore
import CullingMedia
import Foundation

/// Présentation de la bibliothèque (chantier C2, extrait d'`AppModel`) : sens du résultat, vignettes ou
/// liste, noms sous les vignettes, colonne de l'inspecteur, avance après une décision, calcul automatique de
/// la photo principale. Ce sont des préférences d'application, jamais des
/// données de photo : lues au démarrage, écrites seulement sur un geste qui change vraiment la valeur.
@MainActor
final class LibraryPresentationModel: ObservableObject {
    /// Clé de la préférence dans `UserDefaults` (un booléen : pas une donnée de tri).
    static let advancePreferenceKey = "advanceAfterDecision"

    /// Option « Passer à la photo suivante après une décision » (FR-017).
    /// Désactivée tant que la personne ne l'a pas activée elle-même ; lue dans
    /// les préférences au démarrage, écrite seulement par `setAdvanceAfterDecision`.
    @Published private(set) var advanceAfterDecision: Bool
    /// Calcul automatique de la photo principale. Actif tant que la personne ne l'a pas coupé.
    @Published private(set) var automaticTechnicalReading: Bool
    /// Sens du résultat affiché. Préférence d'application, pas une donnée de photo.
    @Published private(set) var sortDirection: LibrarySortDirection
    /// Vignettes ou liste. La même préférence pour toutes les bibliothèques.
    @Published private(set) var displayMode: LibraryDisplayMode
    /// Noms sous les vignettes (grille). Préférence d'application ; absent = affiché.
    @Published private(set) var showThumbnailFileNames: Bool
    /// Inverse du menu « Cacher l'inspecteur sans sélection » : la colonne droite reste à 340 pt même sans sélection. Absent = vrai.
    @Published private(set) var keepInspectorVisible: Bool
    /// Colonnes facultatives visibles dans la liste (slice 102). Absent : toutes.
    @Published private(set) var listColumns: Set<LibraryListColumn>
    /// Incrémenté seulement quand le sens ou le mode change vraiment, pour révéler la photo principale.
    @Published private(set) var revealToken = 0

    private let preferences: UserDefaults

    init(preferences: UserDefaults) {
        self.preferences = preferences
        // `bool(forKey:)` vaut false quand rien n'a été écrit : jamais activée sans geste.
        advanceAfterDecision = preferences.bool(forKey: Self.advancePreferenceKey)
        automaticTechnicalReading = TechnicalAutomaticRules.preference(
            stored: preferences.object(forKey: TechnicalAutomaticRules.preferenceKey),
            boolValue: preferences.bool(forKey: TechnicalAutomaticRules.preferenceKey)
        )
        let presentation = LibraryPresentationPreference.read(
            sortStored: preferences.object(forKey: LibraryPresentationPreference.sortDefaultsKey),
            modeStored: preferences.object(forKey: LibraryPresentationPreference.displayDefaultsKey),
            thumbnailNamesStored: preferences.object(forKey: LibraryPresentationPreference.thumbnailFileNamesDefaultsKey),
            inspectorStored: preferences.object(forKey: LibraryPresentationPreference.inspectorDefaultsKey)
        )
        sortDirection = presentation.sortDirection
        displayMode = presentation.displayMode
        showThumbnailFileNames = presentation.showsThumbnailFileNames
        keepInspectorVisible = presentation.keepInspectorVisible
        listColumns = LibraryListColumns.visible(
            hiddenStored: preferences.object(forKey: LibraryListColumns.hiddenDefaultsKey)
        )
    }

    // MARK: Préférences

    /// Adopte et mémorise le sens. `false` si c'était déjà le sens affiché (rien n'est écrit).
    func adoptSortDirection(_ direction: LibrarySortDirection) -> Bool {
        guard direction != sortDirection else { return false }
        sortDirection = direction
        preferences.set(direction.rawValue, forKey: LibraryPresentationPreference.sortDefaultsKey)
        return true
    }

    /// Adopte et mémorise le mode, puis révèle la photo principale. `false` si c'était déjà le mode affiché.
    func adoptDisplayMode(_ mode: LibraryDisplayMode) -> Bool {
        guard mode != displayMode else { return false }
        displayMode = mode
        preferences.set(mode.rawValue, forKey: LibraryPresentationPreference.displayDefaultsKey)
        revealToken &+= 1
        return true
    }

    /// Le sens ou le mode vient de changer : la grille révèle la photo principale.
    func revealPrimary() {
        revealToken &+= 1
    }

    /// Masque ou affiche les noms sous les vignettes. La liste et l'accessibilité des cellules gardent le nom.
    func setShowThumbnailFileNames(_ visible: Bool) {
        guard visible != showThumbnailFileNames else { return }
        showThumbnailFileNames = visible
        preferences.set(visible, forKey: LibraryPresentationPreference.thumbnailFileNamesDefaultsKey)
    }

    /// Menu « Cacher l'inspecteur sans sélection » (inverse de cette valeur) : décoché = colonne toujours visible ; coché = colonne masquée sans sélection.
    func setKeepInspectorVisible(_ visible: Bool) {
        guard visible != keepInspectorVisible else { return }
        keepInspectorVisible = visible
        preferences.set(visible, forKey: LibraryPresentationPreference.inspectorDefaultsKey)
    }

    /// Montre ou masque une colonne de la liste. Rien n'est écrit si la valeur ne change pas.
    func setListColumn(_ column: LibraryListColumn, visible: Bool) {
        guard visible != listColumns.contains(column) else { return }
        if visible { listColumns.insert(column) } else { listColumns.remove(column) }
        preferences.set(
            LibraryListColumns.hiddenStoredValue(visible: listColumns), forKey: LibraryListColumns.hiddenDefaultsKey
        )
    }

    func setAdvanceAfterDecision(_ value: Bool) {
        advanceAfterDecision = value
        preferences.set(value, forKey: Self.advancePreferenceKey)
    }

    func setAutomaticTechnicalReading(_ enabled: Bool) {
        automaticTechnicalReading = enabled
        preferences.set(enabled, forKey: TechnicalAutomaticRules.preferenceKey)
    }
}
