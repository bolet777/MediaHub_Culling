import AppKit
import CullingCore
import CullingMedia
import SwiftUI

@main
struct MediaHubCullingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("MediaHubCulling", id: "main") {
            LibraryWindow(model: model)
                .frame(minWidth: 1020, minHeight: 640)
                .preferredColorScheme(.dark)
                .task { model.start() }
        }
        .defaultSize(width: 1280, height: 800)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Ajouter un dossier…") { model.addFolder() }
                    .keyboardShortcut("o", modifiers: .command)
            }
        }
    }
}

/// Une seule fenêtre : la fermer quitte l'application, ce qui arrête
/// la découverte et les vignettes en cours (FR-010).
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }
}

/// Panneau système de choix d'un dossier. C'est lui qui accorde l'accès à la
/// sandbox ; l'application ne parcourt aucun disque de sa propre initiative.
@MainActor
enum FolderPicker {
    static func chooseFolder(message: String = "Choisissez le dossier de photos à ajouter. Il sera lu, jamais modifié.") -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = "Ajouter"
        panel.message = message
        return panel.runModal() == .OK ? panel.url : nil
    }
}

enum DiscoveryStatus: Equatable {
    case idle
    case running(found: Int)
}

/// État de l'application : bibliothèques, photos de la bibliothèque affichée,
/// sélection et découverte en cours. Le travail lourd tourne hors de l'acteur
/// principal ; ce modèle ne reçoit que des résultats.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var libraries: [Bibliotheque] = []
    @Published private(set) var photoCounts: [Int64: Int] = [:]
    @Published private(set) var selectedLibraryID: Int64?
    @Published private(set) var photos: [Photo] = []
    @Published private(set) var photosLoaded = false
    /// Décisions des photos de la bibliothèque affichée, telles que le
    /// catalogue les contient. Une photo absente du dictionnaire est « Sans
    /// décision ». Jamais une copie optimiste : elles viennent de l'observation.
    @Published private(set) var decisions: [Int64: PhotoDecision] = [:]
    @Published var selectedPhotoID: Int64?
    @Published private(set) var discovery: DiscoveryStatus = .idle
    @Published private(set) var isRestoring = true
    @Published private(set) var fatalError: String?
    @Published private var sessions: [Int64: FolderSession] = [:]
    @Published var notice: String?
    /// Échec d'enregistrement d'une décision (FR-019). Affiché par une bannière
    /// de la fenêtre, **non modale** : pas d'alerte, les raccourcis et les flèches
    /// continuent d'agir. Effacé par la prochaine décision enregistrée, par un
    /// changement de bibliothèque ou par la personne.
    @Published private(set) var decisionError: String?
    /// Option « Passer à la photo suivante après une décision » (FR-017).
    /// Désactivée tant que la personne ne l'a pas activée elle-même ; lue dans
    /// les préférences au démarrage, écrite seulement par `setAdvanceAfterDecision`.
    @Published private(set) var advanceAfterDecision: Bool

    /// Clé de la préférence dans `UserDefaults` (un booléen : pas une donnée de tri).
    static let advancePreferenceKey = "advanceAfterDecision"

    let thumbnails: ThumbnailLoader
    let preview: PreviewController
    /// Change chaque fois que la grille doit reprendre le focus clavier :
    /// ouverture, changement de bibliothèque, retour du panneau d'ajout,
    /// retour dans l'application.
    @Published private(set) var gridFocusToken = 0

    /// Le panneau d'ajout ; remplacé par un double dans les tests.
    private let chooseFolder: @MainActor () -> URL?
    private let catalog: Catalog?
    private let access: LibraryAccess?
    private let preferences: UserDefaults
    private var scope: WorkScope?
    private var librarySubscription: CatalogSubscription?
    private var countSubscription: CatalogSubscription?
    private var photoSubscription: CatalogSubscription?
    private var decisionSubscription: CatalogSubscription?
    private var started = false
    private var observers: [NSObjectProtocol] = []

    /// `catalogDirectory` et `cacheDirectory` valent nil pour l'application
    /// (conteneur sandbox) ; les tests passent des dossiers temporaires et une
    /// suite de préférences temporaire.
    init(
        catalogDirectory: URL? = nil,
        cacheDirectory: URL? = nil,
        folders: FolderAccessing = SystemFolderAccess(),
        previewDecoder: PreviewCoordinator? = nil,
        preferences: UserDefaults = .standard,
        chooseFolder: @escaping @MainActor () -> URL? = { FolderPicker.chooseFolder() }
    ) {
        self.chooseFolder = chooseFolder
        self.preferences = preferences
        // `bool(forKey:)` vaut false quand rien n'a été écrit : jamais activée sans geste.
        advanceAfterDecision = preferences.bool(forKey: Self.advancePreferenceKey)
        let cache = cacheDirectory
            ?? (try? ThumbnailLoader.defaultCacheDirectory())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("MediaHubCulling-thumbnails")
        let loader = ThumbnailLoader(cacheDirectory: cache)
        thumbnails = loader
        preview = PreviewController(coordinator: previewDecoder ?? PreviewCoordinator(), thumbnails: loader)
        do {
            let catalog = try Catalog(directory: try catalogDirectory ?? Catalog.defaultDirectory())
            self.catalog = catalog
            self.access = LibraryAccess(catalog: catalog, folders: folders)
        } catch {
            catalog = nil
            access = nil
            fatalError = "Le catalogue de MediaHubCulling n'a pas pu être ouvert : \(error.localizedDescription)"
            isRestoring = false
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.shutDown() }
        })
        // Revenir dans l'application (autre application, panneau système) :
        // les flèches doivent de nouveau agir sur la grille.
        for name in [NSApplication.didBecomeActiveNotification, NSWindow.didBecomeKeyNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.requestGridFocus() }
            })
        }
    }

    func requestGridFocus() {
        gridFocusToken &+= 1
    }

    var selectedLibrary: Bibliotheque? {
        libraries.first { $0.id == selectedLibraryID }
    }

    var selectedPhoto: Photo? {
        guard let selectedPhotoID else { return nil }
        return photos.first { $0.id == selectedPhotoID }
    }

    /// Décision de la photo sélectionnée ; `nil` : « Sans décision » (ou aucune photo).
    var selectedDecision: PhotoDecision? {
        selectedPhotoID.flatMap { decisions[$0] }
    }

    /// Racine lisible de la bibliothèque affichée, si l'accès est ouvert.
    var selectedRoot: URL? {
        selectedLibraryID.flatMap { sessions[$0]?.url }
    }

    // MARK: - Lancement

    /// Restaure les bibliothèques. Renvoie la tâche de restauration (utile aux tests).
    @discardableResult
    func start() -> Task<Void, Never>? {
        guard !started, let catalog, let access else { return nil }
        started = true
        librarySubscription = catalog.observeLibraries { [weak self] in self?.libraries = $0 }
        countSubscription = catalog.observePhotoCounts { [weak self] in self?.photoCounts = $0 }
        let known = (try? catalog.libraries()) ?? []
        libraries = known
        return Task {
            let restored = await LaunchRestore.restore(libraries: known, access: access)
            sessions = restored
            isRestoring = false
            if let first = ((try? catalog.libraries()) ?? known).first {
                select(libraryID: first.id)
            }
        }
    }

    // MARK: - Ajout

    /// Choix explicite d'un dossier. Annuler le panneau ne change rien (US1-4).
    func addFolder() {
        guard access != nil else { return }
        let url = chooseFolder()
        // Retour du panneau, validé ou annulé : la grille reprend le clavier.
        requestGridFocus()
        guard let url else { return }
        Task { await add(folder: url) }
    }

    /// Ajoute (ou met à jour) la bibliothèque d'un dossier déjà choisi, ouvre
    /// l'accès et l'affiche.
    func add(folder url: URL) async {
        guard let access else { return }
        do {
            let added = try await Task.detached(priority: .userInitiated) { () throws -> (Bibliotheque, FolderSession?) in
                let library = try access.add(folder: url)
                return (library, try access.reopen(library))
            }.value
            sessions[added.0.id]?.stop()
            sessions[added.0.id] = added.1
            select(libraryID: added.0.id, restart: true)
        } catch {
            notice = "Le dossier n'a pas pu être ajouté : \(error.localizedDescription)"
        }
    }

    // MARK: - Sélection d'une bibliothèque

    /// Affiche une bibliothèque. L'ancienne découverte et ses vignettes
    /// s'arrêtent ; la nouvelle démarre si le dossier est lisible.
    func select(libraryID: Int64, restart: Bool = false) {
        guard let catalog else { return }
        if libraryID == selectedLibraryID, !restart { return }
        scope?.cancelAll()
        scope = nil
        discovery = .idle
        photoSubscription = nil
        decisionSubscription = nil
        decisionError = nil
        selectedPhotoID = nil
        photos = []
        photosLoaded = false
        decisions = [:]
        selectedLibraryID = libraryID
        requestGridFocus()
        photoSubscription = catalog.observePhotos(inLibrary: libraryID) { [weak self] photos in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.photos = photos
            self.photosLoaded = true
            if let id = self.selectedPhotoID, !photos.contains(where: { $0.id == id }) {
                self.selectedPhotoID = nil
            }
        }
        // Les décisions se lisent sur les photos de la bibliothèque, quel que
        // soit son état : une bibliothèque absente garde ses décisions lisibles.
        decisionSubscription = catalog.observeDecisions(inLibrary: libraryID) { [weak self] decisions in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.decisions = decisions
        }
        refreshAccessAndDiscover(libraryID: libraryID)
    }

    // MARK: - Décisions

    /// Applique une décision à la photo sélectionnée AU MOMENT DE L'APPEL
    /// (FR-008) : l'identifiant est capturé ici, avant toute écriture. La
    /// sélection ne change pas. L'état affiché ne change que par l'observation
    /// du catalogue (FR-019) ; un échec d'écriture se signale dans `notice`.
    /// Sans photo sélectionnée, rien ne se passe.
    ///
    /// Passage à la suivante (FR-017) : seulement si l'option est activée, après
    /// « Conserver », « À revoir » ou « Rejeter », et seulement une fois
    /// l'écriture réussie. « Sans décision », une photo disparue, une erreur
    /// d'écriture ou la dernière photo de la grille laissent la sélection en place.
    /// Une décision déjà enregistrée à l'identique (`unchanged`) est une écriture
    /// réussie : la photo porte bien la décision demandée, on avance.
    func decide(_ action: DecisionAction) {
        guard let catalog, let photoID = selectedPhotoID else { return }
        // Bouton ou touche, le clavier doit rester à la grille.
        defer { requestGridFocus() }
        do {
            let result = try catalog.setDecision(action.decision, forPhoto: photoID)
            decisionError = nil
            switch result {
            case .photoNotFound:
                // La photo a disparu entre la sélection et l'action : rien n'est écrit.
                if selectedPhotoID == photoID { selectedPhotoID = nil }
            case .changed, .unchanged:
                if advanceAfterDecision, action != .clear { selectPhoto(after: photoID) }
            }
        } catch {
            // Ni alerte, ni avance, ni changement de l'état affiché : la photo
            // garde la décision que le catalogue contient.
            decisionError = "La décision n'a pas pu être enregistrée : \(error.localizedDescription) La photo garde sa décision précédente."
        }
    }

    /// Ferme le message d'erreur de décision.
    func dismissDecisionError() {
        decisionError = nil
        requestGridFocus()
    }

    /// Sélectionne la photo qui suit `id` dans l'ordre de la grille. Ne fait
    /// rien si la sélection a quitté `id` entre-temps ou si `id` est la dernière.
    private func selectPhoto(after id: Int64) {
        guard selectedPhotoID == id,
              let index = photos.firstIndex(where: { $0.id == id }),
              index + 1 < photos.count
        else { return }
        selectedPhotoID = photos[index + 1].id
    }

    /// Change l'option « Passer à la photo suivante » (geste de la personne) et
    /// la mémorise. Le clavier revient à la grille : un clic sur la case ne doit
    /// pas priver les raccourcis de leur focus.
    func setAdvanceAfterDecision(_ value: Bool) {
        advanceAfterDecision = value
        preferences.set(value, forKey: Self.advancePreferenceKey)
        requestGridFocus()
    }

    /// Réessaie d'ouvrir le dossier (disque rebranché, dossier remis en place).
    func retry(libraryID: Int64) {
        select(libraryID: libraryID, restart: true)
    }

    private func refreshAccessAndDiscover(libraryID: Int64) {
        guard let catalog, let access, let library = try? catalog.library(id: libraryID) else { return }
        let scope = WorkScope()
        self.scope = scope
        discovery = .running(found: 0)
        let model = self
        scope.launch(priority: .userInitiated) {
            var session: FolderSession? = await model.currentSession(libraryID)
            if session == nil || library.state != .online {
                session = try? access.reopen(library)
                await model.store(session, for: libraryID)
            }
            guard let session, !Task.isCancelled else {
                await model.discoveryEnded(libraryID: libraryID)
                return
            }
            let outcome = await LibraryDiscovery(catalog: catalog).run(
                library: library, root: session.url
            ) { found in
                Task { @MainActor in model.discoveryProgress(found, libraryID: libraryID) }
            }
            await model.discoveryEnded(libraryID: libraryID, outcome: outcome)
        }
    }

    private func currentSession(_ id: Int64) -> FolderSession? { sessions[id] }

    private func store(_ session: FolderSession?, for id: Int64) {
        sessions[id]?.stop()
        sessions[id] = session
    }

    private func discoveryProgress(_ found: Int, libraryID: Int64) {
        guard libraryID == selectedLibraryID, case .running = discovery else { return }
        discovery = .running(found: found)
    }

    private func discoveryEnded(libraryID: Int64, outcome: DiscoveryOutcome? = nil) {
        guard libraryID == selectedLibraryID else { return }
        if case .cancelled = outcome { return }
        discovery = .idle
        if case let .failed(message) = outcome {
            notice = "La découverte des photos a échoué : \(message)"
        }
    }

    // MARK: - Fermeture

    func shutDown() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        scope?.cancelAll()
        scope = nil
        photoSubscription = nil
        decisionSubscription = nil
        sessions.values.forEach { $0.stop() }
        sessions.removeAll()
    }
}
