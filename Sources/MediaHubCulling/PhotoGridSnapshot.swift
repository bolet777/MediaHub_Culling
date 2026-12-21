import CullingCore
import CullingMedia
import Foundation

/// État appliqué à la grille en un seul passage (slice 064). Le pont `PhotoGrid` le construit depuis ses
/// propriétés ; `PhotoGridView.apply(_:)` le consomme. Aucune valeur facultative ne change le comportement en
/// silence : la sélection est résolue à la construction.
struct PhotoGridSnapshot {
    let photos: [Photo]
    let libraryID: Int64
    /// `nil` : accès au dossier fermé, les cellules ne décodent pas.
    let rootURL: URL?
    let thumbnails: ThumbnailLoader
    /// Sélection complète (ordre d'ajout, principale = dernier).
    let selection: SelectionState
    /// Change chaque fois que la grille doit reprendre le focus clavier.
    let focusToken: Int
    /// Une photo absente est « Sans décision ».
    let decisions: [Int64: PhotoDecision]
    /// -1 à vérifier, 0 sans note, 1 à 5 étoiles. Absente : « Sans note ».
    let noteKeys: [Int64: Int]
    /// Entrées groupées : badge « DNG + JPG ».
    let coupleIdentities: Set<Int64>
    let displayMode: LibraryDisplayMode
    /// Préférence « noms sous les vignettes ». La liste l'ignore.
    let showThumbnailFileNames: Bool
    /// Change quand la photo principale doit être ramenée à l'écran.
    let revealToken: Int
    /// Colonnes facultatives de la liste (slice 102). Les vignettes l'ignorent.
    let listColumns: Set<LibraryListColumn>

    /// Mêmes étiquettes et mêmes valeurs par défaut que l'ancien `apply`. Sans sélection complète, la sélection
    /// est la seule photo principale.
    init(
        photos: [Photo], libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader,
        selectedID: Int64?, selection: SelectionState? = nil, focusToken: Int,
        decisions: [Int64: PhotoDecision] = [:],
        noteKeys: [Int64: Int] = [:],
        displayMode: LibraryDisplayMode = .thumbnails,
        showThumbnailFileNames: Bool = true,
        revealToken: Int = 0,
        coupleIdentities: Set<Int64> = [],
        listColumns: Set<LibraryListColumn> = LibraryListColumns.all
    ) {
        self.photos = photos
        self.libraryID = libraryID
        self.rootURL = rootURL
        self.thumbnails = thumbnails
        self.selection = selection ?? .single(selectedID)
        self.focusToken = focusToken
        self.decisions = decisions
        self.noteKeys = noteKeys
        self.coupleIdentities = coupleIdentities
        self.displayMode = displayMode
        self.showThumbnailFileNames = showThumbnailFileNames
        self.revealToken = revealToken
        self.listColumns = listColumns
    }

    /// Effet réel des noms sur la disposition : vignettes seulement.
    var layoutShowsFileNames: Bool {
        GridMetrics.layoutShowsFileNames(mode: displayMode, preference: showThumbnailFileNames)
    }
}
