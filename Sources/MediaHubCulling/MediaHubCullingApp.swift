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
    @Published var selectedPhotoID: Int64?
    @Published private(set) var discovery: DiscoveryStatus = .idle
    @Published private(set) var isRestoring = true
    @Published private(set) var fatalError: String?
    @Published private var sessions: [Int64: FolderSession] = [:]
    @Published var notice: String?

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
    private var scope: WorkScope?
    private var librarySubscription: CatalogSubscription?
    private var countSubscription: CatalogSubscription?
    private var photoSubscription: CatalogSubscription?
    private var started = false
    private var observers: [NSObjectProtocol] = []

    /// `catalogDirectory` et `cacheDirectory` valent nil pour l'application
    /// (conteneur sandbox) ; les tests passent des dossiers temporaires.
    init(
        catalogDirectory: URL? = nil,
        cacheDirectory: URL? = nil,
        folders: FolderAccessing = SystemFolderAccess(),
        previewDecoder: PreviewCoordinator? = nil,
        chooseFolder: @escaping @MainActor () -> URL? = { FolderPicker.chooseFolder() }
    ) {
        self.chooseFolder = chooseFolder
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
        selectedPhotoID = nil
        photos = []
        photosLoaded = false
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
        refreshAccessAndDiscover(libraryID: libraryID)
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
        sessions.values.forEach { $0.stop() }
        sessions.removeAll()
    }
}
