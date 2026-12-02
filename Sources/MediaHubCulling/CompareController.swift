import CullingCore
import CullingMedia
import Foundation

/// État de la comparaison de deux photos (slice 010, `data-model.md`, section 1) : **deux** `ViewerController` de la
/// 009 (un par volet, aucune donnée partagée hors les ressources communes), le volet actif et la session.
///
/// Il ne connaît **ni** le catalogue **ni** `AppModel.decide` : la décision reste à `AppModel`, qui lit la sélection
/// **au geste**. Il ne stocke **aucune** donnée à persister (invariant C10). La photo active est aussi la photo
/// **sélectionnée** de l'application (C2) : c'est l'`AppModel` qui fixe la sélection, **après** que ce contrôleur a
/// changé de volet actif ou de photo, de sorte que la règle de sélection extérieure ne voie jamais d'écart.
///
/// Résultats périmés : chaque volet a **son** contrôleur, donc **ses** générations ; un résultat décodé pour un volet
/// ne peut être publié que dans ce volet (la fermeture capture le contrôleur) et seulement si **photo et génération**
/// y sont encore courantes. Les générations ne reviennent jamais à zéro : un résultat d'une session précédente est
/// périmé comme un autre.
@MainActor
final class CompareController: ObservableObject {
    let left: ViewerController
    let right: ViewerController
    /// Ressources communes aux deux chargeurs (limiteur de pleine résolution, budget, plafond des images ajustées).
    let shared: ViewerSharedResources

    @Published private(set) var isOpen = false
    /// Le volet qui porte le clavier, les décisions et le zoom. Commence à droite (la photo choisie en second).
    @Published private(set) var active: ViewerPane = .right
    /// Volets dont la photo n'est plus dans la grille affichée (photo **inactive** retirée par une actualisation).
    @Published private(set) var removedPanes: Set<ViewerPane> = []
    /// Incrémenté à chaque ouverture : pour les tests et les journaux, jamais une garde à lui seul.
    private(set) var session = 0

    init(thumbnails: ThumbnailLoader, shared: ViewerSharedResources = ViewerSharedResources(), decoders: ViewerDecoders = .system) {
        self.shared = shared
        left = ViewerController(
            loader: ViewerImageLoader(decoders: decoders, shared: shared, owner: .left), thumbnails: thumbnails
        )
        right = ViewerController(
            loader: ViewerImageLoader(decoders: decoders, shared: shared, owner: .right), thumbnails: thumbnails
        )
    }

    func viewer(for pane: ViewerPane) -> ViewerController { pane == .left ? left : right }

    func photoID(of pane: ViewerPane) -> Int64? { viewer(for: pane).photoID }

    var activeViewer: ViewerController { viewer(for: active) }
    var activePhotoID: Int64? { photoID(of: active) }

    /// Les deux volets montrent-ils deux photos différentes ? (Invariant C1, vérifié par les tests.)
    var showsTwoDistinctPhotos: Bool {
        guard let l = left.photoID, let r = right.photoID else { return false }
        return l != r
    }

    // MARK: Ouverture, activation, remplacement, fermeture

    /// Ouvre la comparaison : la photo marquée à gauche, la photo choisie en second à droite, **active**. Sans effet
    /// (et `false`) si les deux photos sont la même (C1).
    @discardableResult
    func open(
        leftPhoto: Photo, rightPhoto: Photo, library: Bibliotheque?, root: URL?
    ) -> Bool {
        guard leftPhoto.id != rightPhoto.id else { return false }
        session &+= 1
        isOpen = true
        active = .right
        removedPanes = []
        left.show(photo: leftPhoto, library: library, root: root)
        right.show(photo: rightPhoto, library: library, root: root)
        return true
    }

    /// Change de volet actif. **Aucune image, aucun niveau, aucune position ne change.** Sans effet si le volet est
    /// celui d'une photo retirée de la liste (on ne rend pas actif un volet qui n'est plus une photo du catalogue).
    @discardableResult
    func activate(_ pane: ViewerPane) -> Bool {
        guard isOpen, !removedPanes.contains(pane), photoID(of: pane) != nil else { return false }
        if active != pane { active = pane }
        return true
    }

    /// Remplace la photo **du volet actif** ; l'autre volet n'est pas touché. La nouvelle photo s'ouvre ajustée
    /// (le volet repart de zéro : image, niveau, position, billet du budget).
    func replaceActive(with photo: Photo, library: Bibliotheque?, root: URL?) {
        guard isOpen, photo.id != photoID(of: active.other) else { return }
        removedPanes.remove(active)
        viewer(for: active).show(photo: photo, library: library, root: root)
    }

    /// Ferme : demandes annulées, images libérées, billets rendus, plus rien en mémoire (C8).
    func close() {
        guard isOpen || left.photoID != nil || right.photoID != nil else { return }
        isOpen = false
        removedPanes = []
        left.close()
        right.close()
    }

    /// Aligne les volets sur l'état des photos (idempotent) : une photo dont l'état ou dont le dossier change est
    /// rechargée par `ViewerController.show`, qui ne fait rien si rien n'a changé.
    func sync(photo: (Int64) -> Photo?, library: Bibliotheque?, root: URL?) {
        guard isOpen else { return }
        for pane in ViewerPane.allCases {
            guard let id = photoID(of: pane), let current = photo(id) else { continue }
            viewer(for: pane).show(photo: current, library: library, root: root)
        }
    }

    /// Une actualisation a recalculé la grille affichée : le volet dont la photo n'y est plus le dit (US4-4). La
    /// photo **active** retirée est traitée par l'`AppModel` (sélection vidée : la comparaison se ferme).
    func updateRemoved(displayedIDs: Set<Int64>) {
        guard isOpen else { return }
        var removed: Set<ViewerPane> = []
        for pane in ViewerPane.allCases {
            if let id = photoID(of: pane), !displayedIDs.contains(id) { removed.insert(pane) }
        }
        if removed != removedPanes { removedPanes = removed }
    }

    func isRemoved(_ pane: ViewerPane) -> Bool { removedPanes.contains(pane) }
}
