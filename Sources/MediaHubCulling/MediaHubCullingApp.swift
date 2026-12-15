import AppKit
import Combine
import CullingCore
import CullingMedia
import SwiftUI

@main
enum CullingMain {
    static func main() {
        if TechnicalExperimentLaunch.isRequested {
            TechnicalExperimentLaunch.runAndExit()
        }
        AppLanguage.bootstrapForRunningApp()
        #if DEBUG
        logDisplayLanguageAtStartup()
        #endif
        MediaHubCullingApp.main()
    }

    #if DEBUG
    private static func logDisplayLanguageAtStartup() {
        let envForce = ProcessInfo.processInfo.environment["CULLING_FORCE_LANGUAGE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        var line = L10n.text("DebugBootstrap.displayLanguage", AppLanguage.current.languageCode)
        if envForce { line += " " + L10n.text("DebugBootstrap.displayLanguageForced") }
        NSLog("%@", line)
    }
    #endif
}

struct MediaHubCullingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("MediaHubCulling", id: "main") {
            AppWindowRoot(model: model)
                .task { model.start() }
        }
        .defaultSize(width: 1280, height: 800)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(AppShellText.addFolderMenu) { model.addFolder() }
                    .keyboardShortcut("o", modifiers: .command)
                Button(model.notesWriteMenuTitle) { model.performNotesWriteMenu() }
                    .help(FileWriteCopy.notesHelp)
                    .disabled(model.selectedLibrary == nil)
                Button(model.decisionsWriteMenuTitle) { model.performDecisionsWriteMenu() }
                    .help(FileWriteCopy.decisionsHelp)
                    .disabled(model.selectedLibrary == nil)
                Button(StarKeepText.menu) { model.confirmKeepAlreadyStarred() }
                    .disabled(model.libraries.isEmpty)
                RefreshMenuItem(model: model)
            }
            // Édition › Tout sélectionner. Le premier répondeur décide : un champ sélectionne son texte,
            // la grille sélectionne le résultat affiché. Le brouillon de filtres n'entre pas dans ce résultat.
            CommandGroup(replacing: .textEditing) {
                Button(AppShellText.selectAllMenu) { EditSelectionCommand.selectAll() }
                    .keyboardShortcut("a", modifiers: .command)
            }
            // Présentation (menu système « View ») : options hors barre de filtres (slice 058).
            CommandGroup(after: .toolbar) {
                Toggle(isOn: Binding(
                    get: { model.showThumbnailFileNames },
                    set: { model.setShowThumbnailFileNames($0) }
                )) {
                    Text(AppShellText.showThumbnailFileNamesMenu)
                }
                Toggle(isOn: Binding(
                    get: { model.keepInspectorVisible },
                    set: { model.setKeepInspectorVisible($0) }
                )) {
                    Text(AppShellText.keepInspectorVisibleMenu)
                }
            }
        }
    }
}

enum TitleBarChrome {
    /// Marge sous les boutons de fenêtre en plein contenu (mesurée hors écran, fenêtre titrée transparente).
    static let contentTopInset: CGFloat = 28
}

/// Contenu de la fenêtre unique, avec le chrome exact de l'application. Les tests le montent tel quel.
struct AppWindowRoot: View {
    @ObservedObject var model: AppModel

    var body: some View {
        LibraryWindow(model: model)
            .frame(minWidth: 1020, minHeight: 640)
            .preferredColorScheme(.dark)
            // La barre unifiée gardait une bande vide après le retrait du bouton.
            .toolbar(.hidden, for: .windowToolbar)
            .background(TitleBarSpace())
            // Réserve la bande des traffic lights : l’en-tête ne monte plus hors écran quand il grandit.
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: TitleBarChrome.contentTopInset)
            }
    }
}

/// Le contenu occupe le haut de la fenêtre. Les boutons fermer, réduire
/// et zoomer restent ; chaque colonne peint son propre fond derrière eux.
struct TitleBarSpace: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { TitleBarSpaceView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

private final class TitleBarSpaceView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        collapseEmptyToolbar()
    }

    override func layout() {
        super.layout()
        collapseEmptyToolbar()
    }

    private func collapseEmptyToolbar() {
        guard let window else { return }
        let alreadyCollapsed = window.titlebarAppearsTransparent
            && window.titleVisibility == .hidden
            && window.styleMask.contains(.fullSizeContentView)
            && window.toolbar == nil
        if alreadyCollapsed { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.toolbar = nil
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
    static func chooseFolder(message: String = AppShellText.chooseFolderMessage) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = AppShellText.chooseFolderPanelPrompt
        panel.message = message
        return panel.runModal() == .OK ? panel.url : nil
    }

    static var grantContext = (name: AppShellText.grantContextLibrary, directory: URL?.none)

    static func chooseWriteFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.title = AppShellText.chooseWriteFolderTitle
        panel.prompt = AppShellText.authorizeWritePrompt
        panel.message = FileWriteCopy.grantPanel(libraryName: grantContext.name)
        if let directory = grantContext.directory, FileManager.default.fileExists(atPath: directory.path) {
            panel.directoryURL = directory
        }
        return panel.runModal() == .OK ? panel.url : nil
    }
}

/// Modale de Culling. Elle n'accorde pas l'accès macOS : le signet d'écriture existe déjà.
enum NotesWriteAlert {
    static func prepared(libraryName: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = FileWriteCopy.notesTitle
        alert.informativeText = FileWriteCopy.notesPrompt(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: FileWriteCopy.activateButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        alert.window.setAccessibilityHelp(FileWriteCopy.notesHelp)
        return alert
    }

    static func confirm(libraryName: String) -> Bool {
        prepared(libraryName: libraryName).runModal() == .alertFirstButtonReturn
    }
}

/// Modale des décisions. Distincte de celle des notes : le même signet ne couvre pas les deux accords.
enum KeywordsWriteAlert {
    static func confirm(libraryName: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = AppShellText.keywordsWriteTitle
        alert.informativeText = AppShellText.keywordsWritePrompt(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: AppShellText.activateWriteButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
}

enum DecisionsWriteAlert {
    static func prepared(libraryName: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = FileWriteCopy.decisionsTitle
        alert.informativeText = FileWriteCopy.decisionsPrompt(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: FileWriteCopy.activateDecisionsButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        alert.window.setAccessibilityHelp(FileWriteCopy.decisionsHelp)
        return alert
    }

    static func confirm(libraryName: String) -> Bool {
        prepared(libraryName: libraryName).runModal() == .alertFirstButtonReturn
    }
}

enum DiscoveryStatus: Equatable {
    case idle
    case running(found: Int)
}

/// Lecture des mots-clés après la découverte (slice 003). Elle ne retient jamais
/// la grille : les photos sont affichées avant, pendant et après.
enum KeywordIndexingStatus: Equatable {
    case idle
    case running(done: Int, total: Int)
}

/// Filtre par mot-clé de la bibliothèque affichée (slice 003, story 2). Un seul
/// à la fois, jamais mémorisé : il vaut pour la bibliothèque affichée et pour la
/// session. Identifié par la clé de comparaison du chemin (casse et Unicode
/// ignorés, accents conservés), pas par son orthographe affichée.
struct KeywordFilter: Equatable {
    let pathKey: String
    /// Orthographe affichée, telle que la liste ou le bloc la donnaient au choix.
    let components: [String]

    var displayText: String { components.joined(separator: " › ") }
}

/// Personne dont la vue est affichée (slice 006) : identifiée par sa forme de comparaison, comme un
/// filtre l'est par la clé de son chemin. `displayName` suit l'orthographe la plus fréquente de la
/// bibliothèque tant que la personne y figure, puis reste celle de la dernière liste.
struct ActivePerson: Equatable {
    let nameKey: String
    var displayName: String
}

/// Feuille de nom d'une collection (slice 004) : création depuis le filtre actif, ou
/// renommage. Le message d'erreur est affiché dans la feuille, qui reste ouverte.
struct CollectionDraft: Equatable {
    enum Mode: Equatable {
        /// Enregistrer la combinaison de filtres active (slice 024 ; un mot-clé seul reste la règle de la
        /// slice 004), bibliothèque affichée.
        case create(libraryID: Int64, criteria: FilterCriteria)
        /// Slice 005 : collection **manuelle**, vide, ou avec la photo sélectionnée à l'ouverture
        /// (capturée ici, comme une décision capture sa photo) : créée et remplie en une transaction.
        case createManual(libraryID: Int64, addingPhotoID: Int64?)
        case rename(id: Int64)
    }

    let mode: Mode
    var name: String
    /// « Mot-clé : Lieux › Architecture », « Décisions : Conserver · Étoiles : … » (création d'une intelligente) ; vide sinon.
    let ruleText: String
    var message: String?
}

/// Limite le nombre de rapports de progression vers l'acteur principal.
private final class ProgressThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private var last = Date.distantPast

    func shouldReport(done: Int, total: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let now = Date()
        guard done == 0 || done >= total || now.timeIntervalSince(last) >= 0.15 else { return false }
        last = now
        return true
    }
}

/// État de l'application : bibliothèques, photos de la bibliothèque affichée,
/// sélection et découverte en cours. Le travail lourd tourne hors de l'acteur
/// principal ; ce modèle ne reçoit que des résultats.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var libraries: [Bibliotheque] = []
    @Published private(set) var photoCounts: [Int64: Int] = [:]
    @Published private(set) var selectedLibraryID: Int64?
    /// **Toutes** les photos de la bibliothèque affichée, filtre ou pas. C'est le
    /// total de « n photos sur N ». La grille, la sélection, les flèches et
    /// l'avance travaillent sur `displayedPhotos`.
    @Published private(set) var photos: [Photo] = []
    /// Les photos de la grille : `photos` sans filtre, sinon celles qui portent le
    /// mot-clé (ou un descendant), dans l'ordre de la grille.
    @Published private(set) var displayedPhotos: [Photo] = []
    /// Entrées publiées, dans l'ordre de la grille. L'identité d'un couple est celle du JPEG.
    @Published private(set) var browseEntries: [BrowseEntry] = []
    /// Fichier consulté pour une entrée, pour cette session seulement. Absent : le JPEG.
    @Published private(set) var consultedByEntry: [Int64: Int64] = [:]
    /// Bilan par membre après un geste sur un couple. Jamais « le couple est écrit ».
    @Published private(set) var memberWriteReport: String?
    /// Catégorie du bilan : il reste associé à la note (FR-033). Une décision ou un geste sur les mots-clés
    /// n'en produit pas, et un bilan de note n'est jamais affiché comme celui d'une autre catégorie.
    @Published private(set) var memberWriteReportCategory: WriteReportCategory?
    /// Ajouté aux confirmations existantes quand elles visent les deux fichiers d'un couple.
    @Published private(set) var concernedFilesClause: String = ""
    private var capturePairs: [StoredCapturePair] = []
    private var resultFileCount = 0
    /// Ce que dit un bilan d'écriture par fichier.
    enum WriteReportCategory: Equatable, Sendable { case note }
    private var coupleWriteJPEG: Int64?
    private var coupleWriteDNG: Int64?
    @Published private(set) var photosLoaded = false
    /// Filtre actif de la bibliothèque affichée (`nil` : bibliothèque entière).
    @Published private(set) var keywordFilter: KeywordFilter?
    /// Limites de lecture connues dans la bibliothèque affichée : la barre d'un
    /// filtre actif signale des résultats potentiellement incomplets.
    @Published private(set) var keywordReadLimits = KeywordReadLimits()
    /// La liste des mots-clés est ouverte au-dessus de la grille.
    @Published private(set) var isKeywordListOpen = false
    /// Mots-clés de la bibliothèque, lus seulement tant que la liste est ouverte.
    @Published private(set) var libraryKeywords: [LibraryKeyword] = []
    /// Collections intelligentes de la bibliothèque affichée, avec leur nombre (slice 004).
    /// Lues dans le catalogue ; jamais une copie de photos.
    @Published private(set) var collections: [CollectionSummary] = []
    /// Collection **sélectionnée** : son filtre est appliqué ET la personne l'a choisie dans la
    /// barre latérale (ou vient de la créer). Un filtre ordinaire (liste des mots-clés) la
    /// laisse à `nil`. Toute autre façon de changer ou de retirer le filtre l'efface.
    @Published private(set) var activeCollectionID: Int64?
    /// Collections **manuelles** de la bibliothèque affichée (slice 005) : nombre de photos
    /// présentes (exact, jamais provisoire) et membres introuvables, lus dans le catalogue.
    @Published private(set) var manualCollections: [ManualCollectionSummary] = []
    /// Photos présentes de la collection **manuelle** affichée : la portée de la grille.
    /// Non nil **seulement** quand la collection active est manuelle ; alors `keywordFilter == nil`.
    @Published private(set) var memberPhotoIDs: Set<Int64>?
    /// Collections manuelles qui contiennent la photo sélectionnée (jamais celles d'une autre photo).
    @Published private(set) var membershipCollectionIDs: Set<Int64> = []
    /// Oubli des membres introuvables en attente de confirmation (identifiant de la collection).
    @Published private(set) var pendingMissingForgetID: Int64?
    /// Feuille de nom ouverte (création ou renommage), `nil` sinon.
    @Published private(set) var collectionDraft: CollectionDraft? {
        didSet {
            // Slice 026 : la feuille fermée sans enregistrement rend le panneau tenu dessous, avec son brouillon.
            guard collectionDraft == nil, filterPanel.phase == .held, filterPanel.cover == .sheet else { return }
            filterPanel.sheetCancelled()
            filterPanelFocusToken &+= 1
        }
    }
    /// Suppression en attente de confirmation, `nil` sinon. Rien n'est supprimé avant.
    @Published private(set) var pendingCollectionDeletion: PhotoCollection?
    /// Retrait d'une bibliothèque en attente de confirmation, `nil` sinon. Rien n'est masqué avant.
    @Published private(set) var pendingLibraryWithdrawal: Bibliotheque?
    /// Texte du champ de recherche de la liste : il réduit la liste, jamais la grille.
    @Published private(set) var keywordSearchText = ""
    /// Personnes de la bibliothèque affichée (slice 006) : une ligne par nom inscrit dans les fichiers,
    /// nombre de photos, lues dans le catalogue ; jamais une copie de photos.
    @Published private(set) var people: [LibraryPerson] = []
    /// Limites de lecture des personnes (photos non lues, lecture potentiellement incomplète).
    @Published private(set) var peopleReadLimits = PeopleReadLimits()
    /// La section « Personnes » montre toutes ses lignes (dépliant sur place).
    @Published private(set) var isPeopleListExpanded = false
    /// Vue d'une personne : **exclusive** (ni filtre, ni collection). `nil` : aucune.
    @Published private(set) var activePerson: ActivePerson?
    /// Arbre des périodes (slice 007) : classement par **dossiers** de `photos`, reconstruit à chaque
    /// émission de `photos` (en mémoire : aucune requête, aucun fichier lu).
    @Published private(set) var periodIndex: PeriodIndex = .empty
    /// Vue d'une période : **exclusive** (ni filtre, ni collection, ni personne). `nil` : aucune.
    @Published private(set) var activePeriod: PeriodSelection?
    /// Années dépliées dans l'arbre ; en mémoire, remises à zéro au changement de bibliothèque, jamais enregistrées.
    @Published private(set) var expandedYears: Set<Int> = []
    /// Tout l'arbre est replié sous la ligne de la bibliothèque (chevron de la ligne).
    @Published private(set) var isPeriodTreeCollapsed = false
    /// Décisions des photos de la bibliothèque affichée, telles que le
    /// catalogue les contient. Une photo absente du dictionnaire est « Sans
    /// décision ». Jamais une copie optimiste : elles viennent de l'observation.
    @Published private(set) var decisions: [Int64: PhotoDecision] = [:]
    /// Notes posées dans Culling. L'absence de clé n'est pas un effacement : voir `ratingClears`.
    @Published private(set) var ratings: [Int64: PhotoRating] = [:]
    /// Effacements explicites, par identité de la note externe observée au geste.
    @Published private(set) var ratingClears: [Int64: String] = [:]
    /// Notes lues dans les fichiers et sidecars. Elles ne sont pas des intentions.
    @Published private(set) var fileRatings: [Int64: FileRatingRead] = [:]
    /// Dernier accord de note. Un conflit y reste visible sans écraser la note locale.
    @Published private(set) var ratingSync: [Int64: RatingSyncState] = [:]
    /// État d'écriture dans le fichier. Distinct de `ratings` et de `ratingClears`.
    @Published private(set) var fileWrites: [Int64: FileWriteRecord] = [:]
    /// Détail technique du dernier échec, pour le message. Perdu au relancement : la raison classée reste.
    private var writeDiagnostics: [Int64: String] = [:]
    private var groupWriteLedger: GroupWriteLedger?
    /// Dossier déjà proposé, puis annulé. Une note suivante ne rouvre pas le sélecteur.
    private var writeGrantDeclined: Set<Int64> = []
    /// Signet d'écriture présent, mais macOS ne l'ouvre plus. Le bouton propose de redésigner le dossier.
    private var writeGrantInvalid: Set<Int64> = []
    /// Intention locale encore à recopier, y compris quand une écriture vérifiée précédente reste affichée.
    private var deferredFileWrites: Set<Int64> = []
    /// Posé avant la tâche, dès le clic. Un second clic ne lance rien.
    @Published private(set) var fileWriteInFlight = false
    private(set) var fileWriteLaunches = 0
    private var directQueue = DirectFileWriteQueue()
    /// Valeur déjà sortie de la file. Une demande identique n'en ajoute pas une autre.
    private var directValueInFlight: [Int64: ValeurEcrite] = [:]
    /// Empêche de recalculer l'accord pendant que ce recalcul republie les notes.
    private var settlingNotes = false
    private let fileWriteEpochs = FileWriteEpochs()
    private var directWritePump: Task<Void, Never>?
    private let fileWriteBackups: URL?
    /// Décisions visibles dans la grille, pour lire d'abord leur fichier.
    let pickVisible = PickVisibleIDs()
    private var visiblePickCache: [Int64] = []
    private var pickEpochs = FileWriteEpochs()
    private var pickJobs: [(assetID: Int64, epoch: UInt64, force: Bool, rebind: Bool)] = []
    /// Photo dont l'écriture de décision est sortie de la file et n'a pas encore fini.
    private var pickInFlight: Int64?
    /// Identité produite par une écriture de cette file, pour enchaîner une annulation sans la prendre pour une modification externe.
    private var pickWrittenIdentity: [Int64: PickLabelFile.Fingerprint] = [:]
    private var pickPump: Task<Void, Never>?
    private var pickAttentionSubscription: CatalogSubscription?
    @Published private(set) var pickSync: PickSyncStatus = .idle
    @Published private(set) var pickNotice: PickNotice?
    @Published private(set) var pickAttention = PickAttention()
    /// Filtre de note en cours. Il n'est pas restauré au relancement.
    @Published private(set) var activeNoteFilter: NoteFilterChoice?
    /// Filtres combinables de la barre (slice 024) : **indépendants de la vue**, ils s'appliquent dans la vue
    /// courante (bibliothèque, collection, personne, période…). Non restaurés au relancement.
    @Published private(set) var filters = FilterCriteria()
    /// Texte tapé dans le champ de recherche, tel quel ; `filters.name` en est la forme normalisée.
    @Published private(set) var filterSearchText = ""
    /// Mode du champ : nom (filtre immédiat) ou contenu (validation à l'Entrée). Non persisté.
    @Published private(set) var filterSearchMode: ContentSearchFieldMode = .name
    /// Brouillon du mode Contenu : ne lance pas de recherche à la frappe.
    @Published private(set) var contentSearchDraftText = ""
    /// Tri de session pendant une recherche active ; `nil` hors recherche.
    @Published var contentSearchSessionSort: ContentSearchSessionSortOrder?
    @Published var isContentSearchDetailsPresented = false
    @Published var isContentSearchLimitsPresented = false
    /// Incrémenté pour ouvrir la feuille Réglages de l'inspecteur (bandeau modèle 047).
    @Published var inspectorSettingsPresentRequest: UInt64 = 0
    #if DEBUG
    /// Tests : rejoue l'ancien `DisclosureGroup` inline dans l'en-tête (régression Limites).
    #endif
    /// Le champ de recherche a le focus : la grille ne le lui reprend pas pendant la saisie.
    @Published private(set) var isFilterSearchFocused = false
    /// Slice 026 : session du panneau « Filtres » (brouillon des décisions, étoiles, mot-clé et formats). Les critères
    /// appliqués restent `filters` ; le brouillon ne les touche qu'à « Appliquer ».
    @Published private(set) var filterPanel = FilterPanelSession()
    /// Jetons de focus : le panneau reçoit le clavier (ouverture, retour), le bouton « Filtres » le reçoit (abandon).
    @Published private(set) var filterPanelFocusToken = 0
    @Published private(set) var filtersButtonFocusToken = 0
    /// Règle de la collection intelligente combinée affichée (slice 024), `nil` sinon. C'est la vue, pas un filtre.
    @Published private(set) var ruleCriteria: FilterCriteria?
    /// Lectures techniques de la bibliothèque affichée, séparées des décisions.
    @Published private(set) var technicalReadings: [Int64: TechnicalRecord] = [:]
    /// Demande en cours ou tout juste terminée. `nil` : aucune. Elle ne reprend pas au relancement.
    @Published var technicalJob: TechnicalJobStatus?
    /// Refus d'une demande qui n'a pas démarré.
    @Published var technicalNotice: String?
    @Published var selectedPhotoID: Int64? {
        didSet {
            // Écriture directe (avance, comparaison, voisine, liaison) : la sélection redevient cette seule photo.
            if !isApplyingSelection {
                let collapsed = SelectionState.single(selectedPhotoID)
                if selection != collapsed {
                    isApplyingSelection = true
                    selection = collapsed
                    isApplyingSelection = false
                }
            }
            if oldValue != selectedPhotoID {
                selectionChangedForKeywords()
                selectionChangedForMembership()
                // Slice 009 : la vue agrandie montre toujours la photo sélectionnée ; sans sélection, elle se ferme.
                if selectedPhotoID == nil { closeViewer() } else { syncViewer() }
                // Slice 010 : la photo active de la comparaison EST la photo sélectionnée (C2). Une sélection vidée
                // la ferme ; une autre sélection que celle de la comparaison elle-même est ramenée à une règle pure.
                if isComparing { applyExternalSelectionToComparison() }
                scheduleAutomaticReading()
                refreshPickNotice()
            }
        }
    }
    /// Photos sélectionnées, dans l'ordre d'ajout. La principale est `selectedPhotoID`.
    @Published private(set) var selection: SelectionState = .empty
    private var isApplyingSelection = false
    /// Distingue un changement de vue (principale seule) d'une actualisation (intersection).
    private var pendingViewChange = false
    /// Augmente à chaque écriture de décision réussie. Une annulation plus ancienne est refusée.
    private(set) var decisionRevision = 0
    /// Un seul niveau. Le menu le consulte sur la grille quand elle a le focus ; un champ a le sien.
    let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.levelsOfUndo = 1
        return manager
    }()
    /// Message non modal de la dernière action groupée.
    @Published private(set) var groupResult: GroupResult?
    /// Nombre de photos du glissement en cours. `nil` : aucun glissement. La barre s'en sert pour laisser passer les clics.
    @Published private(set) var photoDragCount: Int?
    /// Collection sous le pointeur pendant le glissement.
    @Published private(set) var photoDropCue: PhotoDropCue?
    /// Photos figées au départ du glissement. L'annulation ne les écrit pas.
    private var draggedPhotos: PhotoDrag.Payload?
    /// Appelé entre la copie de la cible et l'écriture. Les tests s'en servent ; il est nul en usage normal.
    var beforeGroupWrite: (() -> Void)?
    private var pendingGroupUndo: PendingGroupUndo?

    var selectedPhotoIDs: Set<Int64> { selection.ids }
    var selectionCount: Int { selection.count }
    @Published private(set) var discovery: DiscoveryStatus = .idle
    @Published private(set) var isRestoring = true
    @Published private(set) var fatalError: String?
    @Published var sessions: [Int64: FolderSession] = [:]
    @Published var notice: String?
    /// Échec d'enregistrement d'une décision (FR-019). Affiché par une bannière
    /// de la fenêtre, **non modale** : pas d'alerte, les raccourcis et les flèches
    /// continuent d'agir. Effacé par la prochaine décision enregistrée, par un
    /// changement de bibliothèque ou par la personne.
    @Published private(set) var decisionError: String?
    /// Avancement de la lecture des mots-clés de la bibliothèque affichée.
    @Published private(set) var keywordIndexing: KeywordIndexingStatus = .idle
    @Published private(set) var semanticIndexingStatus = SemanticIndexingStatus(phase: .idle)
    @Published var isSemanticResumeDespiteSystemConfirmationPresented = false
    @Published private(set) var semanticModelReadiness: SemanticModelReadiness = .unconfigured
    @Published var contentSearchModelAvailability: ContentSearchModelAvailability = .absent
    @Published var contentSearchModelSource: SemanticModelActiveSource = .none
    @Published var contentSearchMigrationNotice: EmbeddedSemanticMigration.Notice?
    @Published var semanticModelImportProgress: Double?
    @Published var contentSearchImportFailure: String?
    /// Panneau bloquant sous le champ en mode Contenu. Recalculé hors du `body` SwiftUI.
    @Published var contentSearchPanelPresentation: ContentSearchPanelPresentation?
    @Published var contentSearchAnalysisStartBlockedMessage: String?
    var contentSearchPanelRefreshGeneration = 0
    @Published var pendingSemanticModelReplacement = false
    @Published var pendingSemanticModelRestore = false
    @Published var pendingRedundantImportRemoval = false
    /// Racine embarquée injectée par les tests. Le chemin réel lit le bundle.
    var testingEmbeddedSemanticRoot: URL?
    /// Accepte une racine de test sans l'empreinte du modèle de production.
    var testingTrustInjectedEmbeddedRoot = false
    /// Ignore `MEDIAHUB_SEMANTIC_MODEL_ROOT` le temps d'un test.
    var testingIgnoreDevelopmentSemanticRoot = false
    var contentSearchAvailabilityTrace: [ContentSearchModelAvailability] = []
    var semanticModelStore: SemanticModelStore?
    var semanticModelImportScope: WorkScope?
    var semanticModelImportCancelFlag: SemanticModelImportCancelFlag?
    var contentSearchTextEncoder: (any SemanticTextEncoding)?
    var contentSearchQueryTokenizer: (any ContentQueryTokenizing)?
    var contentSearchBlockingPanelDismissed = false
    /// Jeton du corpus au moment de la dernière validation ou « Actualiser » (résultat figé si l’analyse avance).
    var contentSearchFrozenCorpusToken: SemanticIndex.CorpusInvalidationToken?
    let contentSearchCorpusCache = ContentSearchCorpusCache()
    /// Dernière lecture du jeton d’invalidation (hors fil principal).
    var contentSearchLatestCorpusToken: SemanticIndex.CorpusInvalidationToken?
    /// Entrées déjà classées. Une republication identique ne relance pas le classement.
    var contentSearchRankedEntryIDs: Set<Int64>?
    /// Au-dessus de ce nombre, le reclassement part hors du fil principal. Les tests peuvent l'abaisser.
    var contentSearchSynchronousRankEntryBudget = 12_000
    var contentSearchCorpusTokenPollTask: Task<Void, Never>?
    var contentSearchLastCorpusTokenPoll: CFAbsoluteTime = 0
    private var contentSearchPanelLastRefresh: CFAbsoluteTime = 0
    var contentSearchFrozenTokenCaptureGeneration: UInt64 = 0

    func testingSetDiscoveryStatusForContentSearch(_ status: DiscoveryStatus) {
        discovery = status
        if filterSearchMode == .content, semanticRunToken != nil {
            refreshContentSearchPanelPresentation()
        }
    }

    func applySemanticIndexingStatus(_ status: SemanticIndexingStatus) {
        semanticIndexingStatus = status
        switch status.phase {
        case let .running(done, total), let .encoding(_, done, total):
            semanticIndexingProgressSnapshot = (done, total)
            if total > 0 {
                contentSearchAnalysisStartBlockedMessage = nil
            }
        case .idle:
            break
        }
        contentSearchNoteCorpusAfterIndexingProgress()
        let now = CFAbsoluteTimeGetCurrent()
        if now - contentSearchPanelLastRefresh >= 0.5 {
            contentSearchPanelLastRefresh = now
            refreshContentSearchPanelPresentation()
        }
    }

    func applySemanticModelReadiness(_ readiness: SemanticModelReadiness) {
        semanticModelReadiness = readiness
    }
    /// Échec d'écriture de la lecture des mots-clés : message non modal, jamais une alerte.
    @Published private(set) var keywordError: String?
    /// Découverte et lecture de la bibliothèque affichée en cours, et d'où elles viennent
    /// (`nil` : aucune). Posé **de façon synchrone** au lancement et levé à la toute fin,
    /// entre la découverte et la lecture comprises : une demande d'actualisation qui
    /// arrive entre les deux phases est donc ignorée, jamais doublée.
    @Published private(set) var activeRun: LibraryRunKind?
    /// Les mots-clés affichés viennent-ils de la dernière lecture réussie ?
    /// Remis à « à jour » seulement par une lecture qui va au bout ; un échec le
    /// marque « ancien » avec sa cause, jamais « aucun mot-clé ».
    @Published private(set) var keywordFreshness: KeywordFreshness = .current
    /// Bilan de la dernière actualisation (fermable). Effacé par la suivante et par un changement de bibliothèque.
    @Published private(set) var refreshReport: KeywordRefreshReport?
    /// Slice 008 : ce que la dernière découverte a fait des départs (avis fermable), l'historique des
    /// rapprochements de la bibliothèque affichée, la feuille « Rapprochements » et le refus d'une annulation.
    @Published private(set) var relocationNotice: RelocationNotice?
    @Published private(set) var relocationOverview: RelocationOverview = .empty
    @Published private(set) var isRelocationSheetPresented = false
    @Published private(set) var relocationUndoRefusal: RelocationUndoRefusal?
    @Published private(set) var pendingRelocationUndoID: Int64?
    /// Livraison 2 : propositions (calculées à la demande, jamais écrites), confirmation en cours, recherche.
    @Published private(set) var relocationProposals: [RelocationProposalGroup] = []
    /// Total **exact** des photos mises à part qui ont au moins un candidat (`relocationProposals` n'en charge
    /// qu'une page) et leurs identifiants : jamais un compteur plafonné présenté comme un total.
    @Published private(set) var relocationProposalTotal = 0
    @Published private(set) var relocationProposedIDs: Set<Int64> = []
    @Published private(set) var relocationDraft: RelocationDraft?
    @Published private(set) var relocationSearch: RelocationSearch?
    private var relocationProposalTask: Task<Void, Never>?
    /// Pages affichées (slice 008) : chaque liste montre une page et dit combien il en reste ; « Afficher
    /// davantage » charge la suivante. Remises à la première page à l'ouverture de la feuille.
    @Published private(set) var relocationShownEntries = RelocationPaging.entries
    @Published private(set) var relocationShownOthers = RelocationPaging.setAside
    @Published private(set) var relocationShownProposals = RelocationPaging.proposalGroups
    /// Tailles de page ; remplacées **seulement** par les tests du modèle, pour franchir les limites avec peu de
    /// fichiers (les tailles réelles sont franchies par les tests du catalogue).
    var relocationPageSizes = RelocationPageSizes()
    private var relocationCandidateLimits: [Int64: Int] = [:]
    private var relocationSubscribedLimits: [Int] = []
    /// Ce que la découverte apprend des fichiers (un `stat`, jamais le contenu) ; remplacé dans les tests.
    var fileObserver: any FileObserving = SystemFileObserver()
    /// Geste « Retirer quand même » : la prochaine découverte n'applique pas l'heuristique du dossier suspect.
    private var bypassSuspectGuardOnce = false
    private var relocationSubscription: CatalogSubscription?
    /// Ce que le catalogue contient pour `keywordInfoPhotoID`, jamais pour une autre photo.
    @Published private var keywordInfo: PhotoKeywordInfo = .pending
    private var keywordInfoPhotoID: Int64?
    /// Ce que le catalogue contient pour les personnes de `peopleInfoPhotoID`, jamais pour une autre photo.
    @Published private var peopleInfo: PhotoPeopleInfo = .pending
    private var peopleInfoPhotoID: Int64?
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
    /// Ne pas cacher l'inspecteur : la colonne droite reste à 340 pt même sans sélection. Absent = vrai.
    @Published private(set) var keepInspectorVisible: Bool
    /// Incrémenté seulement quand le sens ou le mode change vraiment, pour révéler la photo principale.
    @Published private(set) var presentationRevealToken = 0
    /// Menu Trier ou Affichage ouvert. Fermé : `nil`.
    @Published private(set) var openPresentationMenu: LibraryPresentationMenu?

    /// Clé de la préférence dans `UserDefaults` (un booléen : pas une donnée de tri).
    static let advancePreferenceKey = "advanceAfterDecision"
    /// Bibliothèque affichée au dernier choix. Une préférence d'interface, pas une donnée de tri :
    /// les collections restent dans le catalogue, rattachées à leur bibliothèque. Au relancement, ouvrir
    /// la première de la liste les masquait sans les effacer.
    static let displayedLibraryPreferenceKey = "displayedLibraryID"

    let thumbnails: ThumbnailLoader
    let preview: PreviewController
    /// Vue agrandie (slice 009) : images et niveau affiché. Aucune décision ni écriture ne passe par elle.
    let viewer: ViewerController
    /// La vue agrandie remplace la grille au centre de la fenêtre. Ouverte ⇔ `true` **et** une photo sélectionnée.
    @Published private(set) var isViewerOpen = false
    /// Comparaison de deux photos (slice 010) : deux contrôleurs de la vue agrandie, le volet actif, les ressources
    /// partagées. L'`AppModel` n'y met **aucun état de rendu** ; il garde la marque et quelques points d'entrée.
    let comparison: CompareController
    /// La comparaison remplace la grille ou la vue agrandie au centre. Ouverte ⇔ `true` **et** une photo sélectionnée.
    @Published private(set) var isComparing = false
    /// La première photo choisie avec `C`, en attente d'une seconde : **en mémoire seulement**, jamais enregistrée,
    /// jamais une décision, une collection ni une sélection. Une seule à la fois.
    @Published private(set) var compareMark: Int64?
    /// Change chaque fois que la grille doit reprendre le focus clavier :
    /// ouverture, changement de bibliothèque, retour du panneau d'ajout,
    /// retour dans l'application.
    @Published private(set) var gridFocusToken = 0

    /// Le panneau d'ajout ; remplacé par un double dans les tests.
    private let chooseFolder: @MainActor () -> URL?
    private let chooseWriteFolder: @MainActor () -> URL?
    private let chooseNotesActivation: @MainActor (String) -> Bool
    private let chooseDecisionsActivation: @MainActor (String) -> Bool
    private let chooseKeywordsActivation: @MainActor (String) -> Bool
    let chooseSemanticModelFolder: @MainActor () -> URL?
    let chooseSemanticModelRemovalConfirmation: @MainActor () -> Bool
    private(set) var catalog: Catalog?
    private(set) var access: LibraryAccess?
    let preferences: UserDefaults
    var scope: WorkScope?
    var semanticScope: WorkScope?
    var semanticRunToken: UUID?
    var semanticRunLibraryID: Int64?
    var semanticAutoStartTask: Task<Void, Never>?
    var semanticAutoStartScheduleToken: UUID?
    var testingSemanticAutoStartClock: AutoStartClock?
    var testingSemanticAutoStartDelay: TimeInterval?
    var testingSemanticAutoStartDidFire = false
    var testingSemanticIndexingStartCount = 0
    var testingSemanticSystemAutoResumeDelay: TimeInterval?
    var semanticSystemConditionMonitoring = SystemConditionMonitoring()
    var semanticSystemThrottleReason: SystemThrottleReason?
    var semanticSystemPauseReason: SystemThrottleReason?
    var semanticForceResumeDespiteSystem = false
    var semanticSystemAutoResumeTask: Task<Void, Never>?
    var semanticSystemMonitorTask: Task<Void, Never>?
    var semanticLastWorkerCapDecision: SemanticWorkerCapDecision?
    var semanticCooperativePauseRequestedByUser = false
    var semanticIndexingProgressSnapshot: (done: Int, total: Int)?
    let semanticThroughputTracker = SemanticThroughputTracker()
    var semanticThroughputLastRecordedDone = 0
    var semanticThroughputCachedETA: ContentSearchAnalysisETA = .unavailable
    var semanticThroughputTrackTask: Task<Void, Never>?
    var semanticAutoStartScheduledFireDate: Date?
    var semanticAutoStartCountdownTask: Task<Void, Never>?
    var semanticAutoStartCountdownTick = 0
    var semanticServices: SemanticIndexingServices
    var contentSearchController: ContentSearchController?
    private var contentSearchStateSink: AnyCancellable?
    var similarPhotoSearchController: SimilarPhotoSearchController?
    var similarPhotoSearchStateSink: AnyCancellable?
    var similarPhotoRankedScope: (generation: UInt64, entryIDs: Set<Int64>)?
    private var librarySubscription: CatalogSubscription?
    private var countSubscription: CatalogSubscription?
    private var photoSubscription: CatalogSubscription?
    private var decisionSubscription: CatalogSubscription?
    private var ratingSubscription: CatalogSubscription?
    private var ratingClearSubscription: CatalogSubscription?
    private var fileRatingSubscription: CatalogSubscription?
    private var ratingSyncSubscription: CatalogSubscription?
    /// Invalide une vérification des photos affichées devenue périmée.
    private var displayedCheckToken = 0
    private var fileWriteSubscription: CatalogSubscription?
    private var technicalSubscription: CatalogSubscription?
    var technicalTask: Task<Void, Never>?
    var technicalGate: TechnicalRunGate?
    var technicalJobIsAutomatic = false
    var automaticWaitTask: Task<Void, Never>?
    var automaticWaitID: Int64?
    var automaticDelayElapsed = false
    /// Photo dont l'automatisme vient d'être annulé : pas de relance tant que la principale ne change pas.
    var automaticSuppressedID: Int64?
    /// Remplace la mesure réelle dans les tests. Nil : `TechnicalReading.measure`.
    var technicalMeasureHook: (@Sendable (URL) throws -> TechnicalReading.Indicators)?
    var automaticStabilizationNanoseconds: UInt64 = TechnicalAutomaticRules.stabilizationNanoseconds
    private var keywordSubscription: CatalogSubscription?
    private var filterSubscription: CatalogSubscription?
    private var limitsSubscription: CatalogSubscription?
    private var keywordListSubscription: CatalogSubscription?
    private var collectionSubscription: CatalogSubscription?
    private var manualCollectionSubscription: CatalogSubscription?
    private var memberSubscription: CatalogSubscription?
    private var membershipSubscription: CatalogSubscription?
    private var membershipPhotoID: Int64?
    private var peopleSubscription: CatalogSubscription?
    private var peopleLimitsSubscription: CatalogSubscription?
    private var personSubscription: CatalogSubscription?
    private var peopleInfoSubscription: CatalogSubscription?
    /// Photos de la bibliothèque qui portent le nom de la personne affichée.
    private var personPhotoIDs: Set<Int64> = []
    /// Photos de la bibliothèque qui portent le mot-clé du filtre actif.
    private var filteredPhotoIDs: Set<Int64> = []
    /// Photos qui portent le mot-clé du filtre de la barre (slice 024), tenues à jour par une observation.
    private var filterKeywordIDs: Set<Int64> = []
    private var filterKeywordSubscription: CatalogSubscription?
    private let makeKeywordIndexer: @Sendable (Catalog) -> any KeywordIndexing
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
        viewerLoader: ViewerImageLoader? = nil,
        comparison: CompareController? = nil,
        preferences: UserDefaults = .standard,
        keywordIndexer: (@Sendable (Catalog) -> any KeywordIndexing)? = nil,
        semanticServices: SemanticIndexingServices = .productionUnconfigured(),
        chooseFolder: @escaping @MainActor () -> URL? = { FolderPicker.chooseFolder() },
        chooseWriteFolder: @escaping @MainActor () -> URL? = { FolderPicker.chooseWriteFolder() },
        chooseNotesActivation: @escaping @MainActor (String) -> Bool = { NotesWriteAlert.confirm(libraryName: $0) },
        chooseDecisionsActivation: @escaping @MainActor (String) -> Bool = { DecisionsWriteAlert.confirm(libraryName: $0) },
        chooseKeywordsActivation: @escaping @MainActor (String) -> Bool = { KeywordsWriteAlert.confirm(libraryName: $0) },
        chooseSemanticModelFolder: @escaping @MainActor () -> URL? = { SemanticModelFolderPicker.choosePackage() },
        chooseSemanticModelRemovalConfirmation: @escaping @MainActor () -> Bool = { SemanticModelRemovalAlert.confirm() },
        fileWriteBackups: URL? = nil
    ) {
        self.chooseFolder = chooseFolder
        self.chooseWriteFolder = chooseWriteFolder
        self.chooseNotesActivation = chooseNotesActivation
        self.chooseDecisionsActivation = chooseDecisionsActivation
        self.chooseKeywordsActivation = chooseKeywordsActivation
        self.chooseSemanticModelFolder = chooseSemanticModelFolder
        self.chooseSemanticModelRemovalConfirmation = chooseSemanticModelRemovalConfirmation
        self.fileWriteBackups = fileWriteBackups
        makeKeywordIndexer = keywordIndexer ?? { KeywordIndexer(catalog: $0) }
        self.semanticServices = semanticServices
        SemanticIndexErasure.installCoordinationIfNeeded()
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
        let cache = cacheDirectory
            ?? (try? ThumbnailLoader.defaultCacheDirectory())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("MediaHubCulling-thumbnails")
        let loader = ThumbnailLoader(cacheDirectory: cache)
        thumbnails = loader
        preview = PreviewController(coordinator: previewDecoder ?? PreviewCoordinator(), thumbnails: loader)
        viewer = ViewerController(loader: viewerLoader ?? ViewerImageLoader(), thumbnails: loader)
        self.comparison = comparison ?? CompareController(thumbnails: loader)
        do {
            let catalog = try Catalog(directory: try catalogDirectory ?? Catalog.defaultDirectory())
            self.catalog = catalog
            self.access = LibraryAccess(catalog: catalog, folders: folders)
        } catch {
            catalog = nil
            access = nil
            fatalError = AppShellText.catalogOpenFailed(cause: error.localizedDescription)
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
        observers.append(center.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.requestGridFocus()
                self?.checkDisplayedFiles()
                self?.resumeSemanticIndexingAfterAppActivation()
            }
        })
        observers.append(center.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.requestGridFocus() }
        })
    }

    /// Redonne le clavier à la grille. Sans effet tant que la liste des mots-clés
    /// est ouverte : le retour dans la fenêtre ou une décision par bouton ne doit
    /// pas reprendre le focus au champ de recherche pendant la saisie. L'ouverture
    /// et la fermeture de la liste, elles, le rendent à la grille.
    /// Même règle tant qu'une feuille de nom ou une confirmation de suppression est
    /// ouverte : la saisie du nom ne doit pas perdre son focus au profit de la grille.
    /// Slice 026 : et tant que le panneau « Filtres » est ouvert ou que le dialogue d'enregistrement est affiché.
    func requestGridFocus() {
        guard !isKeywordListOpen, !isFilterSearchFocused, collectionDraft == nil, pendingCollectionDeletion == nil,
              pendingMissingForgetID == nil, pendingLibraryWithdrawal == nil,
              !filterPanel.isOpen, !filterPanel.isShowingPrompt else { return }
        gridFocusToken &+= 1
    }

    // MARK: - Focus de l'inspecteur (specs/040, contracts/focus.md)

    /// Vrai pendant un geste de l'inspecteur fait au clavier ou par VoiceOver : la commande garde alors le focus.
    private(set) var keepsInspectorFocus = false
    /// Un clic de souris rend le clavier à la grille ; Espace, Retour ou VoiceOver laissent le focus sur la commande.
    /// Remplaçable par les tests, qui ne peuvent pas poser `NSApp.currentEvent`.
    var activationIsPointer: @MainActor () -> Bool = {
        switch NSApp.currentEvent?.type {
        case .leftMouseDown?, .leftMouseUp?, .rightMouseDown?, .rightMouseUp?, .otherMouseDown?, .otherMouseUp?:
            return true
        default:
            return false
        }
    }

    /// Enrobe l'action d'une commande de l'inspecteur (décision, gomme, étoile, menu, réglage).
    func performFromInspector(_ body: () -> Void) {
        let before = keepsInspectorFocus
        keepsInspectorFocus = !activationIsPointer()
        defer { keepsInspectorFocus = before }
        body()
    }

    /// Réglage de l'inspecteur : un clic de souris rend ensuite le clavier à la grille, une activation au clavier non.
    /// Les réglages rendent le clavier à la grille eux-mêmes, sauf pendant une activation au clavier.
    func performInspectorSetting(_ body: () -> Void) {
        performFromInspector(body)
    }

    /// Après un geste : la grille reprend le clavier, sauf si une activation au clavier ou par VoiceOver a laissé
    /// la commande en place. Si la photo a changé (avance automatique), la commande est recréée et la grille reprend.
    fileprivate func returnFocusAfterAction(selectionBefore: Int64?) {
        if keepsInspectorFocus, selectedPhotoID == selectionBefore { return }
        requestGridFocus()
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

    /// Note de Culling de la photo sélectionnée. Distincte de la note affichée.
    var selectedRating: PhotoRating? {
        selectedPhotoID.flatMap { ratings[$0] }
    }

    var selectedStarValue: PhotoRating? {
        guard let id = selectedPhotoID else { return nil }
        if case let .stars(value, _, _, _) = displayedNote(for: id) { return PhotoRating(value) }
        return nil
    }

    var selectedNoteCaption: String {
        guard let id = selectedPhotoID else { return DecisionRatingCopy.state(nil) }
        return NoteFilterText.caption(displayedNote(for: id))
    }

    var selectedClearHighlighted: Bool {
        guard let id = selectedPhotoID else { return false }
        if case .unrated(_, _, nil) = displayedNote(for: id) { return true }
        return false
    }

    var canReleaseSelectedNote: Bool {
        guard let id = selectedPhotoID else { return false }
        return ratings[id] != nil || ratingClears[id] != nil
    }

    var selectedPhotoWritingNow: Bool {
        guard let id = selectedPhotoID else { return false }
        return directQueue.active == id
    }

    var selectedPhotoWriteQueued: Bool {
        guard let id = selectedPhotoID else { return false }
        if case .write = directQueue.pending[id] { return true }
        return false
    }

    var noteCompactInput: NoteCompactInput {
        guard actionTargetPhotoIDs().count < 2 else {
            return NoteCompactInput(
                hasSelection: false, displayed: .unrated(provenance: .none, differs: false, review: nil),
                difference: nil, conflictText: nil, record: nil, detailCaption: "", readAgrees: true,
                externalSource: .file, extensionEcrivable: false, needsGrant: false, showsActivation: false,
                notesWriteEnabled: false, writingNow: false, queuedWrite: false, failure: nil,
                canWrite: false, canRestore: false, showManualWrite: false, showRestore: false, showGrant: false,
                resolveWriteEnabled: false, releaseEnabled: false, differenceSource: .file
            )
        }
        guard let id = selectedPhotoID else {
            return NoteCompactInput(
                hasSelection: false, displayed: .unrated(provenance: .none, differs: false, review: nil),
                difference: nil, conflictText: nil, record: nil, detailCaption: "", readAgrees: true,
                externalSource: .file, extensionEcrivable: false, needsGrant: false, showsActivation: false,
                notesWriteEnabled: false, writingNow: false, queuedWrite: false, failure: nil,
                canWrite: false, canRestore: false, showManualWrite: false, showRestore: false, showGrant: false,
                resolveWriteEnabled: false, releaseEnabled: false, differenceSource: .file
            )
        }
        let photo = selectedPhoto
        let ext = photo?.fileExtension.lowercased() ?? ""
        let ecrivable = RatingFileWrite.extensionEcrivable(ext)
        let external = fileRatings[id].map(ExternalRatingRules.external(from:)) ?? .none
        let difference = NotePanelPresentation.difference(
            displayed: displayedNote(for: id), external: external,
            conflict: ratingConflictText != nil, read: fileRatings[id]
        )
        let record = fileWrites[id]
        let readAgrees = NotePanelPresentation.readAgrees(record: record, external: external)
        let hasDiff = difference != nil
        return NoteCompactInput(
            hasSelection: true, displayed: displayedNote(for: id), difference: difference,
            conflictText: ratingConflictText, record: record, detailCaption: selectedFileWriteCaption,
            readAgrees: readAgrees, externalSource: external.source, extensionEcrivable: ecrivable,
            needsGrant: needsWriteGrant, showsActivation: showsNotesActivation,
            notesWriteEnabled: selectedLibrary?.notesWriteEnabled == true,
            writingNow: selectedPhotoWritingNow, queuedWrite: selectedPhotoWriteQueued,
            failure: record?.failureReason,
            canWrite: canWriteSelectedFile,
            canRestore: canRestoreSelectedFile,
            showManualWrite: NotePanelPresentation.showsManualWrite(
                canWrite: canWriteSelectedFile, kind: record?.kind, failure: record?.failureReason,
                hasDifference: hasDiff
            ),
            showRestore: canRestoreSelectedFile,
            showGrant: needsWriteGrant,
            resolveWriteEnabled: canWriteSelectedFile && selectedWriteWouldReplaceFile(),
            releaseEnabled: canReleaseSelectedNote,
            differenceSource: difference?.source ?? external.source,
            // Taille et date déjà en mémoire : aucune lecture de fichier à l'affichage.
            writtenFileFreshness: record.map {
                FileWriteCopy.freshness(
                    $0, photoSize: photo?.byteSize, photoMTime: photo?.modifiedAt.timeIntervalSince1970
                )
            } ?? .fresh
        )
    }

    var noteCompactPresentation: (status: NoteCompactStatusLine?, actions: [NoteMenuAction]) {
        NoteCompactPresentation.make(noteCompactInput)
    }

    var selectedFileWriteCaption: String {
        guard let id = selectedPhotoID, selectionCount < 2 else { return "" }
        let stars = ratings[id]?.value
        let clear = ratingClears[id] != nil
        let photo = selectedPhoto
        if let photo, let record = fileWrites[id], record.kind == .failed, let reason = record.failureReason {
            return FileWriteCopy.blocked(
                fileName: URL(fileURLWithPath: photo.relativePath).lastPathComponent,
                reason: reason, detail: writeDiagnostics[id]
            )
        }
        var text = FileWriteCopy.caption(
            fileWrites[id], localStars: stars, localClear: clear,
            photoSize: photo?.byteSize, photoMTime: photo?.modifiedAt.timeIntervalSince1970
        )
        if let photo {
            let ext = photo.fileExtension.lowercased()
            if !RatingFileWrite.extensionEcrivable(ext) {
                text += " " + FileWriteCopy.refusedFormat
            } else if selectedLibrary?.writeBookmark == nil,
                      fileWrites[id] == nil || fileWrites[id]?.kind == .pending {
                text += " " + FileWriteCopy.needGrant
            } else if selectedLibrary?.notesWriteEnabled != true,
                      fileWrites[id] == nil || fileWrites[id]?.kind == .pending {
                text += " " + FileWriteCopy.notesLater
            }
        }
        return text
    }

    var canWriteSelectedFile: Bool {
        guard !fileWriteInFlight else { return false }
        guard selectionCount < 2, let photo = selectedPhoto, let library = selectedLibrary else { return false }
        guard library.writeBookmark != nil, library.notesWriteEnabled == true else { return false }
        let ext = photo.fileExtension.lowercased()
        guard RatingFileWrite.extensionEcrivable(ext) else { return false }
        return valeurLocaleEcrite(for: photo.id) != nil
    }

    /// Faux quand cette valeur est déjà en cours, déjà en file, ou déjà vérifiée sur le fichier inchangé.
    func selectedWriteWouldReplaceFile() -> Bool {
        guard let photo = selectedPhoto, selectionCount < 2, let valeur = valeurLocaleEcrite(for: photo.id) else {
            return false
        }
        return writeWouldReplace(photo, valeur: valeur)
    }

    private func writeWouldReplace(_ photo: Photo, valeur: ValeurEcrite) -> Bool {
        if sameWriteAlreadyQueued(photo.id, valeur) { return false }
        guard let library = libraries.first(where: { $0.id == photo.libraryId }),
              let target = directTarget(for: photo, library: library)
        else { return true }
        if sameVerifiedUnchanged(photo.id, valeur: valeur, target: target) { return false }
        return !storedNoteMatchesCurrentFile(photo.id, valeur: valeur, target: target)
    }

    /// La note déjà lue sur ce fichier est la valeur demandée. Un changement de taille
    /// ou de date, à lui seul, ne justifie pas une écriture. Une lecture plus ancienne
    /// que le fichier actuel ne compte pas : elle n'a pas vu la modification.
    private func storedNoteMatchesCurrentFile(
        _ photoID: Int64, valeur: ValeurEcrite, target: DirectFileTarget
    ) -> Bool {
        guard let read = fileRatings[photoID], let readAt = read.readAt else { return false }
        let live = Double(target.mtimeNs) / 1_000_000_000
        guard readAt.timeIntervalSince1970 + 0.002 >= live else { return false }
        if ExternalRatingRules.sourcesContradict(read) || read.imageFailed || read.sidecarFailed { return false }
        switch (read.imageToken, valeur.etoiles) {
        case (.absent, nil), (.zero, nil):
            return true
        case let (.stars(count), stars?):
            return count == stars
        default:
            return false
        }
    }

    private func sameVerifiedUnchanged(_ photoID: Int64, valeur: ValeurEcrite, target: DirectFileTarget) -> Bool {
        guard let record = fileWrites[photoID], record.kind == .verified,
              let size = record.adoptedSize, let nanos = record.adoptedMTimeNs,
              size == target.size, nanos == target.mtimeNs
        else { return false }
        if valeur.etoiles == nil { return record.requestedClear || record.stars == nil }
        return record.stars == valeur.etoiles && !record.requestedClear
    }

    private func sameWriteAlreadyQueued(_ photoID: Int64, _ valeur: ValeurEcrite) -> Bool {
        if case let .write(_, queued, _) = directQueue.pending[photoID], queued == valeur { return true }
        return directValueInFlight[photoID] == valeur && directQueue.pending[photoID] == nil
    }

    var canRestoreSelectedFile: Bool {
        guard selectionCount < 2, let id = selectedPhotoID else { return false }
        if case .write = directQueue.pending[id] { return true }
        if directQueue.active == id { return true }
        guard let record = fileWrites[id] else { return false }
        return record.kind == .verified && record.backupName != nil && record.writtenSHA256 != nil
    }

    var needsWriteGrant: Bool {
        guard selectionCount < 2, let photo = selectedPhoto, let library = selectedLibrary else { return false }
        let ext = photo.fileExtension.lowercased()
        guard RatingFileWrite.extensionEcrivable(ext) else { return false }
        return library.writeBookmark == nil || writeGrantInvalid.contains(library.id)
    }

    /// Le signet d'écriture s'ouvre, et la personne n'a pas activé les notes.
    var showsNotesActivation: Bool {
        guard selectionCount < 2, let photo = selectedPhoto, let library = selectedLibrary else { return false }
        guard RatingFileWrite.extensionEcrivable(photo.fileExtension.lowercased()) else { return false }
        guard library.writeBookmark != nil, !writeGrantInvalid.contains(library.id) else { return false }
        return library.notesWriteEnabled != true
    }

    var notesWriteMenuTitle: String {
        guard let library = selectedLibrary else { return FileWriteCopy.activateMenu }
        return library.notesWriteEnabled == true ? FileWriteCopy.deactivateMenu : FileWriteCopy.activateMenu
    }

    var decisionsWriteMenuTitle: String {
        guard let library = selectedLibrary else { return FileWriteCopy.activateDecisionsMenu }
        return library.decisionsWriteEnabled == true
            ? FileWriteCopy.deactivateDecisionsMenu : FileWriteCopy.activateDecisionsMenu
    }

    func canReleaseGroupNote(ids: [Int64]) -> Bool {
        ids.contains { ratings[$0] != nil || ratingClears[$0] != nil }
    }

    var displayedRatingKeys: [Int64: Int] {
        Dictionary(uniqueKeysWithValues: photos.map { ($0.id, displayedRatingKey($0.id)) })
    }

    var noteFilterCounts: (unrated: Int, atLeast: [Int: Int], review: Int) {
        NoteFilterCounts.tally(photos.map { displayedNote(for: $0.id) })
    }

    func displayedNote(for photoID: Int64) -> DisplayedNote {
        let external = fileRatings[photoID].map(ExternalRatingRules.external(from:)) ?? .none
        return ExternalRatingRules.display(
            stars: ratings[photoID], clearIdentity: ratingClears[photoID], external: external
        )
    }

    func displayedRatingKey(_ photoID: Int64) -> Int {
        let note = displayedNote(for: photoID)
        if note.reviewKind != nil { return -1 }
        return note.starValue ?? 0
    }

    /// Mots-clés de la photo sélectionnée. Jamais ceux d'une sélection
    /// précédente : tant que le catalogue n'a pas répondu pour CETTE photo, la
    /// réponse est « pas encore lus », quelle que soit la lenteur de la lecture.
    var selectedKeywordInfo: PhotoKeywordInfo {
        guard let selectedPhotoID, keywordInfoPhotoID == selectedPhotoID else { return .pending }
        return keywordInfo
    }

    /// Personnes de la photo sélectionnée. Jamais celles d'une sélection précédente : tant que le
    /// catalogue n'a pas répondu pour CETTE photo, la réponse est « pas encore lues ».
    var selectedPeopleInfo: PhotoPeopleInfo {
        guard let selectedPhotoID, peopleInfoPhotoID == selectedPhotoID else { return .pending }
        return peopleInfo
    }

    private func selectionChangedForKeywords() {
        keywordSubscription = nil
        keywordInfo = .pending
        keywordInfoPhotoID = nil
        peopleInfoSubscription = nil
        peopleInfo = .pending
        peopleInfoPhotoID = nil
        if let catalog, let id = selectedPhotoID {
            peopleInfoSubscription = catalog.observePeopleInfo(forPhoto: id) { [weak self] info in
                guard let self, self.selectedPhotoID == id else { return }
                self.peopleInfo = info
                self.peopleInfoPhotoID = id
            }
        }
        guard let catalog, let id = selectedPhotoID else { return }
        keywordSubscription = catalog.observeKeywordInfo(forPhoto: id) { [weak self] info in
            guard let self, self.selectedPhotoID == id else { return }
            self.keywordInfo = info
            self.keywordInfoPhotoID = id
        }
    }

    @Published var keywordPickerOpen = false
    @Published var keywordPickerQuery = ""
    @Published var keywordNotice: String?
    private var keywordTargetIDs: [Int64] = []
    private var keywordTargetLibrary: Int64?
    private var keywordWritesInFlight: Set<String> = []

    func toggleKeywordPicker() {
        if keywordPickerOpen {
            closeKeywordPicker()
            return
        }
        let ids = actionTargetPhotoIDs()
        guard !ids.isEmpty, let library = selectedLibraryID else { return }
        keywordTargetIDs = ids
        keywordTargetLibrary = library
        keywordPickerQuery = ""
        keywordNotice = nil
        keywordPickerOpen = true
    }

    func closeKeywordPicker() {
        keywordPickerOpen = false
        keywordPickerQuery = ""
        keywordTargetIDs = []
        keywordTargetLibrary = nil
    }

    func keywordPickerChoices() -> [LibraryKeyword] {
        guard let catalog, let library = keywordTargetLibrary else { return [] }
        let all = (try? catalog.keywords(inLibrary: library)) ?? []
        return KeywordListSearch.filter(all, by: keywordPickerQuery)
    }

    func keywordTargetCoverages() -> [String: KeywordCoverage] {
        Dictionary(uniqueKeysWithValues: sectionPresences().map { ($0.pathKey, $0.coverage) })
    }

    func sectionKeywords() -> [PhotoKeyword] {
        let ids = keywordPickerOpen ? keywordTargetIDs : actionTargetPhotoIDs()
        guard let catalog, !ids.isEmpty else { return selectedKeywordInfo.keywords }
        if ids.count < 2 { return selectedKeywordInfo.keywords }
        var byKey: [String: PhotoKeyword] = [:]
        for id in ids {
            for keyword in ((try? catalog.keywordInfo(forPhoto: id)) ?? .pending).keywords {
                if var existing = byKey[keyword.pathKey] {
                    existing.writeRelation = SuiviRelation.plusGrave(existing.writeRelation, keyword.writeRelation)
                    if keyword.addedInCulling { existing.addedInCulling = true }
                    byKey[keyword.pathKey] = existing
                } else {
                    byKey[keyword.pathKey] = keyword
                }
            }
        }
        return byKey.values.sorted { $0.pathKey < $1.pathKey }
    }

    func sectionPresences() -> [PresenceMotCle] {
        let ids = keywordPickerOpen ? keywordTargetIDs : actionTargetPhotoIDs()
        guard let catalog, !ids.isEmpty else { return [] }
        let infos = ids.map { (try? catalog.keywordInfo(forPhoto: $0)) ?? .pending }
        let pending = infos.contains { $0.state == .pending || $0.state == .unread }
        return KeywordSelectionRules.presences(
            keywordsByPhoto: infos.map(\.keywords), pendingBlocksCommon: pending && ids.count > 1
        )
    }

    func addKnownKeyword(pathKey: String, displayPath: String, components: [String], askWrite: Bool = true) {
        guard let catalog, let library = keywordTargetLibrary else { return }
        let ids = keywordTargetIDs
        do {
            let outcome = try catalog.associateKeyword(
                pathKey: pathKey, displayPath: displayPath, photoIDs: ids, libraryID: library
            )
            keywordNotice = outcome.missing.isEmpty ? nil : AppShellText.keywordTargetMissing
            if askWrite { considerKeywordWrite(libraryID: library, photoIDs: outcome.associated, components: components, pathKey: pathKey) }
        } catch {
            keywordNotice = AppShellText.keywordAssociationNotSaved
        }
    }

    func createKeyword(from raw: String, askWrite: Bool = true) {
        guard let catalog, let library = keywordTargetLibrary else { return }
        do {
            let outcome = try catalog.createAndAssociateKeyword(rawName: raw, photoIDs: keywordTargetIDs, libraryID: library)
            let components = outcome.displayPath.components(separatedBy: KeywordNormalization.componentSeparator)
            keywordNotice = outcome.missing.isEmpty ? nil : AppShellText.keywordTargetMissing
            if askWrite {
                considerKeywordWrite(libraryID: library, photoIDs: outcome.associated, components: components, pathKey: outcome.pathKey)
            }
        } catch KeywordAssociationError.emptyName {
            keywordNotice = nil
        } catch {
            keywordNotice = AppShellText.keywordAssociationNotSaved
        }
    }

    private func considerKeywordWrite(libraryID: Int64, photoIDs: [Int64], components: [String], pathKey: String) {
        guard let catalog, let library = libraries.first(where: { $0.id == libraryID }) else { return }
        switch library.keywordsWriteEnabled {
        case .some(false):
            return
        case .some(true):
            Task { await self.scheduleKeywordFileWrite(library: library, photoIDs: photoIDs, components: components, pathKey: pathKey) }
        case nil:
            var current = libraries.first(where: { $0.id == libraryID }) ?? library
            if current.writeBookmark == nil || writeGrantInvalid.contains(current.id) {
                if writeGrantDeclined.contains(current.id) {
                    keywordNotice = AppShellText.keywordSavedWriteNotAllowed
                    return
                }
                guard claimWriteBookmark(for: current) else {
                    keywordNotice = AppShellText.keywordSavedWriteNotAllowed
                    return
                }
                guard let refreshed = libraries.first(where: { $0.id == libraryID }) else { return }
                current = refreshed
            }
            if chooseKeywordsActivation(current.name) {
                try? catalog.setKeywordsWriteEnabled(true, forLibrary: libraryID)
                if let updated = try? catalog.library(id: libraryID) {
                    libraries = libraries.map { $0.id == libraryID ? updated : $0 }
                }
                Task { await self.resumePendingKeywordWrites(libraryID: libraryID) }
            } else {
                try? catalog.setKeywordsWriteEnabled(false, forLibrary: libraryID)
                if let updated = try? catalog.library(id: libraryID) {
                    libraries = libraries.map { $0.id == libraryID ? updated : $0 }
                }
                keywordNotice = AppShellText.keywordSavedWriteNotEnabled
            }
        }
    }

    private func scheduleKeywordFileWrite(library: Bibliotheque, photoIDs: [Int64], components: [String], pathKey: String) async {
        guard let catalog else { return }
        let addition = KeywordXMP.Addition(components: components)
        let backup = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-keyword-write-\(UUID().uuidString)", isDirectory: true)
        var verified = 0
        var pending = 0
        var failed = 0
        for id in photoIDs {
            let token = "\(id)\u{001F}\(pathKey)"
            guard keywordWritesInFlight.insert(token).inserted else { continue }
            defer { keywordWritesInFlight.remove(token) }
            guard libraries.first(where: { $0.id == library.id })?.keywordsWriteEnabled == true else {
                pending += 1
                continue
            }
            guard let photo = photos.first(where: { $0.id == id }), photo.state == .present else {
                try? catalog.setKeywordRelation(
                    pathKey: pathKey, photoID: id, relation: .failed,
                    failureReason: KeywordWriteFailureKind.access.storageCode
                )
                failed += 1
                continue
            }
            let root = sessions[library.id]?.url ?? URL(fileURLWithPath: library.lastPath)
            let url = root.appendingPathComponent(photo.relativePath)
            let agreed = (try? catalog.keywordFileAgreement(forPhoto: id)) ?? (pathKeys: [], writtenKeys: [])
            let locals = (try? catalog.keywordAssociations(forPhoto: id)) ?? []
            let inputs = locals.map {
                KeywordSyncInput(pathKey: $0.pathKey, relation: SuiviRelation(rawValue: $0.relation) ?? .local)
            }
            let current = Set((try? catalog.assignedFileKeywordKeys(forPhoto: id)) ?? [])
            let plan = KeywordWriteReconcile.plan(
                locals: inputs, current: current,
                agreed: Set(agreed.pathKeys), written: Set(agreed.writtenKeys)
            )
            if plan.conflicts.contains(pathKey) {
                try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .conflict, failureReason: nil)
                failed += 1
                continue
            }
            if plan.leftRemoved.contains(pathKey) {
                try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .local, failureReason: nil)
                pending += 1
                continue
            }
            if !plan.write.contains(pathKey) {
                if plan.alreadyPresent.contains(pathKey) {
                    try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .verified, failureReason: nil)
                    verified += 1
                }
                continue
            }
            let before = (try? catalog.rawKeywordValues(forPhoto: id)) ?? []
            let outcome = await Task.detached {
                await FileActivitySerializer.shared.run {
                    KeywordFileWrite.ecrire(
                        au: url, additions: [addition], dejaPresents: before, dossier: backup
                    )
                }
            }.value
            if outcome.verified {
                try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .verified, failureReason: nil)
                let keys = Array(current.union([pathKey]))
                let written = agreed.writtenKeys + [pathKey]
                try? catalog.setKeywordFileAgreement(photoID: id, pathKeys: keys, writtenKeys: Array(Set(written)))
                verified += 1
            } else if outcome.unchanged {
                try? catalog.setKeywordRelation(
                    pathKey: pathKey, photoID: id, relation: .failed,
                    failureReason: outcome.failureKind?.storageCode
                        ?? KeywordWriteFailureKind.formatRefused.storageCode
                )
                failed += 1
            } else {
                try? catalog.setKeywordRelation(
                    pathKey: pathKey, photoID: id, relation: .failed,
                    failureReason: outcome.failureKind?.storageCode
                        ?? KeywordWriteFailureKind.verificationFailed.storageCode
                )
                failed += 1
            }
        }
        if verified + pending + failed > 0 {
            keywordNotice = AppShellText.keywordWriteStatus(verified: verified, pending: pending, failed: failed)
        }
    }

    /// Reprend les associations encore locales de cette bibliothèque. L'activation ne se limite pas au dernier ajout.
    private func resumePendingKeywordWrites(libraryID: Int64) async {
        guard let catalog, let library = libraries.first(where: { $0.id == libraryID }),
              library.keywordsWriteEnabled == true else { return }
        let waiting = (try? catalog.keywordsAwaitingFileWrite(inLibrary: libraryID)) ?? []
        var groups: [String: (components: [String], ids: [Int64])] = [:]
        for row in waiting {
            let components = row.displayPath
                .components(separatedBy: KeywordNormalization.componentSeparator)
                .filter { !KeywordNormalization.clean($0).isEmpty }
            if groups[row.pathKey] == nil {
                groups[row.pathKey] = (components.isEmpty ? [row.displayPath] : components, [])
            }
            groups[row.pathKey]?.ids.append(row.photoID)
        }
        for (pathKey, group) in groups.sorted(by: { $0.key < $1.key }) {
            await scheduleKeywordFileWrite(
                library: library, photoIDs: group.ids, components: group.components, pathKey: pathKey
            )
        }
    }

    /// Ferme le message d'erreur de lecture des mots-clés.
    func dismissKeywordError() {
        keywordError = nil
        requestGridFocus()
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
        startSemanticSystemConditionMonitoring()
        if let support = try? Catalog.defaultDirectory().deletingLastPathComponent() {
            configureSemanticModelStoreIfNeeded(applicationSupport: support)
        }
        let resolvesEmbeddedIntegrity = !semanticServices.configuration.activeVectorSpace.isSimulated
            && contentSearchModelNeedsFullEmbeddedVerification()
        if semanticServices.configuration.activeVectorSpace.isSimulated {
            applyContentSearchModelAvailability(.ready)
            installContentSearchController()
        } else if resolvesEmbeddedIntegrity {
            applyContentSearchModelAvailability(.verifying)
        } else {
            refreshContentSearchModelAvailability()
            if contentSearchModelAvailability != .ready {
                reinstallRefusedContentSearchController()
            }
        }
        librarySubscription = catalog.observeLibraries { [weak self] in self?.libraries = $0 }
        countSubscription = catalog.observePhotoCounts { [weak self] in self?.photoCounts = $0 }
        let known = (try? catalog.libraries()) ?? []
        libraries = known
        return Task {
            if resolvesEmbeddedIntegrity {
                await resolveContentSearchModelForLaunch()
            }
            let restored = await LaunchRestore.restore(libraries: known, access: access)
            sessions = restored
            isRestoring = false
            let listed = (try? catalog.libraries()) ?? known
            if let library = Self.libraryToOpen(among: listed, rememberedID: rememberedLibraryID()) {
                select(libraryID: library.id)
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
            if let listed = try? catalog?.libraries() { libraries = listed }
            select(libraryID: added.0.id, restart: true)
        } catch CatalogError.withdrawnOnDifferentVolume {
            notice = LibraryText.volumeRefusal
        } catch {
            notice = AppShellText.folderAddFailed(cause: error.localizedDescription)
        }
    }

    // MARK: - Sélection d'une bibliothèque

    /// Affiche une bibliothèque. L'ancienne découverte et ses vignettes
    /// s'arrêtent ; la nouvelle démarre si le dossier est lisible.
    func select(libraryID: Int64, restart: Bool = false, retryUnreadable: Bool = false) {
        guard let catalog else { return }
        if libraryID == selectedLibraryID, !restart { return }
        displayedCheckToken &+= 1
        if libraryID != selectedLibraryID {
            // Le filtre ne vaut que pour la bibliothèque affichée : jamais conservé
            // pour une autre, ni au retour. Une relance de la même bibliothèque le garde.
            resetKeywordFilterState()
            expandedYears = []
            isPeriodTreeCollapsed = false
            keywordFreshness = .current
            relocationNotice = nil
            relocationOverview = .empty
            isRelocationSheetPresented = false
            relocationUndoRefusal = nil
            pendingRelocationUndoID = nil
            relocationProposals = []
            relocationProposalTotal = 0
            relocationProposedIDs = []
            relocationDraft = nil
            relocationSearch = nil
            resetRelocationPaging()
        }
        relocationProposalTask?.cancel()
        relocationSubscription = nil
        semanticIndexingWillChangeDisplayedLibrary()
        contentSearchWillChangeLibrary()
        scope?.cancelAll()
        scope = nil
        activeRun = nil
        refreshReport = nil
        discovery = .idle
        keywordIndexing = .idle
        pickSync = .idle
        pickNotice = nil
        pickAttention = PickAttention()
        pickAttentionSubscription = nil
        pickJobs.removeAll()
        pickWrittenIdentity.removeAll()
        keywordError = nil
        photoSubscription = nil
        decisionSubscription = nil
        ratingSubscription = nil
        ratingClearSubscription = nil
        fileRatingSubscription = nil
        ratingSyncSubscription = nil
        fileWriteSubscription = nil
        technicalSubscription = nil
        if libraryID != selectedLibraryID { abandonTechnicalReading() }
        decisionError = nil
        if libraryID != selectedLibraryID {
            pendingViewChange = true
            groupResult = nil
            expireGroupUndo()
        }
        limitsSubscription = nil
        peopleSubscription = nil
        peopleLimitsSubscription = nil
        // Slice 010 : la marque ne survit pas à ce qu'elle désigne (bibliothèque affichée ou relancée).
        compareMark = nil
        selectedPhotoID = nil
        photos = []
        periodIndex = .empty
        displayedPhotos = []
        clearBrowseSession()
        photosLoaded = false
        decisions = [:]
        ratings = [:]
        ratingClears = [:]
        fileRatings = [:]
        ratingSync = [:]
        fileWrites = [:]
        technicalReadings = [:]
        selectedLibraryID = libraryID
        rememberDisplayedLibrary(libraryID)
        requestGridFocus()
        photoSubscription = catalog.observePhotos(inLibrary: libraryID) { [weak self] photos in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.photos = photos
            self.rebuildPeriodIndex()
            self.photosLoaded = true
            // Recalcule la grille et vide la sélection si sa photo n'y est plus.
            self.recomputeDisplayedPhotos()
        }
        limitsSubscription = catalog.observeKeywordReadLimits(inLibrary: libraryID) { [weak self] limits in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.keywordReadLimits = limits
        }
        // Personnes de CETTE bibliothèque (slice 006) : liste, nombres et limites de lecture.
        peopleSubscription = catalog.observePeople(inLibrary: libraryID) { [weak self] people in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.people = people
            // La vue ouverte garde l'orthographe la plus fréquente ; une personne disparue garde la sienne.
            if let active = self.activePerson, let current = people.first(where: { $0.nameKey == active.nameKey }),
               current.displayName != active.displayName {
                self.activePerson?.displayName = current.displayName
            }
        }
        peopleLimitsSubscription = catalog.observePeopleReadLimits(inLibrary: libraryID) { [weak self] limits in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.peopleReadLimits = limits
        }
        // Collections intelligentes de CETTE bibliothèque : une seule observation pour la liste
        // et les nombres. Une relance de la même bibliothèque la recrée sans vider la liste.
        collectionSubscription = catalog.observeCollections(inLibrary: libraryID) { [weak self] summaries in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.collections = summaries
        }
        // Collections manuelles de CETTE bibliothèque : liste, nombres et introuvables en une observation.
        manualCollectionSubscription = catalog.observeManualCollections(inLibrary: libraryID) { [weak self] summaries in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.manualCollections = summaries
            // Collection active supprimée ailleurs : on ne reste pas sur une portée sans collection.
            if self.memberPhotoIDs != nil, let id = self.activeCollectionID,
               !summaries.contains(where: { $0.id == id }) {
                self.leaveActiveScope()
            }
        }
        // Les décisions se lisent sur les photos de la bibliothèque, quel que
        // soit son état : une bibliothèque absente garde ses décisions lisibles.
        decisionSubscription = catalog.observeDecisions(inLibrary: libraryID) { [weak self] decisions in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.decisions = decisions
            // Slice 024 : un filtre de décision change ce que la grille montre. Sans lui, rien à recalculer.
            if self.displayDependsOnDecisions { self.recomputeDisplayedPhotos() }
            self.refreshPickNotice()
        }
        pickAttentionSubscription = catalog.observePickAttention(inLibrary: libraryID) { [weak self] attention in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.pickAttention = attention
        }
        ratingSubscription = catalog.observeRatings(inLibrary: libraryID) { [weak self] ratings in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.ratings = ratings
            self.noteSourcesChanged()
            self.settleAgreedNotes()
        }
        ratingClearSubscription = catalog.observeRatingClears(inLibrary: libraryID) { [weak self] clears in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.ratingClears = clears
            self.noteSourcesChanged()
            self.settleAgreedNotes()
        }
        fileRatingSubscription = catalog.observeFileRatings(inLibrary: libraryID) { [weak self] ratings in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.fileRatings = ratings
            self.noteSourcesChanged()
            self.settleAgreedNotes()
        }
        ratingSyncSubscription = catalog.observeRatingSync(inLibrary: libraryID) { [weak self] rows in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.ratingSync = rows
            self.settleAgreedNotes()
        }
        fileWriteSubscription = catalog.observeFileWrites(inLibrary: libraryID) { [weak self] writes in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.fileWrites = writes
            self.publishMemberWriteReport()
        }
        technicalSubscription = catalog.observeTechnicalReadings(inLibrary: libraryID) { [weak self] readings in
            guard let self, self.selectedLibraryID == libraryID else { return }
            self.technicalReadings = readings
        }
        // Historique des rapprochements et photos mises à part de CETTE bibliothèque (slice 008).
        startRelocationSubscription(libraryID: libraryID)
        refreshAccessAndDiscover(libraryID: libraryID, retryUnreadable: retryUnreadable, kind: .opening)
        scheduleSemanticAutoStartIfNeeded()
    }

    // MARK: - Actualisation

    /// Une actualisation est possible : une bibliothèque est affichée et aucune
    /// découverte ni lecture n'est en cours.
    var canRefresh: Bool {
        catalog != nil && fatalError == nil && selectedLibraryID != nil && activeRun == nil
    }

    /// « Actualiser » (⌘R) : relance la découverte et la lecture de la bibliothèque
    /// affichée **sans** vider les photos, la sélection ni le filtre. Les fichiers
    /// inchangés ne sont pas relus ; ceux dont la lecture avait échoué sont retentés.
    /// Une demande pendant une découverte ou une lecture en cours est ignorée : il n'y
    /// a jamais deux tâches de lecture pour une bibliothèque affichée.
    func refresh() {
        guard canRefresh, let libraryID = selectedLibraryID else { return }
        keywordError = nil
        scope?.cancelAll()
        refreshAccessAndDiscover(libraryID: libraryID, retryUnreadable: true, kind: .refresh)
        requestGridFocus()
    }

    /// Ferme le bilan de la dernière actualisation.
    func dismissRefreshReport() {
        refreshReport = nil
        requestGridFocus()
    }

    // MARK: - Rapprochements (slice 008)

    func showRelocations() {
        relocationUndoRefusal = nil
        pendingRelocationUndoID = nil
        relocationDraft = nil
        relocationSearch = nil
        isRelocationSheetPresented = true
        resetRelocationPaging()
        adjustRelocationSubscriptionIfNeeded()
        refreshRelocationProposals()
    }

    /// L'aperçu est observé avec les tailles de page **courantes** : les photos mises à part sans proposition
    /// sont chargées en plus de celles qui en ont une, pour qu'une page entière en reste visible.
    private var relocationSetAsideFetchLimit: Int { relocationShownOthers + relocationProposedIDs.count }

    private func startRelocationSubscription(libraryID: Int64) {
        guard let catalog else { return }
        relocationSubscribedLimits = [relocationShownEntries, relocationSetAsideFetchLimit]
        relocationSubscription = catalog.observeRelocationOverview(
            inLibrary: libraryID, entryLimit: relocationShownEntries, setAsideLimit: relocationSetAsideFetchLimit
        ) { [weak self] overview in
            guard let self, self.selectedLibraryID == libraryID else { return }
            let changed = overview.setAside != self.relocationOverview.setAside
            self.relocationOverview = overview
            if changed { self.refreshRelocationProposals() }
        }
    }

    private func adjustRelocationSubscriptionIfNeeded() {
        guard let libraryID = selectedLibraryID, relocationSubscription != nil else { return }
        if [relocationShownEntries, relocationSetAsideFetchLimit] != relocationSubscribedLimits {
            startRelocationSubscription(libraryID: libraryID)
        }
    }

    private func resetRelocationPaging() {
        relocationShownEntries = relocationPageSizes.entries
        relocationShownOthers = relocationPageSizes.setAside
        relocationShownProposals = relocationPageSizes.proposalGroups
        relocationCandidateLimits = [:]
    }

    /// Les photos mises à part qui n'ont **aucun** candidat, parmi celles chargées.
    var relocationOthers: [SetAsideEntry] {
        relocationOverview.setAside.filter { !relocationProposedIDs.contains($0.id) }
    }

    /// Total exact de celles qui n'ont aucun candidat.
    var relocationOthersTotal: Int { max(0, relocationOverview.setAsideTotal - relocationProposedIDs.count) }

    /// « Afficher davantage » : chaque geste charge la page suivante de **sa** liste ; rien n'est écrit.
    func showMoreRelocationEntries() {
        guard relocationOverview.hasMoreEntries else { return }
        relocationShownEntries += relocationPageSizes.entries
        adjustRelocationSubscriptionIfNeeded()
    }

    func showMoreRelocationSetAside() {
        guard relocationOthers.count < relocationOthersTotal else { return }
        relocationShownOthers += relocationPageSizes.setAside
        adjustRelocationSubscriptionIfNeeded()
    }

    func showMoreRelocationProposals() {
        guard relocationProposals.count < relocationProposalTotal else { return }
        relocationShownProposals += relocationPageSizes.proposalGroups
        refreshRelocationProposals()
    }

    func showMoreRelocationCandidates(departureID: Int64) {
        relocationCandidateLimits[departureID] = (relocationCandidateLimits[departureID] ?? relocationPageSizes.candidates)
            + relocationPageSizes.candidates
        refreshRelocationProposals()
    }

    func closeRelocations() {
        isRelocationSheetPresented = false
        pendingRelocationUndoID = nil
        relocationUndoRefusal = nil
        relocationDraft = nil
        relocationSearch = nil
        requestGridFocus()
    }

    // MARK: Propositions (livraison 2)

    /// Recalcule les propositions hors du thread d'interface. Lecture seule : rien n'est écrit, rien n'est appliqué.
    func refreshRelocationProposals() {
        guard let catalog, let libraryID = selectedLibraryID else { return }
        relocationProposalTask?.cancel()
        let groupLimit = relocationShownProposals
        let candidateLimits = relocationCandidateLimits
        let defaultCandidates = relocationPageSizes.candidates
        relocationProposalTask = Task { [weak self] in
            let page = await Task.detached(priority: .utility) {
                (try? catalog.relocationProposalPage(
                    inLibrary: libraryID, groupLimit: groupLimit, candidateLimits: candidateLimits,
                    defaultCandidateLimit: defaultCandidates
                )) ?? .empty
            }.value
            guard let self, !Task.isCancelled, self.selectedLibraryID == libraryID else { return }
            if self.relocationProposals != page.groups { self.relocationProposals = page.groups }
            if self.relocationProposalTotal != page.total { self.relocationProposalTotal = page.total }
            if self.relocationProposedIDs != page.proposedDepartureIDs { self.relocationProposedIDs = page.proposedDepartureIDs }
            self.adjustRelocationSubscriptionIfNeeded()
        }
    }

    /// « Examiner » : ouvre l'écran de confirmation, avec ce qui serait fait. **Rien n'est écrit.** Aucun choix
    /// n'est préselectionné.
    func beginRelocationAttach(departureID: Int64, candidatePhotoID: Int64) {
        guard let catalog else { return }
        relocationUndoRefusal = nil
        relocationSearch = nil
        do {
            guard let preview = try catalog.relocationAttachPreview(departureID: departureID, candidatePhotoID: candidatePhotoID)
            else {
                relocationDraft = nil
                notice = RelocationText.attachUnavailable
                refreshRelocationProposals()
                return
            }
            relocationDraft = RelocationDraft(preview: preview, choice: nil, refusal: nil)
        } catch {
            notice = AppShellText.relocationPrepareFailed(cause: error.localizedDescription)
        }
    }

    func chooseRelocationDecision(_ choice: RelocationDecisionChoice) {
        guard var draft = relocationDraft, draft.preview.needsDecisionChoice else { return }
        draft.choice = choice
        draft.refusal = nil
        relocationDraft = draft
    }

    func chooseRelocationRating(_ choice: RelocationRatingChoice) {
        guard var draft = relocationDraft, draft.preview.needsRatingChoice else { return }
        draft.ratingChoice = choice
        draft.refusal = nil
        relocationDraft = draft
    }

    func cancelRelocationDraft() { relocationDraft = nil }

    /// Confirme **à la demande de l'utilisateur** : les données affichées sont revérifiées dans la transaction.
    func confirmRelocationDraft() {
        guard canRefresh, let draft = relocationDraft, draft.canConfirm, let catalog else { return }
        do {
            switch try catalog.confirmRelocation(
                departureID: draft.preview.departureID, candidatePhotoID: draft.preview.candidate.photoID,
                keeping: draft.choice, keepingRating: draft.ratingChoice, expecting: draft.preview.fingerprint
            ) {
            case .applied:
                relocationDraft = nil
                relocationUndoRefusal = nil
                refreshRelocationProposals()
            case let .refused(refusal):
                var updated = draft
                updated.refusal = refusal
                if refusal == .changedSinceShown,
                   let fresh = try catalog.relocationAttachPreview(
                       departureID: draft.preview.departureID, candidatePhotoID: draft.preview.candidate.photoID
                   ) {
                    // Ce qui était affiché n'est plus vrai : on relit, le choix est à refaire.
                    updated = RelocationDraft(preview: fresh, choice: nil, refusal: refusal)
                }
                relocationDraft = updated
            }
        } catch {
            notice = AppShellText.relocationFailed(cause: error.localizedDescription)
        }
    }

    /// « Ce n'est pas la même » : le refus est mémorisé pour ce fichier tel qu'il est.
    func refuseRelocationProposal(departureID: Int64, candidatePhotoID: Int64) {
        guard canRefresh, let catalog else { return }
        do {
            try catalog.refuseRelocationProposal(departureID: departureID, candidatePhotoID: candidatePhotoID)
            refreshRelocationProposals()
        } catch {
            notice = AppShellText.relocationRefusalSaveFailed(cause: error.localizedDescription)
        }
    }

    // MARK: Rattachement à la main

    func beginRelocationSearch(departureID: Int64) {
        relocationDraft = nil
        let path = relocationOverview.setAside.first { $0.id == departureID }?.path
            ?? relocationProposals.first { $0.departure.id == departureID }?.departure.path
        relocationSearch = RelocationSearch(
            departureID: departureID, query: "", results: [], limit: relocationPageSizes.search, departurePath: path
        )
    }

    /// Une nouvelle requête repart de la première page.
    func updateRelocationSearch(_ query: String) {
        guard var search = relocationSearch else { return }
        search.query = query
        search.limit = relocationPageSizes.search
        relocationSearch = loadedSearch(search)
    }

    /// « Afficher davantage » dans la recherche : la page suivante de la **même** requête.
    func showMoreRelocationSearchResults() {
        guard var search = relocationSearch, search.results.count < search.total else { return }
        search.limit += relocationPageSizes.search
        relocationSearch = loadedSearch(search)
    }

    private func loadedSearch(_ search: RelocationSearch) -> RelocationSearch {
        guard let catalog, let libraryID = selectedLibraryID else { return search }
        var loaded = search
        let page = (try? catalog.relocationAttachSearch(inLibrary: libraryID, matching: search.query, limit: search.limit))
            ?? RelocationSearchPage(results: [], total: 0)
        loaded.results = page.results
        loaded.total = page.total
        return loaded
    }

    func cancelRelocationSearch() { relocationSearch = nil }

    func dismissRelocationNotice() {
        relocationNotice = nil
        requestGridFocus()
    }

    /// Demande à défaire un rapprochement : une confirmation s'ouvre, rien n'est écrit encore.
    func requestUndoRelocation(_ id: Int64) {
        relocationUndoRefusal = nil
        pendingRelocationUndoID = id
    }

    func cancelUndoRelocation() { pendingRelocationUndoID = nil }

    /// Défait le rapprochement : aucun fichier n'est touché ; refusé et expliqué si une décision ou une
    /// appartenance a changé depuis.
    func confirmUndoRelocation() {
        guard let id = pendingRelocationUndoID, let catalog else { return }
        pendingRelocationUndoID = nil
        do {
            switch try catalog.undoRelocation(id: id) {
            case .undone: relocationUndoRefusal = nil
            case let .refused(reason): relocationUndoRefusal = reason
            }
        } catch {
            notice = AppShellText.relocationUndoFailed(cause: error.localizedDescription)
        }
    }

    /// « Utiliser ce volume » : l'identité du volume enregistrée est remplacée **par ce geste seulement**,
    /// puis la bibliothèque est actualisée.
    func useCurrentVolume() {
        guard canRefresh, case let .skipped(.volumeChanged(current)) = relocationNotice,
              let libraryID = selectedLibraryID, let catalog else { return }
        do {
            try catalog.updateVolumeUUID(current, forLibrary: libraryID)
        } catch {
            notice = AppShellText.volumeIdentityUpdateFailed(cause: error.localizedDescription)
            return
        }
        relocationNotice = nil
        refresh()
    }

    /// « Retirer quand même » : une bibliothèque réellement vidée. La découverte est refaite en entier, sans
    /// l'heuristique du dossier suspect ; les autres contrôles restent appliqués.
    func removeAnywayAfterSuspectFolder() {
        guard canRefresh, case .skipped(.suspectFolder) = relocationNotice else { return }
        relocationNotice = nil
        bypassSuspectGuardOnce = true
        refresh()
    }

    // MARK: - Filtre par mot-clé

    /// Recalcule la grille affichée. Si la photo sélectionnée n'y est plus, la
    /// sélection est vidée : elle ne passe jamais d'elle-même à une autre photo.
    /// Un couple n'est une entrée que si ses deux membres sont dans ce résultat.
    func recomputeDisplayedPhotos() {
        let scoped: [Photo]
        switch currentScope {
        case .library:
            scoped = photos
        case let .keyword(_, ids, _):
            scoped = photos.filter { ids.contains($0.id) }
        case let .manualCollection(_, members):
            scoped = photos.filter { members.contains($0.id) }
        case let .person(_, ids):
            scoped = photos.filter { ids.contains($0.id) }
        case let .period(selection):
            scoped = periodIndex.photos(in: selection, of: photos)
        case let .note(choice):
            scoped = photos.filter { choice.matches(displayedNote(for: $0.id)) }
        case let .rule(_, criteria, keywordIDs):
            scoped = photos.filter { matches(criteria, $0, keywordIDs: keywordIDs) }
        }
        // Slice 024 : les filtres de la barre s'appliquent **dans** la vue, par ET.
        let filtered = filters.isEmpty ? scoped : scoped.filter { matches(filters, $0, keywordIDs: filterKeywordIDs) }
        resultFileCount = filtered.count
        reloadCapturePairs()
        let ordered = sortDirection == .descending ? Array(filtered.reversed()) : filtered
        let previousEntries = browseEntries
        let entries = BrowsePublication.entries(orderedPhotos: ordered, pairs: capturePairs)
        var publishedEntries = entries
        var publishedPhotos: [Photo] = []
        let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        publishedPhotos = entries.compactMap { byID[$0.identity] }
        applyContentSearchRankingIfNeeded(
            entries: entries, displayed: &publishedPhotos, result: &publishedEntries
        )
        applySimilarPhotoRankingIfNeeded(
            entries: entries, displayed: &publishedPhotos, result: &publishedEntries
        )
        browseEntries = publishedEntries
        displayedPhotos = publishedPhotos
        let ids = displayedPhotos.map(\.id)
        let next = publishedSelection(previous: previousEntries, entries: entries, displayed: ids)
        pendingViewChange = false
        applySelection(next)
        syncComparisonAfterGridChange()
        if filterSearchMode == .content, !isContentSearchActive {
            refreshContentSearchPanelPresentation()
        }
    }

    private func publishedSelection(
        previous: [BrowseEntry], entries: [BrowseEntry], displayed: [Int64]
    ) -> SelectionState {
        if pendingViewChange {
            let primary = selection.primary
            let narrowed = SelectionSnapshot(order: primary.map { [$0] } ?? [], anchor: selection.anchor)
            let mapped = SelectionTransition.remap(narrowed, from: previous, to: entries)
            return SelectionRules.afterViewChange(
                SelectionState(order: mapped.order, anchor: mapped.anchor), displayed: displayed
            )
        }
        let mapped = SelectionTransition.remap(
            SelectionSnapshot(order: selection.order, anchor: selection.anchor),
            from: previous, to: entries
        )
        return SelectionState(order: mapped.order, anchor: mapped.anchor)
    }

    private func reloadCapturePairs() {
        guard let catalog, let libraryID = selectedLibraryID else {
            capturePairs = []
            return
        }
        capturePairs = (try? catalog.capturePairs(inLibrary: libraryID)) ?? []
    }

    private func clearBrowseSession() {
        browseEntries = []
        consultedByEntry = [:]
        capturePairs = []
        resultFileCount = 0
        disarmCoupleWriteReport()
        concernedFilesClause = ""
    }

    /// Fichiers visés par le geste, figés par l'appelant qui copie le tableau.
    /// Une entrée groupée apporte ses deux membres. Un fichier hors résultat n'y est pas.
    func actionTargetPhotoIDs() -> [Int64] {
        BrowsePublication.expand(
            SelectionRules.target(selection, displayed: displayedPhotos.map(\.id)),
            entries: browseEntries
        )
    }

    var coupleIdentities: Set<Int64> {
        Set(browseEntries.filter { $0.kind == .couple }.map(\.identity))
    }

    var headerCountText: String {
        FilterBarText.headerCount(
            entries: displayedPhotos.count,
            filesInResult: resultFileCount,
            libraryFiles: photos.count,
            couplePresent: browseEntries.contains { $0.kind == .couple },
            filtersEmpty: filters.isEmpty
        )
    }

    func consultedFile(forEntry identity: Int64) -> Photo? {
        guard let entry = browseEntries.first(where: { $0.identity == identity }) else {
            return photos.first { $0.id == identity }
        }
        let fileID = BrowseConsultation.fileID(entry: entry, choice: consultedByEntry)
        return photos.first { $0.id == fileID }
    }

    private func entryIdentity(forFile id: Int64) -> Int64 {
        browseEntries.first { $0.identity == id || $0.memberIDs.contains(id) }?.identity ?? id
    }

    func pairContext(for identity: Int64) -> (pair: StoredCapturePair, entry: BrowseEntry?)? {
        let entry = browseEntries.first { $0.identity == identity }
        let pair = capturePairs.first { pair in
            if let jpeg = pair.jpegAssetID, jpeg == identity || entry?.memberIDs.contains(jpeg) == true { return true }
            if let dng = pair.dngAssetID, dng == identity || entry?.memberIDs.contains(dng) == true { return true }
            return false
        }
        guard let pair else { return nil }
        return (pair, entry)
    }

    func consultJPEG() { consult(dng: false) }
    func consultDNG() { consult(dng: true) }

    private func consult(dng: Bool) {
        guard let entry = browseEntries.first(where: { $0.identity == selectedPhotoID }),
              entry.kind == .couple, entry.memberIDs.count == 2 else { return }
        let fileID = dng ? entry.memberIDs[1] : entry.memberIDs[0]
        var next = consultedByEntry
        next[entry.identity] = fileID
        consultedByEntry = next
        if let photo = photos.first(where: { $0.id == fileID }) {
            preview.show(photo: photo, library: selectedLibrary, root: selectedRoot)
        }
        if isViewerOpen { syncViewer() }
        if isComparing, let photo = photos.first(where: { $0.id == fileID }) {
            replaceComparisonMember(of: entry, with: photo)
        }
    }

    func showSeparately() {
        guard let pair = pairForSelection(), let catalog else { return }
        _ = try? catalog.setCapturePairSeparated(
            true, libraryID: pair.libraryID, folderKey: pair.folderKey, stemKey: pair.stemKey
        )
        recomputeDisplayedPhotos()
        refreshOpenSurfaces()
    }

    func regroup() {
        guard let pair = pairForSelection(), pair.bothLinked, let catalog else { return }
        _ = try? catalog.setCapturePairSeparated(
            false, libraryID: pair.libraryID, folderKey: pair.folderKey, stemKey: pair.stemKey
        )
        recomputeDisplayedPhotos()
        refreshOpenSurfaces()
    }

    private func pairForSelection() -> StoredCapturePair? {
        guard let id = selectedPhotoID else { return nil }
        return capturePairs.first { pair in
            pair.jpegAssetID == id || pair.dngAssetID == id
                || browseEntries.first { $0.identity == id }?.memberIDs.contains { member in
                    member == pair.jpegAssetID || member == pair.dngAssetID
                } == true
        }
    }

    private func refreshOpenSurfaces() {
        if isViewerOpen { syncViewer() }
        if isComparing { syncComparisonConsultation() }
    }

    private func replaceComparisonMember(of entry: BrowseEntry, with photo: Photo) {
        let active = comparison.active
        for pane in ViewerPane.allCases {
            guard let current = comparison.photoID(of: pane), entry.memberIDs.contains(current) else { continue }
            guard comparison.activate(pane) else { continue }
            comparison.replaceActive(with: photo, library: selectedLibrary, root: selectedRoot)
        }
        _ = comparison.activate(active)
    }

    private func syncComparisonConsultation() {
        guard isComparing else { return }
        let active = comparison.active
        for pane in ViewerPane.allCases {
            guard let fileID = comparison.photoID(of: pane) else { continue }
            let identity = entryIdentity(forFile: fileID)
            guard let photo = consultedFile(forEntry: identity), photo.id != fileID else { continue }
            guard comparison.activate(pane) else { continue }
            comparison.replaceActive(with: photo, library: selectedLibrary, root: selectedRoot)
        }
        _ = comparison.activate(active)
    }

    /// Bilan de la **note** d'un couple, pour la sélection courante seulement.
    var noteWriteReportForSelection: String? {
        guard memberWriteReportCategory == .note, let report = memberWriteReport,
              let jpeg = coupleWriteJPEG,
              let entry = browseEntries.first(where: { $0.identity == selectedPhotoID }),
              entry.kind == .couple, entry.memberIDs.contains(jpeg) else { return nil }
        return report
    }

    /// Un geste de décision ou de mots-clés ne produit aucun bilan de note.
    private func disarmCoupleWriteReport() {
        coupleWriteJPEG = nil
        coupleWriteDNG = nil
        memberWriteReport = nil
        memberWriteReportCategory = nil
    }

    private func armCoupleWriteReport(_ ids: [Int64]) {
        let couple = browseEntries.first { entry in
            entry.kind == .couple && entry.memberIDs.allSatisfy { ids.contains($0) }
        }
        guard let couple, couple.memberIDs.count == 2 else {
            disarmCoupleWriteReport()
            return
        }
        coupleWriteJPEG = couple.memberIDs[0]
        coupleWriteDNG = couple.memberIDs[1]
        publishMemberWriteReport()
    }

    private func coupleFileNames(in ids: [Int64]) -> [String] {
        let set = Set(ids)
        var names: [String] = []
        for pair in capturePairs where pair.bothLinked {
            guard let jpeg = pair.jpegAssetID, let dng = pair.dngAssetID,
                  set.contains(jpeg), set.contains(dng) else { continue }
            if let name = photos.first(where: { $0.id == jpeg })?.fileName { names.append(name) }
            if let name = photos.first(where: { $0.id == dng })?.fileName { names.append(name) }
        }
        return names
    }

    func refreshConcernedFilesClause(photoIDs: [Int64]) {
        concernedFilesClause = CoreModelL10n.capturePairFilesConcerned(coupleFileNames(in: photoIDs))
    }

    private func publishMemberWriteReport() {
        guard let jpeg = coupleWriteJPEG, let dng = coupleWriteDNG else { return }
        let jpegState: CoupleMemberFileState
        if let record = fileWrites[jpeg], record.kind == .verified {
            // « JPEG écrit » exige un fichier inchangé depuis l'écriture, comme le statut de la note.
            let photo = photos.first { $0.id == jpeg }
            switch FileWriteCopy.freshness(
                record, photoSize: photo?.byteSize, photoMTime: photo?.modifiedAt.timeIntervalSince1970
            ) {
            case .fresh: jpegState = .written
            case .changed: jpegState = .refused(AppShellText.jpegChangedSinceWrite)
            case .unconfirmed: jpegState = .refused(AppShellText.jpegStateUnconfirmed)
            }
        } else if let record = fileWrites[jpeg], record.kind == .failed {
            jpegState = .refused(FileWriteCopy.failed(record.failureReason ?? .formatRefused))
        } else {
            jpegState = .localOnly
        }
        let report = CoupleWriteReport.outcome(
            jpegID: jpeg, jpeg: jpegState, dngID: dng, dng: .localOnly
        )
        memberWriteReport = CoreModelL10n.coupleWriteReport(report.reportKind)
        memberWriteReportCategory = .note
    }

    private func matches(_ criteria: FilterCriteria, _ photo: Photo, keywordIDs: Set<Int64>) -> Bool {
        criteria.matches(
            photo: photo, decision: decisions[photo.id], hasKeyword: keywordIDs.contains(photo.id),
            note: { displayedNote(for: photo.id) }
        )
    }

    /// Un critère de décision (filtre de la barre ou règle de la collection affichée) est posé.
    private var displayDependsOnDecisions: Bool {
        !filters.decisions.isEmpty || !(ruleCriteria?.decisions.isEmpty ?? true)
    }

    /// Un critère d'étoiles est posé : la note affichée change ce que la grille montre.
    private var displayDependsOnNotes: Bool {
        activeNoteFilter != nil || filters.stars != nil || ruleCriteria?.stars != nil
    }

    /// Photos de la grille et photos de la bibliothèque : « n photos sur N ».
    var displayedPhotoCount: Int { displayedPhotos.count }
    var libraryPhotoCount: Int { photos.count }

    /// Le résultat du filtre peut encore changer : photos à trouver ou à lire.
    var isFilterResultPartial: Bool {
        guard keywordFilter != nil || activePerson != nil || filters.keyword != nil
            || ruleCriteria?.keyword != nil else { return false }
        if case .running = discovery { return true }
        if case .running = keywordIndexing { return true }
        return false
    }

    /// Applique le filtre de ce chemin : il remplace le précédent. La sélection
    /// est vidée si sa photo n'est pas dans la grille filtrée. Rend le clavier à la grille.
    ///
    /// Un filtre choisi ainsi (liste des mots-clés, bloc de la photo) est un filtre
    /// **ordinaire** : il remplace une collection active, qui n'est pas modifiée.
    func applyKeywordFilter(pathKey: String, components: [String]) {
        applyFilter(pathKey: pathKey, components: components, collectionID: nil)
    }

    /// Le filtre lui-même, partagé avec les collections (une collection **applique** son
    /// filtre : même code, même observation). `false` : rien n'a changé.
    @discardableResult
    private func applyFilter(pathKey: String, components: [String], collectionID: Int64?) -> Bool {
        guard let catalog, let libraryID = selectedLibraryID else { return false }
        let filter = KeywordFilter(pathKey: pathKey, components: components)
        let ids: [Int64]
        do {
            ids = try catalog.photoIDs(inLibrary: libraryID, withKeyword: pathKey)
        } catch {
            // Pas de filtre à moitié appliqué : la grille reste telle quelle.
            keywordError = AppShellText.filterApplyFailed(cause: error.localizedDescription)
            return false
        }
        // Vue exclusive : un filtre ou une collection intelligente remplace toute autre vue.
        replaceScope(with: .keyword(filter, ids: Set(ids), collectionID: collectionID))
        // Le filtre reste exact pendant que la lecture ou une actualisation avance.
        filterSubscription = catalog.observePhotoIDs(inLibrary: libraryID, withKeyword: pathKey) { [weak self] ids in
            guard let self, self.selectedLibraryID == libraryID, self.keywordFilter == filter else { return }
            let updated = Set(ids)
            guard updated != self.filteredPhotoIDs else { return }
            self.filteredPhotoIDs = updated
            self.recomputeDisplayedPhotos()
        }
        closeKeywordList()
        return true
    }

    /// Retire le filtre : la bibliothèque entière revient, la sélection est
    /// conservée (sa photo est visible). Une collection active n'est plus active
    /// (elle n'est pas modifiée).
    func clearKeywordFilter() {
        // Sans filtre ni collection manuelle, il n'y a rien à retirer. Avec une collection
        // manuelle active (aucun filtre), la bibliothèque doit pourtant revenir (slice 005).
        guard keywordFilter != nil || memberPhotoIDs != nil || activePerson != nil || activePeriod != nil
            || activeNoteFilter != nil || ruleCriteria != nil else {
            activeCollectionID = nil
            return
        }
        leaveActiveScope()
    }

    /// Quitte la portée de la grille, quelle qu'elle soit (filtre, collection intelligente ou
    /// manuelle, personne) : la bibliothèque entière revient, en **une seule** recomputation, la
    /// sélection est conservée si sa photo y est (elle y est).
    private func leaveActiveScope() {
        replaceScope(with: .library)
    }

    /// La vue active, relue dans les propriétés publiées : **une seule source de vérité**, que seul
    /// `replaceScope(with:)` remplace d'une vue à l'autre et que les observations tiennent à jour.
    private var currentScope: ViewScope {
        if let criteria = ruleCriteria, let id = activeCollectionID {
            return .rule(id: id, criteria: criteria, keywordIDs: filteredPhotoIDs)
        }
        if let filter = keywordFilter {
            return .keyword(filter, ids: filteredPhotoIDs, collectionID: activeCollectionID)
        }
        if let members = memberPhotoIDs, let id = activeCollectionID {
            return .manualCollection(id: id, memberIDs: members)
        }
        if let person = activePerson {
            return .person(person, ids: personPhotoIDs)
        }
        if let selection = activePeriod {
            return .period(selection)
        }
        if let note = activeNoteFilter {
            return .note(note)
        }
        return .library
    }

    /// Remet à zéro **tout** l'état de vue : observations annulées, filtre, collection, membres, personne.
    /// Ne recalcule pas la grille (l'appelant le fait, en une fois). Partagé par `replaceScope` et par le
    /// changement de bibliothèque.
    private func clearScopeState() {
        filterSubscription = nil
        memberSubscription = nil
        personSubscription = nil
        keywordFilter = nil
        filteredPhotoIDs = []
        memberPhotoIDs = nil
        activePerson = nil
        personPhotoIDs = []
        activePeriod = nil
        activeNoteFilter = nil
        ruleCriteria = nil
        activeCollectionID = nil
    }

    /// **Le** point de passage de toute entrée et de toute sortie d'une vue (slice 007) : annule les
    /// observations de la vue précédente, remet l'état à zéro, installe celui de la nouvelle vue, recalcule
    /// la grille **une fois** (la sélection reste si sa photo y est), rend le clavier à la grille.
    ///
    /// Les appelants gardent à leur charge la préparation qui peut échouer (avant l'appel : en cas d'échec rien
    /// n'est changé) et l'installation de l'observation de la nouvelle vue (après l'appel).
    private func replaceScope(with scope: ViewScope) {
        // Slice 009 : tout changement de vue ferme la vue agrandie ; la sélection suit ses règles existantes.
        closeViewer()
        // Slice 010 : et ferme la comparaison, et efface la marque.
        closeComparison()
        compareMark = nil
        pendingViewChange = true
        clearScopeState()
        switch scope {
        case .library:
            break
        case let .keyword(filter, ids, collectionID):
            keywordFilter = filter
            filteredPhotoIDs = ids
            activeCollectionID = collectionID
        case let .manualCollection(id, members):
            memberPhotoIDs = members
            activeCollectionID = id
        case let .person(person, ids):
            activePerson = person
            personPhotoIDs = ids
        case let .period(selection):
            activePeriod = selection
        case let .note(choice):
            activeNoteFilter = choice
        case let .rule(id, criteria, keywordIDs):
            ruleCriteria = criteria
            filteredPhotoIDs = keywordIDs
            activeCollectionID = id
        }
        recomputeDisplayedPhotos()
        requestGridFocus()
    }

    /// Retire filtre, liste, recherche et limites : changement de bibliothèque.
    private func resetKeywordFilterState() {
        clearScopeState()
        resetFilterBar()
        peopleSubscription = nil
        peopleLimitsSubscription = nil
        people = []
        peopleReadLimits = PeopleReadLimits()
        isPeopleListExpanded = false
        keywordReadLimits = KeywordReadLimits()
        keywordListSubscription = nil
        isKeywordListOpen = false
        libraryKeywords = []
        keywordSearchText = ""
        resetCollectionState()
    }

    func toggleKeywordList() {
        isKeywordListOpen ? closeKeywordList() : openKeywordList()
    }

    /// Ouvre la liste des mots-clés de la bibliothèque (lue maintenant, puis tenue
    /// à jour tant qu'elle est ouverte). Le clavier reste à la grille ; la saisie
    /// commence au clic dans le champ de recherche.
    func openKeywordList() {
        guard !isKeywordListOpen else { return }
        loadKeywordList()
        gridFocusToken &+= 1
    }

    /// Lit la liste et la tient à jour, sans toucher au focus. Slice 026 : la section « Mots-clés » du panneau.
    func loadKeywordList() {
        guard let catalog, let libraryID = selectedLibraryID, !isKeywordListOpen else { return }
        keywordSearchText = ""
        libraryKeywords = (try? catalog.keywords(inLibrary: libraryID)) ?? []
        isKeywordListOpen = true
        keywordListSubscription = catalog.observeKeywords(inLibrary: libraryID) { [weak self] keywords in
            guard let self, self.selectedLibraryID == libraryID, self.isKeywordListOpen else { return }
            self.libraryKeywords = keywords
        }
    }

    /// Ferme la liste et rend le clavier à la grille. Le texte de recherche est effacé.
    func closeKeywordList() {
        guard isKeywordListOpen else { return }
        releaseKeywordList()
        requestGridFocus()
    }

    /// Ferme la liste sans toucher au focus : la section du panneau se replie, ou le panneau prend fin.
    func releaseKeywordList() {
        guard isKeywordListOpen else { return }
        isKeywordListOpen = false
        keywordListSubscription = nil
        libraryKeywords = []
        keywordSearchText = ""
    }

    func setKeywordSearchText(_ text: String) {
        keywordSearchText = text
    }

    /// Lignes de la liste : tous les mots-clés, ou ceux dont un composant contient le texte.
    var visibleLibraryKeywords: [LibraryKeyword] {
        KeywordListSearch.filter(libraryKeywords, by: keywordSearchText)
    }

    // MARK: - Collections intelligentes (slice 004)

    private func resetCollectionState() {
        collectionSubscription = nil
        manualCollectionSubscription = nil
        membershipSubscription = nil
        membershipPhotoID = nil
        collections = []
        manualCollections = []
        membershipCollectionIDs = []
        clearScopeState()
        collectionDraft = nil
        pendingCollectionDeletion = nil
        pendingMissingForgetID = nil
        finishPhotoDrag()
    }

    /// La collection **intelligente** sélectionnée, telle que la barre latérale la montre.
    var activeCollection: CollectionSummary? {
        activeCollectionID.flatMap { id in collections.first { $0.id == id } }
    }

    /// La collection **manuelle** affichée (slice 005). Au plus une des deux collections actives existe.
    var activeManualCollection: ManualCollectionSummary? {
        guard memberPhotoIDs != nil else { return nil }
        return activeCollectionID.flatMap { id in manualCollections.first { $0.id == id } }
    }

    /// Les nombres de la barre latérale peuvent encore changer : photos à trouver ou à lire.
    var areCollectionCountsProvisional: Bool {
        if activeRun != nil { return true }
        if case .running = discovery { return true }
        if case .running = keywordIndexing { return true }
        return false
    }

    /// « Enregistrer comme collection intelligente… » : offert quand une combinaison de filtres est active
    /// **et** que la vue est la bibliothèque entière (ou un filtre par mot-clé ordinaire, qui entre alors dans la
    /// combinaison). Dans une collection, une personne, une période ou une vue des notes, la règle ne saurait pas
    /// reproduire ce que la grille montre : le bouton n'est pas offert (report, `specs/024-combinable-filters`).
    /// On ne crée jamais une collection sans règle.
    var combinationToSave: FilterCriteria? {
        guard catalog != nil, selectedLibraryID != nil, activeCollectionID == nil, memberPhotoIDs == nil,
              activePerson == nil, activePeriod == nil, activeNoteFilter == nil, ruleCriteria == nil else { return nil }
        var criteria = filters
        if let scoped = keywordFilter {
            if let own = criteria.keyword, KeywordNormalization.key(of: own) != scoped.pathKey { return nil }
            criteria.keyword = scoped.components
        }
        return criteria.isSavable ? criteria : nil
    }

    var offersSmartCollectionSave: Bool { combinationToSave != nil }

    var canSaveCollection: Bool { offersSmartCollectionSave && !isProximitySearchActive }

    var smartCollectionSaveHelp: String {
        if isContentSearchActive { return ContentSearchText.smartCollectionBlocked }
        return CollectionText.createHelp
    }

    /// Relit la liste et les nombres tout de suite après une écriture : l'interface n'attend
    /// pas l'observation pour montrer la collection créée, renommée ou supprimée.
    private func refreshCollectionsNow() {
        guard let catalog, let libraryID = selectedLibraryID else { return }
        if let summaries = try? catalog.collectionSummaries(inLibrary: libraryID) { collections = summaries }
        if let manual = try? catalog.manualCollectionSummaries(inLibrary: libraryID) { manualCollections = manual }
    }

    /// Ouvre la feuille de création : nom proposé (dernier composant du chemin), règle rappelée.
    func beginSavingCollection() {
        guard collectionDraft == nil, let libraryID = selectedLibraryID, let criteria = combinationToSave else { return }
        // Nom proposé : le dernier composant du mot-clé quand il est seul ; sinon la personne choisit.
        collectionDraft = CollectionDraft(
            mode: .create(libraryID: libraryID, criteria: criteria),
            name: criteria.isKeywordOnly ? (criteria.keyword?.last ?? "") : "", ruleText: CoreModelL10n.filterCriteriaSummary(criteria),
            message: nil
        )
    }

    /// Ouvre la feuille de renommage, nom actuel pré-rempli.
    func beginRenamingCollection(id: Int64) {
        guard collectionDraft == nil, let collection = knownCollection(id: id) else { return }
        collectionDraft = CollectionDraft(mode: .rename(id: id), name: collection.name, ruleText: "", message: nil)
    }

    /// La saisie change : l'ancien message d'erreur ne vaut plus.
    func setCollectionDraftName(_ name: String) {
        guard collectionDraft != nil else { return }
        collectionDraft?.name = name
        collectionDraft?.message = nil
    }

    /// Annuler la feuille : rien n'est créé, le filtre reste tel quel.
    func cancelCollectionDraft() {
        guard collectionDraft != nil else { return }
        collectionDraft = nil
        requestGridFocus()
    }

    /// Valide la feuille. Un nom refusé laisse la feuille **ouverte** avec son message ;
    /// un échec du catalogue la ferme avec un message non modal. Rien n'est jamais fait à moitié.
    func submitCollectionDraft() {
        guard let catalog, let draft = collectionDraft else { return }
        do {
            switch draft.mode {
            case let .create(libraryID, criteria):
                guard libraryID == selectedLibraryID else {
                    collectionDraft = nil
                    return
                }
                let created = try catalog.createSmartCollection(
                    libraryID: libraryID, name: draft.name, criteria: criteria
                )
                collectionDraft = nil
                // Slice 026 : un enregistrement réussi termine la session ; le brouillon ne recrée pas les pastilles.
                endFilterPanelSession()
                refreshCollectionsNow()
                if criteria.isKeywordOnly, keywordFilter?.pathKey == created.rule.pathKey {
                    // Le filtre de la règle est déjà appliqué : la collection devient la vue active.
                    activeCollectionID = created.id
                } else {
                    // Les filtres de la barre sont devenus la règle : la collection est la vue, les chips s'effacent.
                    discardFilters()
                    selectCollection(id: created.id)
                    if activeCollectionID != created.id { recomputeDisplayedPhotos() }
                }
            case let .createManual(libraryID, photoID):
                guard libraryID == selectedLibraryID else {
                    collectionDraft = nil
                    return
                }
                // Créée **et** remplie en une transaction ; elle n'est pas affichée d'office.
                try catalog.createManualCollection(libraryID: libraryID, name: draft.name, addingPhotoID: photoID)
                collectionDraft = nil
                refreshCollectionsNow()
                refreshMembershipNow()
            case let .rename(id):
                try catalog.renameCollection(id: id, to: draft.name)
                collectionDraft = nil
                refreshCollectionsNow()
            }
            requestGridFocus()
        } catch let error as CollectionError {
            switch error {
            case .notFound:
                collectionDraft = nil
                keywordError = AppShellText.collectionGone
                refreshCollectionsNow()
                requestGridFocus()
            case .emptyRule:
                collectionDraft = nil
                keywordError = AppShellText.collectionSaveNoKeywords
                requestGridFocus()
            case .photoNotFound, .photoInOtherLibrary, .notManual:
                // Rien n'a été créé : la photo a disparu entre l'ouverture de la feuille et la validation.
                collectionDraft = nil
                keywordError = AppShellText.collectionCreateFailed(cause: CollectionText.message(for: error))
                refreshCollectionsNow()
                requestGridFocus()
            case .emptyName, .nameTooLong, .nameTaken:
                collectionDraft?.message = CollectionText.message(for: error)
            }
        } catch {
            collectionDraft = nil
            switch draft.mode {
            case .create, .createManual:
                keywordError = AppShellText.collectionSaveFailed(cause: error.localizedDescription)
            case .rename:
                keywordError = AppShellText.collectionRenameFailed(cause: error.localizedDescription)
            }
            requestGridFocus()
        }
    }

    /// Affiche une collection : applique le filtre de sa règle (mêmes photos, même ordre,
    /// même sélection, mêmes pastilles) et la marque active. Une règle non reconnue n'est
    /// jamais évaluée : rien ne se passe.
    func selectCollection(id: Int64) {
        guard let summary = collections.first(where: { $0.id == id }) else { return }
        switch summary.collection.rule {
        case let .keyword(components):
            guard let pathKey = summary.collection.rule.pathKey else { return }
            applyFilter(pathKey: pathKey, components: components, collectionID: id)
        case let .combined(criteria):
            applyRule(criteria: criteria, collectionID: id)
        case .unrecognized:
            return
        }
    }

    /// Affiche une collection à règle combinée : ses critères sont la vue (les filtres de la barre s'y ajoutent).
    /// Même observation du mot-clé que le filtre ordinaire, pour que le résultat reste exact pendant la lecture.
    @discardableResult
    private func applyRule(criteria: FilterCriteria, collectionID: Int64) -> Bool {
        guard let catalog, let libraryID = selectedLibraryID else { return false }
        let pathKey = criteria.keywordPathKey
        var ids: Set<Int64> = []
        if let pathKey {
            do {
                ids = Set(try catalog.photoIDs(inLibrary: libraryID, withKeyword: pathKey))
            } catch {
                keywordError = AppShellText.collectionOpenFailed(cause: error.localizedDescription)
                return false
            }
        }
        replaceScope(with: .rule(id: collectionID, criteria: criteria, keywordIDs: ids))
        if let pathKey {
            filterSubscription = catalog.observePhotoIDs(inLibrary: libraryID, withKeyword: pathKey) { [weak self] ids in
                guard let self, self.selectedLibraryID == libraryID, self.activeCollectionID == collectionID,
                      self.ruleCriteria == criteria else { return }
                let updated = Set(ids)
                guard updated != self.filteredPhotoIDs else { return }
                self.filteredPhotoIDs = updated
                self.recomputeDisplayedPhotos()
            }
        }
        closeKeywordList()
        return true
    }

    /// Quitte la collection : toute la bibliothèque, sélection conservée si sa photo y est.
    /// Sans collection active (un simple filtre, par exemple), ne fait rien.
    func leaveCollection() {
        guard activeCollectionID != nil || activePerson != nil || activePeriod != nil else { return }
        clearKeywordFilter()
    }

    // MARK: - Filtres combinables (slice 024)

    /// Un critère de la barre, tel que la rangée de chips le montre. Chaque chip se retire seule.
    enum FilterChip: Hashable {
        case decision(DecisionChoice)
        case stars
        case keyword
        case name
        case format(FileFormat)
        case content
        case similarPhoto
    }

    /// Chips des critères actifs, dans l'ordre fixe de la barre.
    var filterChips: [FilterChip] {
        var chips: [FilterChip] = DecisionChoice.allCases.filter(filters.decisions.contains).map { .decision($0) }
        if filters.stars != nil { chips.append(.stars) }
        if filters.keyword != nil { chips.append(.keyword) }
        if !filters.name.isEmpty { chips.append(.name) }
        chips += FileFormat.allCases.filter(filters.formats.contains).map { .format($0) }
        if contentSearchController?.isActive == true { chips.append(.content) }
        if isSimilarPhotoSearchActive { chips.append(.similarPhoto) }
        return chips
    }

    var isContentSearchActive: Bool { contentSearchController?.isActive == true }

    /// Libellé d'accessibilité du bouton « Trier » pendant une recherche par contenu.
    var sortMenuAccessibilityValue: String {
        if isProximitySearchActive, contentSearchSessionSort == .proximity {
            return ContentSearchText.Sort.proximity
        }
        return sortDirection == .ascending ? L10n.text("AppModel.croissant") : L10n.text("AppModel.decroissant")
    }

    /// Vrai pendant le calcul ou quand le résultat faible est atténué ([046](../specs/046-rien-ne-ressort/contracts/interface.md)).
    var contentSearchGridIsAttenuated: Bool {
        contentSearchGridExplanation != nil || contentSearchWeakMatchGridDimmed
    }

    var contentSearchWeakMatchPresentation: ContentSearchWeakMatchPresentation.Output? {
        guard case let .result(_, coverage, strength, _, showDespite) = contentSearch else { return nil }
        return ContentSearchWeakMatchPresentation.make(
            matchStrength: strength,
            coverage: coverage,
            showDespiteWeakMatch: showDespite
        )
    }

    private var contentSearchWeakMatchGridDimmed: Bool {
        contentSearchWeakMatchPresentation?.gridDimmedForWeakMatch == true
    }

    var contentSearchGridAccessibilityHint: String? {
        if contentSearchGridExplanation != nil { return contentSearchGridExplanation }
        if contentSearchWeakMatchGridDimmed { return ContentSearchText.WeakMatch.gridAttenuatedAccessibility }
        return nil
    }

    /// Phrase affichée sur la grille, et lue par VoiceOver, pendant le classement.
    var contentSearchGridExplanation: String? {
        guard isContentSearchActive else { return nil }
        switch contentSearch {
        case .preparing:
            if discoveryIsRunning, !photosLoaded { return ContentSearchText.waitingForExploration }
            return ContentSearchText.preparingModel
        case .searching:
            return ContentSearchText.gridStatus(
                isRanking: true,
                explorationRunning: discoveryIsRunning,
                photosLoaded: photosLoaded
            )
        default:
            return nil
        }
    }

    private var discoveryIsRunning: Bool {
        if case .running = discovery { return true }
        return false
    }

    /// Les formats présents dans la bibliothèque, dans l'ordre fixe : « Plus de filtres » n'offre que ce qui existe.
    var availableFormats: [FileFormat] {
        let present = Set(photos.compactMap { FileFormat(extension: $0.fileExtension) })
        return FileFormat.allCases.filter { present.contains($0) || filters.formats.contains($0) }
    }

    /// Remplace les filtres sans toucher au catalogue. Un filtre inchangé ne recalcule rien. `requestFocus` est faux
    /// pendant la saisie : la grille ne reprend jamais le focus au champ de recherche.
    private func updateFilters(requestFocus: Bool = true, _ change: (inout FilterCriteria) -> Void) {
        guard selectedLibraryID != nil else { return }
        var next = filters
        change(&next)
        guard next != filters else { return }
        if next.keyword == nil {
            filterKeywordSubscription = nil
            filterKeywordIDs = []
        }
        filters = next
        recomputeDisplayedPhotos()
        if requestFocus { requestGridFocus() }
    }

    /// Coche ou décoche une décision : plusieurs décisions choisies se combinent par OU.
    func toggleDecisionFilter(_ choice: DecisionChoice) {
        updateFilters { criteria in
            if criteria.decisions.contains(choice) { criteria.decisions.remove(choice) } else { criteria.decisions.insert(choice) }
        }
    }

    func setStarFilter(_ choice: NoteFilterChoice?) {
        updateFilters { $0.stars = choice }
    }

    func toggleFormatFilter(_ format: FileFormat) {
        updateFilters { criteria in
            if criteria.formats.contains(format) { criteria.formats.remove(format) } else { criteria.formats.insert(format) }
        }
    }

    /// Un mot-clé de la liste devient un critère de la barre (et non une vue) : il se combine avec les autres.
    func setKeywordCriterion(pathKey: String, components: [String]) {
        guard selectedLibraryID != nil else { return }
        if filters.keywordPathKey == pathKey { closeKeywordList(); return }
        guard let ids = resolveFilterKeywordIDs(pathKey: pathKey) else { return }
        observeFilterKeyword(pathKey: pathKey, ids: ids)
        filters.keyword = components
        recomputeDisplayedPhotos()
        closeKeywordList()
    }

    /// Résout le mot-clé dans le catalogue. Pas de filtre à moitié appliqué : en cas d'échec, l'erreur non modale est
    /// posée, rien n'est changé et le résultat est `nil`.
    private func resolveFilterKeywordIDs(pathKey: String) -> Set<Int64>? {
        guard let catalog, let libraryID = selectedLibraryID else { return nil }
        do {
            return Set(try catalog.photoIDs(inLibrary: libraryID, withKeyword: pathKey))
        } catch {
            keywordError = AppShellText.filterApplyFailed(cause: error.localizedDescription)
            return nil
        }
    }

    /// Installe les photos du mot-clé et leur observation : le résultat reste exact pendant la lecture.
    private func observeFilterKeyword(pathKey: String, ids: Set<Int64>) {
        guard let catalog, let libraryID = selectedLibraryID else { return }
        filterKeywordIDs = ids
        filterKeywordSubscription = catalog.observePhotoIDs(inLibrary: libraryID, withKeyword: pathKey) { [weak self] ids in
            guard let self, self.selectedLibraryID == libraryID, self.filters.keywordPathKey == pathKey else { return }
            let updated = Set(ids)
            guard updated != self.filterKeywordIDs else { return }
            self.filterKeywordIDs = updated
            self.recomputeDisplayedPhotos()
        }
    }

    /// Texte du champ en mode Nom. La grille suit à chaque frappe ; le focus reste au champ.
    func setFilterSearchText(_ text: String) {
        guard filterSearchMode == .name else { return }
        // Le champ réécrit parfois le même texte (perte ou prise de focus) : ce n'est pas une saisie.
        guard text != filterSearchText else { return }
        filterSearchText = text
        let normalized = FilterCriteria.normalizedName(text)
        updateFilters(requestFocus: false) { $0.name = normalized }
        // Slice 026 : la recherche est hors du panneau. Son effet est déjà écrit ; la session prend fin.
        endFilterPanelSession()
    }

    func setContentSearchDraftText(_ text: String) {
        guard filterSearchMode == .content else { return }
        guard text != contentSearchDraftText else { return }
        contentSearchDraftText = text
        endFilterPanelSession()
    }

    func setFilterSearchMode(_ mode: ContentSearchFieldMode) {
        guard mode != filterSearchMode else { return }
        filterSearchMode = mode
        endFilterPanelSession()
        refreshContentSearchPanelPresentation()
    }

    func clearActiveSearchFieldDraft() {
        switch filterSearchMode {
        case .name:
            guard !filterSearchText.isEmpty else { return }
            removeFilterChip(.name)
        case .content:
            guard !contentSearchDraftText.isEmpty else { return }
            contentSearchDraftText = ""
        }
    }

    /// Entrée dans le champ de recherche : valide en mode Contenu, rend le clavier en mode Nom.
    func submitFilterSearchField() {
        switch filterSearchMode {
        case .name:
            leaveFilterSearch()
        case .content:
            submitContentSearchFromField()
        }
    }

    private func submitContentSearchFromField() {
        let trimmed = contentSearchDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if isSimilarPhotoSearchActive {
            similarPhotoSearchController?.removeActiveSearch()
            similarPhotoRankedScope = nil
        }
        contentSearchSessionSort = .proximity
        validateContentSearch(description: trimmed)
        contentSearchDraftText = trimmed
        isFilterSearchFocused = false
        requestGridFocus()
    }

    func setFilterSearchFocused(_ focused: Bool) {
        guard isFilterSearchFocused != focused else { return }
        isFilterSearchFocused = focused
        // Entrer dans le champ est un geste hors du panneau : le brouillon des autres critères est abandonné. Une session
        // tenue (dialogue, feuille de nom, vue agrandie) ne l'est pas : le focus que le système rend au premier champ
        // pendant qu'une surface se ferme n'est pas un geste de la personne.
        if focused, filterPanel.phase == .open { endFilterPanelSession() }
    }

    /// Entrée (mode Nom) ou Échap : le critère ou la recherche reste, le clavier revient à la grille.
    func leaveFilterSearch() {
        isFilterSearchFocused = false
        requestGridFocus()
    }

    func removeFilterChip(_ chip: FilterChip) {
        switch chip {
        case let .decision(choice): updateFilters { $0.decisions.remove(choice) }
        case .stars: updateFilters { $0.stars = nil }
        case .keyword: updateFilters { $0.keyword = nil }
        case .name:
            filterSearchText = ""
            updateFilters { $0.name = "" }
        case let .format(format): updateFilters { $0.formats.remove(format) }
        case .content:
            removeContentSearchChip()
            return
        case .similarPhoto:
            removeSimilarPhotoSearch()
            return
        }
        // Slice 026 : l'effet immédiat est écrit ; le reste du brouillon est abandonné, sans être réécrit.
        if filterPanel.isPresent {
            endFilterPanelSession()
            requestGridFocus()
        }
    }

    /// « Tout effacer » : retire les filtres, **pas la vue** (collection, personne, période restent).
    func clearAllFilters() {
        let hadContentSearch = contentSearchController?.isActive == true
        let hadSimilarPhotoSearch = isSimilarPhotoSearchActive
        guard !filters.isEmpty || !filterSearchText.isEmpty || hadContentSearch || hadSimilarPhotoSearch else { return }
        if hadContentSearch { contentSearchController?.removeActiveSearch() }
        if hadSimilarPhotoSearch {
            similarPhotoSearchController?.removeActiveSearch()
            similarPhotoRankedScope = nil
        }
        contentSearchSessionSort = nil
        discardFilters()
        recomputeDisplayedPhotos()
        requestGridFocus()
    }

    // MARK: - Panneau « Filtres » (slice 026)

    /// Le panneau est affiché : session ouverte (une vue agrandie ou une comparaison la tiennent, sans l'afficher).
    var isFilterPanelOpen: Bool { filterPanel.isOpen }

    /// Le dialogue « Quels critères souhaitez-vous enregistrer ? » est affiché.
    var isFilterSavePromptPresented: Bool { filterPanel.isShowingPrompt }

    /// Nombre de conditions appliquées : celui des pastilles. Le brouillon ne compte pas.
    var appliedFilterCount: Int { filterChips.count }

    /// Ouvre le panneau : le brouillon est une copie des critères appliqués. Sans effet sans bibliothèque, pendant une
    /// vue agrandie ou une comparaison, ou si une session existe déjà.
    func openFilterPanel() {
        openPresentationMenu = nil
        guard selectedLibraryID != nil, !isViewerOpen, !isComparing, !filterPanel.isPresent else { return }
        filterPanel.open(from: filters)
        if isFilterSearchFocused { isFilterSearchFocused = false }
        filterPanelFocusToken &+= 1
    }

    /// Le bouton « Filtres » : ouvre le panneau, ou l'abandonne (second clic).
    func toggleFilterPanel() {
        if filterPanel.isOpen { abandonFilterDraft() } else { openFilterPanel() }
    }

    /// Fermer, Échap, second clic sur « Filtres », clic sur le voile : rien n'est écrit, le focus revient à « Filtres ».
    /// `returnFocusToFiltersButton` reste faux quand un autre volet de l'en-tête s'ouvre à la place.
    func abandonFilterDraft(returnFocusToFiltersButton: Bool = true) {
        guard filterPanel.isOpen else { return }
        filterPanel.abandon()
        releaseKeywordList()
        if returnFocusToFiltersButton { filtersButtonFocusToken &+= 1 }
    }

    /// Ouvre ou ferme le menu Trier ou Affichage. Ouvrir abandonne un brouillon de filtres non appliqué.
    func togglePresentationMenu(_ menu: LibraryPresentationMenu) {
        if openPresentationMenu == menu {
            closePresentationMenu()
            return
        }
        if filterPanel.isOpen { abandonFilterDraft(returnFocusToFiltersButton: false) }
        openPresentationMenu = menu
    }

    /// Échap ou clic à l'extérieur : le menu se ferme, le choix ne change pas, le clavier revient à la grille.
    func closePresentationMenu() {
        guard openPresentationMenu != nil else { return }
        openPresentationMenu = nil
        requestGridFocus()
    }

    /// Choisit le sens de chemin. Pendant une recherche par contenu, reclasse les mêmes entrées affichées.
    func setSortDirection(_ direction: LibrarySortDirection) {
        openPresentationMenu = nil
        let sessionPath: ContentSearchSessionSortOrder =
            direction == .ascending ? .pathAscending : .pathDescending
        if isProximitySearchActive {
            let orderChanged = contentSearchSessionSort != sessionPath
            contentSearchSessionSort = sessionPath
            let persistChanged = direction != sortDirection
            if persistChanged {
                sortDirection = direction
                preferences.set(direction.rawValue, forKey: LibraryPresentationPreference.sortDefaultsKey)
                presentationRevealToken &+= 1
            }
            if orderChanged || persistChanged {
                recomputeDisplayedPhotos()
            }
            requestGridFocus()
            return
        }
        guard direction != sortDirection else {
            requestGridFocus()
            return
        }
        sortDirection = direction
        preferences.set(direction.rawValue, forKey: LibraryPresentationPreference.sortDefaultsKey)
        recomputeDisplayedPhotos()
        presentationRevealToken &+= 1
        requestGridFocus()
    }

    /// Premier choix du menu « Trier » pendant une recherche active. N'écrit pas `librarySortDirection`.
    func setContentSearchProximitySort() {
        openPresentationMenu = nil
        guard isProximitySearchActive else {
            requestGridFocus()
            return
        }
        guard contentSearchSessionSort != .proximity else {
            requestGridFocus()
            return
        }
        contentSearchSessionSort = .proximity
        recomputeDisplayedPhotos()
        requestGridFocus()
    }

    /// Choisit vignettes ou liste. Le mode déjà actif ne révèle pas une autre photo.
    func setDisplayMode(_ mode: LibraryDisplayMode) {
        openPresentationMenu = nil
        guard mode != displayMode else {
            requestGridFocus()
            return
        }
        displayMode = mode
        preferences.set(mode.rawValue, forKey: LibraryPresentationPreference.displayDefaultsKey)
        presentationRevealToken &+= 1
        requestGridFocus()
    }

    /// Masque ou affiche les noms sous les vignettes. La liste et l'accessibilité des cellules gardent le nom.
    func setShowThumbnailFileNames(_ visible: Bool) {
        guard visible != showThumbnailFileNames else { return }
        showThumbnailFileNames = visible
        preferences.set(visible, forKey: LibraryPresentationPreference.thumbnailFileNamesDefaultsKey)
    }

    /// Préférence « Ne pas cacher l'inspecteur » : coché = colonne toujours visible ; décoché = colonne absente.
    func setKeepInspectorVisible(_ visible: Bool) {
        guard visible != keepInspectorVisible else { return }
        keepInspectorVisible = visible
        preferences.set(visible, forKey: LibraryPresentationPreference.inspectorDefaultsKey)
    }

    /// Modifie le brouillon sans toucher aux critères appliqués, ni aux photos, ni aux pastilles.
    func editFilterDraft(_ change: (inout FilterDraft) -> Void) {
        filterPanel.edit(change)
    }

    func toggleDraftDecision(_ choice: DecisionChoice) {
        editFilterDraft { draft in
            if draft.decisions.contains(choice) { draft.decisions.remove(choice) } else { draft.decisions.insert(choice) }
        }
    }

    func setDraftStars(_ choice: NoteFilterChoice?) {
        editFilterDraft { $0.stars = choice }
    }

    func toggleDraftFormat(_ format: FileFormat) {
        editFilterDraft { draft in
            if draft.formats.contains(format) { draft.formats.remove(format) } else { draft.formats.insert(format) }
        }
    }

    /// Un mot-clé choisi dans la liste du panneau : seulement le chemin dans le brouillon, la résolution a lieu à
    /// « Appliquer ». `nil` retire le critère du brouillon. La recherche de la liste ne filtre jamais la grille.
    func setDraftKeyword(_ components: [String]?) {
        editFilterDraft { $0.keyword = components }
    }

    /// « Appliquer » : les quatre champs remplacent ceux des critères appliqués, le nom est conservé, le panneau se
    /// ferme et le focus revient à la grille. Si le mot-clé ne se résout pas, rien n'est écrit : le panneau reste
    /// ouvert avec son brouillon et l'erreur non modale actuelle. Un brouillon identique ne recalcule rien.
    @discardableResult
    func applyFilterDraft() -> Bool {
        applyFilterDraft(requestFocus: true)
    }

    @discardableResult
    private func applyFilterDraft(requestFocus: Bool) -> Bool {
        guard filterPanel.isOpen || filterPanel.isShowingPrompt, let draft = filterPanel.draft else { return false }
        let next = draft.replacingFields(of: filters)
        var keywordIDs: Set<Int64>?
        if next != filters, let pathKey = next.keywordPathKey, pathKey != filters.keywordPathKey {
            // Résolution **avant** toute écriture : un échec n'en laisse aucune à moitié.
            guard let ids = resolveFilterKeywordIDs(pathKey: pathKey) else { return false }
            keywordIDs = ids
        }
        var criteria = filters
        let changed = filterPanel.apply(to: &criteria)
        releaseKeywordList()
        if changed {
            if criteria.keyword == nil {
                filterKeywordSubscription = nil
                filterKeywordIDs = []
            } else if let pathKey = criteria.keywordPathKey, let keywordIDs {
                observeFilterKeyword(pathKey: pathKey, ids: keywordIDs)
            }
            filters = criteria
            recomputeDisplayedPhotos()
        }
        if requestFocus { requestGridFocus() }
        return true
    }

    /// Fin de session après un geste immédiat ou une remise à zéro. Ne touche pas au focus.
    private func endFilterPanelSession() {
        guard filterPanel.isPresent else { return }
        filterPanel.finishAfterImmediateGesture()
        releaseKeywordList()
    }

    /// La vue agrandie et la comparaison retirent l'en-tête : la session est tenue, pas vidée. Au retour, le panneau
    /// revient.
    private func syncFilterPanelWithSurface() {
        if isViewerOpen || isComparing {
            filterPanel.hideBehindSurface()
        } else if filterPanel.cover == .hidden {
            filterPanel.revealAfterSurface()
            filterPanelFocusToken &+= 1
        }
    }

    // MARK: - Enregistrer depuis l'en-tête ou le panneau (slice 026)

    /// « Collection intelligente… » de l'en-tête et « Enregistrer comme collection intelligente… » du panneau : la
    /// même demande. Session absente ou brouillon identique : la feuille de nom actuelle, sur les critères appliqués.
    /// Brouillon différent : le dialogue à trois choix, sans rien appliquer ni abandonner.
    func requestSavingSmartCollection() {
        guard canSaveCollection, collectionDraft == nil else { return }
        switch filterPanel.requestSave(applied: filters) {
        case .openSheet?: beginSavingCollection()
        case .askWhichCriteria?, nil: break
        }
    }

    /// Les trois issues du dialogue.
    func resolveFilterSavePrompt(_ choice: FilterPanelSession.PromptChoice) {
        switch filterPanel.resolvePrompt(choice) {
        case .backToPanel:
            filterPanelFocusToken &+= 1
        case .openSheetOnApplied:
            beginSavingCollection()
            // La feuille n'a pas pu s'ouvrir (combinaison devenue non enregistrable) : le panneau revient.
            if collectionDraft == nil {
                filterPanel.sheetCancelled()
                filterPanelFocusToken &+= 1
            }
        case .applyThenSave:
            guard applyFilterDraft(requestFocus: false) else {
                filterPanel.applyFailed()
                filterPanelFocusToken &+= 1
                return
            }
            // La feuille ne s'ouvre que si la combinaison appliquée reste enregistrable. Sinon les filtres restent
            // appliqués, aucune collection n'est créée.
            if canSaveCollection { beginSavingCollection() } else { requestGridFocus() }
        }
    }

    /// Remet les filtres à zéro sans recalculer la grille (l'appelant le fait).
    private func discardFilters() {
        filterKeywordSubscription = nil
        filterKeywordIDs = []
        filterSearchText = ""
        filters = FilterCriteria()
        endFilterPanelSession()
    }

    /// Changement de bibliothèque : les filtres ne valent que pour celle qui est affichée.
    private func resetFilterBar() {
        discardFilters()
        filterSearchMode = .name
        contentSearchDraftText = ""
        contentSearchSessionSort = nil
        isFilterSearchFocused = false
        isContentSearchDetailsPresented = false
        isContentSearchLimitsPresented = false
        refreshContentSearchPanelPresentation()
    }

    // MARK: - Retrait d'une bibliothèque

    /// Demande le retrait : une confirmation s'affiche, la liste ne change pas avant.
    func requestLibraryWithdrawal(id: Int64) {
        guard fatalError == nil, let library = libraries.first(where: { $0.id == id }) else { return }
        let pairs = (try? catalog?.capturePairs(inLibrary: id)) ?? []
        let linked = pairs.flatMap { pair -> [Int64] in
            guard pair.bothLinked else { return [] }
            return [pair.jpegAssetID, pair.dngAssetID].compactMap { $0 }
        }
        concernedFilesClause = CoreModelL10n.capturePairFilesConcerned(linked.compactMap { photoID in
            photos.first { $0.id == photoID }?.fileName
        })
        pendingLibraryWithdrawal = library
    }

    func cancelLibraryWithdrawal() {
        guard pendingLibraryWithdrawal != nil else { return }
        pendingLibraryWithdrawal = nil
        concernedFilesClause = ""
        requestGridFocus()
    }

    /// Masque la bibliothèque confirmée. Les fichiers du disque, les décisions et les
    /// collections restent. Si elle était affichée, ses tâches s'arrêtent et une autre
    /// bibliothèque de la liste s'affiche, ou l'état vide.
    func confirmLibraryWithdrawal() {
        guard let catalog, let library = pendingLibraryWithdrawal else { return }
        let removedID = library.id
        let previous = libraries
        pendingLibraryWithdrawal = nil
        do {
            try catalog.withdrawLibrary(id: removedID)
        } catch CatalogError.libraryNotFound {
            // Déjà absente : le résultat voulu est atteint.
        } catch {
            notice = AppShellText.libraryRemoveFailed(name: library.name, cause: error.localizedDescription)
            requestGridFocus()
            return
        }
        sessions[removedID]?.stop()
        sessions[removedID] = nil
        semanticIndexingWillWithdrawLibrary(removedID)
        libraries = (try? catalog.libraries()) ?? previous.filter { $0.id != removedID }
        guard selectedLibraryID == removedID else {
            requestGridFocus()
            return
        }
        closeViewer()
        closeComparison()
        if let next = Self.libraryToShow(afterRemoving: removedID, from: previous, now: libraries) {
            select(libraryID: next.id)
        } else {
            clearDisplayedLibrary()
        }
    }

    /// Voisine dans la liste : celle d'en dessous, sinon celle d'au-dessus.
    private static func libraryToShow(
        afterRemoving id: Int64, from old: [Bibliotheque], now: [Bibliotheque]
    ) -> Bibliotheque? {
        guard let index = old.firstIndex(where: { $0.id == id }) else { return now.first }
        let visible = Set(now.map(\.id))
        if let below = old.dropFirst(index + 1).first(where: { visible.contains($0.id) }) {
            return now.first { $0.id == below.id }
        }
        if let above = old.prefix(index).last(where: { visible.contains($0.id) }) {
            return now.first { $0.id == above.id }
        }
        return now.first
    }

    /// Bibliothèque à afficher au lancement : celle qui l'était, si elle est encore dans la liste.
    /// Sinon la première, comme avant. Une bibliothèque retirée n'est pas rouverte.
    private static func libraryToOpen(among listed: [Bibliotheque], rememberedID: Int64?) -> Bibliotheque? {
        if let rememberedID, let match = listed.first(where: { $0.id == rememberedID }) {
            return match
        }
        return listed.first
    }

    private func rememberedLibraryID() -> Int64? {
        (preferences.object(forKey: Self.displayedLibraryPreferenceKey) as? NSNumber)?.int64Value
    }

    private func rememberDisplayedLibrary(_ id: Int64) {
        preferences.set(NSNumber(value: id), forKey: Self.displayedLibraryPreferenceKey)
    }

    private func forgetDisplayedLibrary() {
        preferences.removeObject(forKey: Self.displayedLibraryPreferenceKey)
    }

    /// Plus aucune bibliothèque affichée : les tâches de la précédente sont annulées,
    /// et un résultat tardif ne peut plus s'appliquer.
    private func clearDisplayedLibrary() {
        displayedCheckToken &+= 1
        closeViewer()
        closeComparison()
        relocationProposalTask?.cancel()
        relocationProposalTask = nil
        relocationSubscription = nil
        semanticIndexingWillChangeDisplayedLibrary()
        contentSearchWillChangeLibrary()
        scope?.cancelAll()
        scope = nil
        activeRun = nil
        refreshReport = nil
        discovery = .idle
        keywordIndexing = .idle
        pickSync = .idle
        pickNotice = nil
        pickAttention = PickAttention()
        pickAttentionSubscription = nil
        pickJobs.removeAll()
        pickWrittenIdentity.removeAll()
        keywordError = nil
        keywordFreshness = .current
        photoSubscription = nil
        decisionSubscription = nil
        ratingSubscription = nil
        ratingClearSubscription = nil
        fileRatingSubscription = nil
        ratingSyncSubscription = nil
        fileWriteSubscription = nil
        technicalSubscription = nil
        abandonTechnicalReading()
        decisionError = nil
        pendingViewChange = true
        groupResult = nil
        expireGroupUndo()
        limitsSubscription = nil
        expandedYears = []
        isPeriodTreeCollapsed = false
        relocationNotice = nil
        relocationOverview = .empty
        isRelocationSheetPresented = false
        relocationUndoRefusal = nil
        pendingRelocationUndoID = nil
        relocationProposals = []
        relocationProposalTotal = 0
        relocationProposedIDs = []
        relocationDraft = nil
        relocationSearch = nil
        resetRelocationPaging()
        compareMark = nil
        selectedPhotoID = nil
        photos = []
        periodIndex = .empty
        displayedPhotos = []
        clearBrowseSession()
        photosLoaded = false
        decisions = [:]
        ratings = [:]
        ratingClears = [:]
        fileRatings = [:]
        ratingSync = [:]
        fileWrites = [:]
        technicalReadings = [:]
        selectedLibraryID = nil
        forgetDisplayedLibrary()
        resetKeywordFilterState()
        requestGridFocus()
    }

    /// Demande la suppression : une confirmation s'affiche, rien n'est supprimé avant.
    func requestCollectionDeletion(id: Int64) {
        guard let collection = knownCollection(id: id) else { return }
        let memberIDs = (try? catalog?.photoIDs(inCollection: id)) ?? []
        refreshConcernedFilesClause(photoIDs: memberIDs)
        pendingCollectionDeletion = collection
    }

    func cancelCollectionDeletion() {
        guard pendingCollectionDeletion != nil else { return }
        pendingCollectionDeletion = nil
        concernedFilesClause = ""
        requestGridFocus()
    }

    /// Supprime la collection confirmée, et elle seule : photos, décisions, mots-clés et fichiers
    /// ne sont pas touchés. Si elle était active, toute la bibliothèque revient.
    func confirmCollectionDeletion() {
        guard let catalog, let collection = pendingCollectionDeletion else { return }
        pendingCollectionDeletion = nil
        do {
            try catalog.deleteCollection(id: collection.id)
        } catch CollectionError.notFound {
            // Déjà disparue : le résultat voulu est atteint.
        } catch {
            keywordError = AppShellText.collectionDeleteFailed(name: collection.name, cause: error.localizedDescription)
            requestGridFocus()
            return
        }
        if activeCollectionID == collection.id { clearKeywordFilter() }
        refreshCollectionsNow()
        requestGridFocus()
    }

    // MARK: - Collections manuelles (slice 005)

    /// La collection (intelligente ou manuelle) de cet identifiant : les identifiants viennent
    /// de la même table, sans collision.
    private func knownCollection(id: Int64) -> PhotoCollection? {
        collections.first(where: { $0.id == id })?.collection
            ?? manualCollections.first(where: { $0.id == id })?.collection
    }

    /// La suppression demandée vise une collection manuelle (texte de confirmation).
    var isDeletionPendingForManualCollection: Bool {
        guard let id = pendingCollectionDeletion?.id else { return false }
        return manualCollections.contains { $0.id == id }
    }

    /// Collections manuelles proposées dans le menu d'ajout : celles de la bibliothèque affichée,
    /// par nom. Jamais une collection intelligente.
    var manualCollectionChoices: [ManualCollectionSummary] { manualCollections }

    /// Collections manuelles qui contiennent la photo sélectionnée, par nom.
    var selectedPhotoCollections: [ManualCollectionSummary] {
        manualCollections.filter { membershipCollectionIDs.contains($0.id) }
    }

    /// Relit les collections qui contiennent la photo sélectionnée : seulement celles de CETTE
    /// photo, jamais celles de la sélection précédente.
    private func selectionChangedForMembership() {
        membershipSubscription = nil
        membershipCollectionIDs = []
        membershipPhotoID = nil
        guard let catalog, let libraryID = selectedLibraryID, let photoID = selectedPhotoID else { return }
        membershipCollectionIDs = Set((try? catalog.collectionIDs(containingPhoto: photoID, inLibrary: libraryID)) ?? [])
        membershipPhotoID = photoID
        membershipSubscription = catalog.observeCollectionIDs(containingPhoto: photoID, inLibrary: libraryID) { [weak self] ids in
            guard let self, self.selectedPhotoID == photoID, self.selectedLibraryID == libraryID else { return }
            self.membershipCollectionIDs = Set(ids)
        }
    }

    /// Relit tout de suite, après une écriture : l'interface n'attend pas l'observation.
    private func refreshMembershipNow() {
        guard let catalog, let libraryID = selectedLibraryID, let photoID = selectedPhotoID else { return }
        if let ids = try? catalog.collectionIDs(containingPhoto: photoID, inLibrary: libraryID) {
            membershipCollectionIDs = Set(ids)
        }
    }

    /// Relit les photos de la collection manuelle affichée et recalcule la grille.
    private func refreshMemberScopeNow() {
        guard let catalog, memberPhotoIDs != nil, let id = activeCollectionID,
              let ids = try? catalog.photoIDs(inCollection: id) else { return }
        memberPhotoIDs = Set(ids)
        recomputeDisplayedPhotos()
    }

    /// « + » de la section et « Nouvelle collection… » du menu d'ajout : ouvre la feuille de nom.
    /// Avec `addingSelectedPhoto`, la photo sélectionnée **à cet instant** est capturée : la collection
    /// sera créée et la contiendra, en une transaction. Sans nom proposé : le champ est vide.
    func beginCreatingManualCollection(addingSelectedPhoto: Bool) {
        guard catalog != nil, let libraryID = selectedLibraryID, collectionDraft == nil else { return }
        let photoID = addingSelectedPhoto ? selectedPhotoID : nil
        if addingSelectedPhoto, photoID == nil { return }
        collectionDraft = CollectionDraft(
            mode: .createManual(libraryID: libraryID, addingPhotoID: photoID), name: "", ruleText: "", message: nil
        )
    }

    /// Affiche une collection manuelle : la grille montre exactement ses photos présentes, dans l'ordre
    /// de la bibliothèque. **Vue exclusive** : le filtre ou la collection intelligente affichés sont remplacés.
    func selectManualCollection(id: Int64) {
        guard let catalog, let libraryID = selectedLibraryID,
              manualCollections.contains(where: { $0.id == id }) else { return }
        let ids: [Int64]
        do {
            ids = try catalog.photoIDs(inCollection: id)
        } catch {
            // Pas de vue à moitié appliquée : la grille reste telle quelle.
            keywordError = AppShellText.collectionDisplayFailed(cause: error.localizedDescription)
            return
        }
        replaceScope(with: .manualCollection(id: id, memberIDs: Set(ids)))
        memberSubscription = catalog.observeMemberPhotoIDs(inCollection: id) { [weak self] ids in
            guard let self, self.selectedLibraryID == libraryID, self.activeCollectionID == id else { return }
            let updated = Set(ids)
            guard updated != self.memberPhotoIDs else { return }
            self.memberPhotoIDs = updated
            self.recomputeDisplayedPhotos()
        }
        closeKeywordList()
    }

    /// Ajoute la photo sélectionnée **au moment de l'appel** à la collection : une photo, aucun doublon,
    /// ni fichier ni décision touchés. La sélection et la vue ne changent pas ; le clavier reste à la grille.
    func addSelectedPhoto(toCollection collectionID: Int64) {
        if actionTargetPhotoIDs().count >= 2 {
            addSelection(toCollection: collectionID)
            return
        }
        guard let catalog, let photoID = selectedPhotoID else { return }
        defer { requestGridFocus() }
        do {
            try catalog.addPhoto(photoID, toCollection: collectionID)
            refreshCollectionsNow()
            refreshMembershipNow()
        } catch let error as CollectionError {
            refreshCollectionsNow()
            keywordError = AppShellText.photoAddToCollectionFailed(cause: CollectionText.message(for: error))
        } catch {
            keywordError = AppShellText.photoAddToCollectionFailed(cause: error.localizedDescription)
        }
    }

    /// Retire la photo sélectionnée de la collection : l'appartenance seulement, ni fichier, ni décision, ni
    /// mots-clés, ni autre collection. Si la collection est **affichée**, la sélection passe à la voisine
    /// (suivante, sinon précédente, sinon aucune) et le clavier revient à la grille ; l'option d'avance
    /// après décision ne s'applique pas. Depuis une autre vue, la sélection ne change pas.
    func removeSelectedPhoto(fromCollection collectionID: Int64) {
        guard let catalog, let photoID = selectedPhotoID else { return }
        let ids = actionTargetPhotoIDs()
        let targets = ids.count >= 2 ? ids : [photoID]
        defer { requestGridFocus() }
        let inActiveView = memberPhotoIDs != nil && activeCollectionID == collectionID
        // La voisine se calcule AVANT l'écriture, sur la grille telle que la personne la voit.
        let neighbor = inActiveView ? neighborID(of: photoID) : nil
        var removed = false
        do {
            for id in targets {
                if try catalog.removePhoto(id, fromCollection: collectionID) == .removed { removed = true }
            }
        } catch let error as CollectionError {
            refreshCollectionsNow()
            keywordError = AppShellText.photoRemoveFromCollectionFailed(cause: CollectionText.message(for: error))
            return
        } catch {
            keywordError = AppShellText.photoRemoveFromCollectionFailed(cause: error.localizedDescription)
            return
        }
        if inActiveView, removed { selectedPhotoID = neighbor }
        if targets.count >= 2, removed {
            let names = targets.compactMap { id in photos.first { $0.id == id }?.fileName }
            notice = CoreModelL10n.capturePairRemovedFromCollection(names)
        }
        refreshCollectionsNow()
        refreshMembershipNow()
        if inActiveView { refreshMemberScopeNow() }
    }

    /// « Retirer de la collection » de la barre : la photo sélectionnée, de la collection affichée.
    func removeSelectedPhotoFromActiveCollection() {
        guard memberPhotoIDs != nil, let id = activeCollectionID, selectedPhotoID != nil else { return }
        removeSelectedPhoto(fromCollection: id)
    }

    /// Photo suivante de la grille affichée, à défaut la précédente, à défaut aucune.
    private func neighborID(of id: Int64) -> Int64? {
        guard let index = displayedPhotos.firstIndex(where: { $0.id == id }) else { return nil }
        if index + 1 < displayedPhotos.count { return displayedPhotos[index + 1].id }
        if index > 0 { return displayedPhotos[index - 1].id }
        return nil
    }

    /// « Oublier » : demande la confirmation ; rien n'est supprimé avant.
    ///
    /// Slice 008 : rien à oublier tant que tous les introuvables **attendent un rapprochement** : leurs
    /// appartenances sont ce qu'un rattachement doit restituer. Aucune confirmation ne s'ouvre alors.
    func requestForgetMissingMembers() {
        guard let manual = activeManualCollection, manual.forgettableCount > 0 else { return }
        let paths = ((try? catalog?.missingMembers(inCollection: manual.id)) ?? [])
            .filter { !$0.awaitsRelocation }
            .map(\.relativePath)
        concernedFilesClause = CoreModelL10n.capturePairFilesConcerned(CapturePairing.coupleBasenames(paths))
        pendingMissingForgetID = manual.id
    }

    func cancelForgetMissingMembers() {
        guard pendingMissingForgetID != nil else { return }
        pendingMissingForgetID = nil
        concernedFilesClause = ""
        requestGridFocus()
    }

    /// Oublie les membres introuvables de la collection, et eux seuls.
    func confirmForgetMissingMembers() {
        guard let catalog, let id = pendingMissingForgetID else { return }
        pendingMissingForgetID = nil
        do {
            try catalog.forgetMissingMembers(inCollection: id)
        } catch CollectionError.notFound {
            // Déjà supprimée : le résultat voulu est atteint.
        } catch {
            keywordError = AppShellText.forgetMissingFailed(cause: error.localizedDescription)
        }
        refreshCollectionsNow()
        requestGridFocus()
    }

    // MARK: - Personnes (slice 006)

    /// Les nombres de la section peuvent encore changer : photos à trouver ou à lire.
    var arePeopleCountsProvisional: Bool { areCollectionCountsProvisional }

    /// Lignes de la section : les personnes de la bibliothèque, plus la personne **affichée** si plus
    /// aucune photo ne porte son nom (elle reste à « 0 » jusqu'à la sortie de sa vue).
    var peopleRows: [LibraryPerson] {
        guard let active = activePerson, !people.contains(where: { $0.nameKey == active.nameKey }) else { return people }
        return LibraryPerson.sort(people + [LibraryPerson(nameKey: active.nameKey, displayName: active.displayName, photoCount: 0)])
    }

    /// Nombre de lignes montrées avant le dépliant.
    static let collapsedPeopleRowCount = 8

    /// Lignes réellement montrées : huit, ou toutes une fois la liste dépliée.
    var visiblePeopleRows: [LibraryPerson] {
        let rows = peopleRows
        return isPeopleListExpanded ? rows : Array(rows.prefix(Self.collapsedPeopleRowCount))
    }

    func togglePeopleList() {
        isPeopleListExpanded.toggle()
        requestGridFocus()
    }

    /// Affiche la vue d'une personne : la grille montre exactement les photos de son nombre.
    /// **Vue exclusive** : le filtre, la collection intelligente ou la collection manuelle affichés
    /// sont remplacés. La sélection est conservée si sa photo est dans la vue. Le clavier reste à la grille.
    func selectPerson(nameKey: String, displayName: String) {
        guard let catalog, let libraryID = selectedLibraryID, !nameKey.isEmpty else { return }
        let ids: [Int64]
        do {
            ids = try catalog.photoIDs(inLibrary: libraryID, withPerson: nameKey)
        } catch {
            // Pas de vue à moitié appliquée : la grille reste telle quelle.
            keywordError = AppShellText.personDisplayFailed(cause: error.localizedDescription)
            return
        }
        let person = ActivePerson(nameKey: nameKey, displayName: people.first { $0.nameKey == nameKey }?.displayName ?? displayName)
        replaceScope(with: .person(person, ids: Set(ids)))
        // La vue reste exacte pendant que la lecture ou une actualisation avance.
        personSubscription = catalog.observePhotoIDs(inLibrary: libraryID, withPerson: nameKey) { [weak self] ids in
            guard let self, self.selectedLibraryID == libraryID, self.activePerson?.nameKey == nameKey else { return }
            let updated = Set(ids)
            guard updated != self.personPhotoIDs else { return }
            self.personPhotoIDs = updated
            self.recomputeDisplayedPhotos()
        }
        closeKeywordList()
    }

    /// « Quitter la personne » : toute la bibliothèque, sélection conservée si sa photo y est (elle y est).
    /// Sans vue de personne, ne fait rien.
    func leavePerson() {
        guard activePerson != nil else { return }
        leaveActiveScope()
    }

    // MARK: - Périodes (slice 007)

    /// L'arbre existe : une année au moins est reconnue dans les dossiers de la bibliothèque affichée.
    var hasPeriodTree: Bool { selectedLibraryID != nil && periodIndex.hasRecognizedYear }

    /// Les nombres de l'arbre peuvent encore changer : photos à trouver ou à lire.
    var arePeriodCountsProvisional: Bool { areCollectionCountsProvisional }

    func isYearExpanded(_ year: Int) -> Bool { expandedYears.contains(year) }

    /// Reconstruit l'arbre depuis `photos`. Une année qui n'a plus de photo sort des années dépliées.
    private func rebuildPeriodIndex() {
        let index = PeriodIndex.build(from: photos)
        periodIndex = index
        let present = Set(index.years.map(\.year))
        if !expandedYears.isSubset(of: present) { expandedYears.formIntersection(present) }
    }

    /// Affiche une période : la grille montre exactement les photos de son nombre. **Vue exclusive** : le
    /// filtre, la collection (intelligente ou manuelle) ou la personne affichés sont remplacés. Aucune requête,
    /// aucun fichier lu, rien d'écrit. La même période déjà affichée : aucun effet. L'année est dépliée.
    func selectPeriod(_ selection: PeriodSelection) {
        guard selectedLibraryID != nil, activePeriod != selection else { return }
        replaceScope(with: .period(selection))
        switch selection {
        case let .year(year), let .yearWithoutMonth(year), let .month(year, _):
            expandedYears.insert(year)
            isPeriodTreeCollapsed = false
        case .outside:
            isPeriodTreeCollapsed = false
        }
        closeKeywordList()
    }

    /// « Toute la bibliothèque » : quitte la période, sélection conservée si sa photo y est (elle y est).
    /// Sans période affichée, ne fait rien.
    func leavePeriod() {
        guard activePeriod != nil else { return }
        leaveActiveScope()
    }

    /// Chevron d'une année : plie ou déplie ses mois. Ne choisit pas de période, ne déplace pas le clavier.
    func toggleYear(_ year: Int) {
        if expandedYears.contains(year) { expandedYears.remove(year) } else { expandedYears.insert(year) }
    }

    /// Chevron de la ligne de la bibliothèque : plie ou déplie tout l'arbre. Ne change pas la vue.
    func togglePeriodTree() {
        isPeriodTreeCollapsed.toggle()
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
        // Une comparaison ou une vue agrandie n'agit jamais sur une ancienne sélection multiple.
        if !isComparing, !isViewerOpen, actionTargetPhotoIDs().count >= 2 {
            decideGroup(action)
            return
        }
        guard let catalog, let photoID = selectedPhotoID else { return }
        // Bouton ou touche, le clavier revient à la grille ; une activation au clavier garde la commande (focus.md).
        let selectionBefore = selectedPhotoID
        defer { returnFocusAfterAction(selectionBefore: selectionBefore) }
        do {
            let result = try catalog.setDecision(action.decision, forPhoto: photoID)
            decisionError = nil
            switch result {
            case .photoNotFound:
                // La photo a disparu entre la sélection et l'action : rien n'est écrit.
                if selectedPhotoID == photoID { selectedPhotoID = nil }
            case .changed:
                noteSuccessfulDecisionWrite()
                schedulePickWrites([photoID])
                if advanceAfterDecision, action != .clear, !isComparing { selectPhoto(after: photoID) }
            case .unchanged:
                noteSuccessfulDecisionWrite()
                if advanceAfterDecision, action != .clear, !isComparing { selectPhoto(after: photoID) }
            }
        } catch {
            // Ni alerte, ni avance, ni changement de l'état affiché : la photo
            // garde la décision que le catalogue contient.
            decisionError = AppShellText.decisionSaveFailed(cause: error.localizedDescription)
        }
    }

    /// Ferme le message d'erreur de décision.
    func dismissDecisionError() {
        decisionError = nil
        requestGridFocus()
    }

    /// Note la photo affichée, ou le groupe quand la grille a au moins deux photos.
    /// Aucune avance. La sélection ne change pas. Une note d'une seule photo
    /// n'enregistre pas d'annulation ; elle retire celle d'un groupe encore proposée.
    func rate(_ stars: PhotoRating?) {
        if !isComparing, !isViewerOpen, actionTargetPhotoIDs().count >= 2 {
            rateGroup(stars)
            return
        }
        guard let catalog, let photoID = selectedPhotoID else { return }
        let selectionBefore = selectedPhotoID
        defer { returnFocusAfterAction(selectionBefore: selectionBefore) }
        do {
            let result: RatingWriteResult
            let valeur: ValeurEcrite?
            if let stars {
                result = try catalog.assignStars(stars, forPhoto: photoID).rating
                valeur = ValeurEcrite(etoiles: stars.value)
            } else if ExternalRatingRules.recordsClear(
                stars: ratings[photoID], clearIdentity: ratingClears[photoID], external: externalNote(for: photoID)
            ) {
                result = try catalog.clearRating(forPhoto: photoID, identity: externalNote(for: photoID).identity)
                valeur = ValeurEcrite(etoiles: nil)
            } else {
                result = try catalog.setRating(nil, forPhoto: photoID)
                valeur = nil
            }
            switch result {
            case .photoNotFound:
                decisionError = AppShellText.notePhotoGone
            case .changed, .unchanged:
                decisionError = nil
                noteSuccessfulDecisionWrite()
                if let valeur {
                    scheduleDirectFileWrite(photoID: photoID, valeur: valeur)
                } else {
                    abandonUnstartedWrites([photoID])
                }
            }
        } catch {
            decisionError = AppShellText.noteSaveFailed
        }
    }

    func performNoteMenuAction(_ action: NoteMenuActionID) {
        switch action {
        case .writeFile, .retryWrite, .resolveWrite:
            writeSelectedFileRating()
        case .cancelWrite:
            restoreSelectedFileRating()
        case .grantFolder:
            grantWriteAccess()
        case .activateWrite:
            activateNotesWriting()
        case .deactivateWrite:
            performNotesWriteMenu()
        case .releaseFileNote, .resolveTake:
            releaseNote()
        case .clearGroupNote:
            rate(nil)
        }
    }

    /// Reprend la note locale déjà enregistrée. Les étoiles d'un JPEG ou d'un HEIC autorisé passent par la file.
    func writeSelectedFileRating() {
        guard let photo = selectedPhoto, selectionCount < 2, let valeur = valeurLocaleEcrite(for: photo.id) else { return }
        scheduleDirectFileWrite(photoID: photo.id, valeur: valeur, askForGrant: false)
    }

    /// Retire une écriture pas commencée, ou restaure ensuite la sauvegarde vérifiée.
    func restoreSelectedFileRating() {
        guard let photo = selectedPhoto, selectionCount < 2 else { return }
        let target = DirectFileTarget(
            assetID: photo.id, relativePath: photo.relativePath, libraryID: photo.libraryId
        )
        let record = fileWrites[photo.id]
        let hasBackup = record?.kind == .verified && record?.backupName != nil && record?.writtenSHA256 != nil
        if hasBackup || directQueue.active == photo.id {
            directQueue.stage(.restore(target))
            startDirectFilePump()
        } else {
            directQueue.dropPendingWrite(photo.id)
        }
    }

    /// Pose l'intention figée. Le panneau accepté pour ce dossier poursuit cette intention.
    /// Annulation ou autre dossier : la note locale reste, rien n'est mis en file.
    @discardableResult
    private func scheduleDirectFileWrite(photoID: Int64, valeur: ValeurEcrite, askForGrant: Bool = true) -> Bool {
        guard let photo = photos.first(where: { $0.id == photoID }) else { return false }
        let ext = photo.fileExtension.lowercased()
        let title = URL(fileURLWithPath: photo.relativePath).lastPathComponent
        guard photo.state == .present else {
            recordDirectFailure(assetID: photo.id, valeur: valeur, reason: .missing, detail: nil, fileName: title)
            return false
        }
        guard RatingFileWrite.extensionEcrivable(ext) else {
            recordDirectFailure(assetID: photo.id, valeur: valeur, reason: .formatRefused, detail: nil, fileName: title)
            return false
        }
        guard let library = libraries.first(where: { $0.id == photo.libraryId }) else { return false }
        guard let target = directTarget(for: photo, library: library) else {
            recordDirectFailure(assetID: photo.id, valeur: valeur, reason: .missing, detail: nil, fileName: title)
            return false
        }
        if sameVerifiedUnchanged(photo.id, valeur: valeur, target: target)
            || sameWriteAlreadyQueued(photo.id, valeur)
            || storedNoteMatchesCurrentFile(photo.id, valeur: valeur, target: target) {
            deferredFileWrites.remove(photo.id)
            return true
        }
        let prepared = prepareWriteAccess(for: library, ask: askForGrant)
        guard prepared.allowed else {
            rememberUnwritten(photo.id, valeur: valeur)
            if prepared.justDeclined, fileWrites[photo.id]?.kind != .verified {
                decisionError = prepared.missingAccess
                    ? FileWriteCopy.blocked(fileName: title, reason: .access, detail: nil)
                    : FileWriteCopy.notesLater
            }
            return false
        }
        if prepared.resumeOthers {
            resumePendingFileWrites(in: library.id, excluding: photo.id)
        }
        deferredFileWrites.remove(photo.id)
        directQueue.stage(.write(target, valeur, fileWriteEpochs.current(photo.id)))
        startDirectFilePump()
        return true
    }

    /// Identité légère au geste. Le condensat du fichier n'est pas calculé ici.
    private func directTarget(for photo: Photo, library: Bibliotheque) -> DirectFileTarget? {
        let root = sessions[library.id]?.url ?? URL(fileURLWithPath: library.lastPath)
        let rootPath = PathNormalization.canonicalPath(of: root)
        let identity = fileObserver.rootIdentity(of: root)
        guard let seen = fileObserver.observe(
            fileAt: root.appendingPathComponent(photo.relativePath), root: identity, at: Date()
        ) else { return nil }
        return DirectFileTarget(
            assetID: photo.id, relativePath: photo.relativePath, libraryID: photo.libraryId,
            rootPath: rootPath, state: photo.state, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt.timeIntervalSince1970,
            fileNo: seen.fileNo, size: seen.size, mtimeNs: seen.mtimeNs
        )
    }

    /// Retire les écritures pas encore remplacées. Une écriture dont les octets
    /// ont déjà été remplacés n'est pas défaite.
    private func abandonUnstartedWrites(_ ids: [Int64]) {
        fileWriteEpochs.bump(ids)
        for id in ids { directQueue.dropPendingWrite(id) }
    }

    private func recordDirectFailure(
        assetID: Int64, valeur: ValeurEcrite?, reason: FileWriteFailure,
        detail: String? = nil, fileName: String? = nil, announce: Bool = true
    ) {
        if let detail { writeDiagnostics[assetID] = detail }
        if announce {
            let name = fileName ?? photos.first { $0.id == assetID }.map {
                URL(fileURLWithPath: $0.relativePath).lastPathComponent
            } ?? AppShellText.defaultPhotoName
            decisionError = FileWriteCopy.blocked(fileName: name, reason: reason, detail: detail ?? writeDiagnostics[assetID])
        }
        guard let catalog else { return }
        try? catalog.recordFileWrite(
            assetID: assetID, kind: .failed, failure: reason,
            stars: valeur?.etoiles, requestedClear: valeur.map { $0.etoiles == nil } ?? false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil,
            adoption: nil, imageToken: nil
        )
    }

    private func applyDirectOutcome(
        _ outcome: DirectFileOutcome, target: DirectFileTarget, valeur: ValeurEcrite?
    ) {
        let grouped = groupWriteLedger != nil
        switch outcome {
        case .skipped:
            break
        case let .refused(reason, detail):
            absorbGroupOutcome(target, reason: reason)
            recordDirectFailure(
                assetID: target.assetID, valeur: valeur, reason: reason,
                detail: visibleDiagnostic(detail, libraryID: target.libraryID), announce: !grouped
            )
        case let .completed(reason, rebase, detail):
            let shown = visibleDiagnostic(detail, libraryID: target.libraryID)
            if let reason {
                absorbGroupOutcome(target, reason: reason)
                if !grouped {
                    decisionError = FileWriteCopy.blocked(
                        fileName: URL(fileURLWithPath: target.relativePath).lastPathComponent,
                        reason: reason, detail: shown
                    )
                }
                if let shown { writeDiagnostics[target.assetID] = shown }
            } else {
                absorbGroupOutcome(target, reason: nil)
                if !grouped { decisionError = nil }
                if let rebase { rebasePendingWrite(from: target, to: rebase) }
            }
        }
        if grouped {
            groupWriteLedger?.pending -= 1
            if groupWriteLedger?.pending ?? 1 <= 0 { publishGroupLedger() }
        }
    }

    /// Un signet d'écriture qui ne s'ouvre plus fait réapparaître le choix de dossier. Le détail technique n'est pas ce marqueur.
    private func visibleDiagnostic(_ detail: String?, libraryID: Int64) -> String? {
        guard detail == DirectFileWriteExecution.unusableWriteGrant else {
            return HEICNoteL10n.localizedDiagnostic(detail) ?? detail
        }
        writeGrantInvalid.insert(libraryID)
        return nil
    }

    /// L'intention suivante, capturée avant ce remplacement, vise encore le fichier produit ici.
    /// Un fichier différent au moment de la relecture n'est pas repris.
    private func rebasePendingWrite(from old: DirectFileTarget, to fresh: DirectFileTarget) {
        guard fileStill(fresh) else { return }
        directQueue.rebasePendingWrite(assetID: old.assetID, from: old, to: fresh)
    }

    private func fileStill(_ target: DirectFileTarget) -> Bool {
        let root = URL(fileURLWithPath: target.rootPath)
        let identity = fileObserver.rootIdentity(of: root)
        guard let seen = fileObserver.observe(
            fileAt: root.appendingPathComponent(target.relativePath), root: identity, at: Date()
        ) else { return false }
        return seen.size == target.size && seen.mtimeNs == target.mtimeNs && seen.fileNo == target.fileNo
    }

    private struct WriteAccessPrep {
        var allowed = false
        var resumeOthers = false
        var justDeclined = false
        var missingAccess = false
    }

    /// Signet d'écriture utilisable, puis accord pour les notes. Le dossier choisi ne vaut pas cet accord.
    private func prepareWriteAccess(for library: Bibliotheque, ask: Bool) -> WriteAccessPrep {
        var current = libraries.first { $0.id == library.id } ?? library
        if current.notesWriteEnabled != true, current.writeBookmark != nil, !writeBookmarkOpens(current) {
            writeGrantInvalid.insert(current.id)
            current = libraries.first { $0.id == library.id } ?? current
        }
        if current.writeBookmark == nil || writeGrantInvalid.contains(current.id) {
            let mayAsk = ask && !writeGrantDeclined.contains(current.id)
            guard mayAsk, offerWriteGrant(for: current) else {
                if mayAsk { writeGrantDeclined.insert(current.id) }
                return WriteAccessPrep(justDeclined: mayAsk, missingAccess: true)
            }
            current = libraries.first { $0.id == library.id } ?? current
        }
        if current.notesWriteEnabled == true {
            return WriteAccessPrep(allowed: true)
        }
        guard current.notesWriteEnabled == nil, ask else {
            return WriteAccessPrep()
        }
        let activate = chooseNotesActivation(current.name)
        requestGridFocus()
        if activate {
            storeNotesChoice(true, libraryID: current.id)
            return WriteAccessPrep(allowed: true, resumeOthers: true)
        }
        storeNotesChoice(false, libraryID: current.id)
        return WriteAccessPrep(justDeclined: true)
    }

    private func storeNotesChoice(_ enabled: Bool, libraryID: Int64) {
        try? catalog?.setNotesWriteEnabled(enabled, forLibrary: libraryID)
        if let listed = try? catalog?.libraries() { libraries = listed }
    }

    /// Active les notes. Un signet absent ou inutilisable demande le dossier tout de suite.
    func activateNotesWriting() {
        guard let library = selectedLibrary else { return }
        writeGrantDeclined.remove(library.id)
        guard claimWriteBookmark(for: library) else { return }
        storeNotesChoice(true, libraryID: library.id)
        resumePendingFileWrites(in: library.id)
    }

    /// Le signet d'écriture s'ouvre, ou le dossier est demandé une fois. Annuler s'arrête là.
    private func claimWriteBookmark(for library: Bibliotheque) -> Bool {
        let current = libraries.first { $0.id == library.id } ?? library
        if writeBookmarkOpens(current) { return true }
        writeGrantInvalid.insert(current.id)
        guard offerWriteGrant(for: current) else {
            writeGrantDeclined.insert(current.id)
            return false
        }
        return libraries.first { $0.id == library.id }?.writeBookmark != nil
    }

    private func writeBookmarkOpens(_ library: Bibliotheque) -> Bool {
        guard let access, let data = library.writeBookmark, !data.isEmpty else { return false }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else { return false }
        session.stop()
        if let listed = try? catalog?.libraries() { libraries = listed }
        writeGrantInvalid.remove(library.id)
        return true
    }

    /// Commande du menu. Désactiver n'efface pas les notes déjà écrites dans les fichiers.
    /// Les remplacements pas encore faits ne démarrent pas et ne reprennent pas.
    func performNotesWriteMenu() {
        guard let library = selectedLibrary else { return }
        if library.notesWriteEnabled == true {
            let ids = pendingNoteWriteIDs(in: library.id)
            for id in ids {
                if let valeur = valeurLocaleEcrite(for: id) { rememberUnwritten(id, valeur: valeur) }
            }
            abandonUnstartedWrites(ids)
            storeNotesChoice(false, libraryID: library.id)
            return
        }
        writeGrantDeclined.remove(library.id)
        guard claimWriteBookmark(for: library) else { return }
        storeNotesChoice(true, libraryID: library.id)
        resumePendingFileWrites(in: library.id)
    }

    /// Écritures de notes encore en file, et celle qui attend avant le remplacement.
    private func pendingNoteWriteIDs(in libraryID: Int64) -> [Int64] {
        var ids: [Int64] = []
        for (id, work) in directQueue.pending {
            if case let .write(target, _, _) = work, target.libraryID == libraryID {
                ids.append(id)
            }
        }
        if let active = directQueue.active,
           photos.first(where: { $0.id == active })?.libraryId == libraryID {
            ids.append(active)
        }
        return ids
    }

    /// Commande du menu. Désactiver n'efface pas `digiKam:PickLabel` déjà écrit.
    func performDecisionsWriteMenu() {
        guard let library = selectedLibrary else { return }
        if library.decisionsWriteEnabled == true {
            abandonUnstartedPickWrites(in: library.id)
            storeDecisionsChoice(false, libraryID: library.id)
            return
        }
        writeGrantDeclined.remove(library.id)
        guard claimWriteBookmark(for: library) else { return }
        storeDecisionsChoice(true, libraryID: library.id)
        resumePendingPickWrites(in: library.id)
    }

    private func storeDecisionsChoice(_ enabled: Bool, libraryID: Int64) {
        try? catalog?.setDecisionsWriteEnabled(enabled, forLibrary: libraryID)
        if let listed = try? catalog?.libraries() { libraries = listed }
    }

    /// Retire les décisions pas encore écrites. Celles déjà remplacées dans le fichier restent.
    private func abandonUnstartedPickWrites(in libraryID: Int64) {
        var ids = pickJobs.compactMap { job -> Int64? in
            guard photos.first(where: { $0.id == job.assetID })?.libraryId == libraryID else { return nil }
            return job.assetID
        }
        if let active = pickInFlight,
           photos.first(where: { $0.id == active })?.libraryId == libraryID {
            ids.append(active)
        }
        pickEpochs.bump(ids)
        let dropped = Set(ids)
        pickJobs.removeAll { dropped.contains($0.assetID) }
    }

    /// Reprend les décisions locales encore à écrire. Les notes ne sont pas concernées.
    private func resumePendingPickWrites(in libraryID: Int64, excluding: Set<Int64> = []) {
        guard libraries.first(where: { $0.id == libraryID })?.decisionsWriteEnabled == true else { return }
        let waiting = (try? catalog?.photosAwaitingPickWrite(inLibrary: libraryID)) ?? []
        let ids = waiting.filter { !excluding.contains($0) }
        guard !ids.isEmpty else { return }
        schedulePickWrites(ids)
    }

    private func offerWriteGrant(for library: Bibliotheque) -> Bool {
        guard let access else { return false }
        FolderPicker.grantContext = (library.name, URL(fileURLWithPath: library.lastPath))
        let url = chooseWriteFolder()
        requestGridFocus()
        guard let url else {
            decisionError = FileWriteCopy.needGrant
            return false
        }
        do {
            _ = try access.grantWrite(for: library, folder: url)
            if let listed = try catalog?.libraries() { libraries = listed }
            decisionError = nil
            writeGrantInvalid.remove(library.id)
            writeGrantDeclined.remove(library.id)
            return true
        } catch CatalogError.writeGrantMismatch {
            decisionError = FileWriteCopy.grantMismatch(libraryName: library.name)
            return false
        } catch {
            decisionError = FileWriteCopy.blocked(fileName: library.name, reason: .access, detail: nil)
            return false
        }
    }

    /// Reprend les notes déjà posées dans Culling. Ne redemande pas de les noter.
    /// Un fichier changé entre-temps, un format fermé ou une structure refusée n'est pas réécrit.
    private func resumePendingFileWrites(in libraryID: Int64, excluding: Int64? = nil) {
        let waiting = fileWrites.filter { id, record in
            guard id != excluding else { return false }
            let retryable = record.kind == .pending
                || deferredFileWrites.contains(id)
                || (record.kind == .failed && FileWriteCopy.retries(record.failureReason))
            guard retryable else { return false }
            guard let photo = photos.first(where: { $0.id == id }), photo.libraryId == libraryID else { return false }
            return photo.state == .present && RatingFileWrite.extensionEcrivable(photo.fileExtension)
        }
        for id in waiting.keys {
            guard let valeur = valeurLocaleEcrite(for: id) else { continue }
            scheduleDirectFileWrite(photoID: id, valeur: valeur, askForGrant: false)
        }
    }

    func retryPendingFileWrites() {
        guard let library = selectedLibrary else { return }
        if library.writeBookmark == nil || writeGrantInvalid.contains(library.id) {
            guard offerWriteGrant(for: library) else { return }
        }
        writeGrantInvalid.remove(library.id)
        let ids = SelectionRules.target(selection, displayed: displayedPhotos.map(\.id))
        for id in ids {
            let record = fileWrites[id]
            let waiting = deferredFileWrites.contains(id)
                || record?.kind == .pending
                || (record?.kind == .failed && FileWriteCopy.retries(record?.failureReason))
            guard waiting, let valeur = valeurLocaleEcrite(for: id) else { continue }
            scheduleDirectFileWrite(photoID: id, valeur: valeur, askForGrant: false)
        }
    }

    private func rememberUnwritten(_ photoID: Int64, valeur: ValeurEcrite) {
        deferredFileWrites.insert(photoID)
        if fileWrites[photoID]?.kind == .verified { return }
        rememberPendingWrite(photoID, valeur: valeur)
    }

    private func rememberPendingWrite(_ photoID: Int64, valeur: ValeurEcrite) {
        try? catalog?.recordFileWrite(
            assetID: photoID, kind: .pending, failure: nil,
            stars: valeur.etoiles, requestedClear: valeur.etoiles == nil,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil,
            adoption: nil, imageToken: nil
        )
    }

    private func scheduleGroupFileWrites(ids: [Int64], valeur: ValeurEcrite, library: Bibliotheque) {
        var ledger = GroupWriteLedger()
        var ready: [(Int64, ValeurEcrite)] = []
        for id in ids {
            guard let photo = photos.first(where: { $0.id == id }) else { continue }
            let title = URL(fileURLWithPath: photo.relativePath).lastPathComponent
            guard photo.state == .present else {
                ledger.missing.append(title)
                recordDirectFailure(assetID: id, valeur: valeur, reason: .missing, announce: false)
                continue
            }
            guard RatingFileWrite.extensionEcrivable(photo.fileExtension) else {
                ledger.unsupported.append(title)
                recordDirectFailure(assetID: id, valeur: valeur, reason: .formatRefused, announce: false)
                continue
            }
            ready.append((id, valeur))
        }
        guard !ready.isEmpty else {
            publishGroupBalance(ledger, keepUndo: groupResult?.undoAvailable ?? false)
            return
        }
        let prepared = prepareWriteAccess(for: library, ask: true)
        guard prepared.allowed else {
            for (id, valeur) in ready { rememberUnwritten(id, valeur: valeur) }
            if prepared.missingAccess { ledger.failed.append((library.name, .access)) }
            publishGroupBalance(ledger, keepUndo: groupResult?.undoAvailable ?? false, retry: prepared.missingAccess)
            return
        }
        groupWriteLedger = ledger
        var queued = 0
        for (id, valeur) in ready where scheduleDirectFileWrite(photoID: id, valeur: valeur, askForGrant: false) {
            queued += 1
        }
        groupWriteLedger?.pending = queued
        if queued == 0 { publishGroupLedger() }
    }

    private func absorbGroupOutcome(_ target: DirectFileTarget, reason: FileWriteFailure?) {
        guard groupWriteLedger != nil else { return }
        let title = URL(fileURLWithPath: target.relativePath).lastPathComponent
        if let reason { groupWriteLedger?.failed.append((title, reason)) }
        else { groupWriteLedger?.written.append(title) }
    }

    private func publishGroupLedger() {
        guard let ledger = groupWriteLedger else { return }
        groupWriteLedger = nil
        publishGroupBalance(ledger, keepUndo: groupResult?.undoAvailable ?? false, retry: ledger.failed.contains { FileWriteCopy.retries($0.1) })
    }

    private func publishGroupBalance(_ ledger: GroupWriteLedger, keepUndo: Bool, retry: Bool = false) {
        let balance = FileWriteCopy.groupBalance(
            written: ledger.written, failed: ledger.failed, unsupported: ledger.unsupported, missing: ledger.missing
        )
        let prefix = groupResult?.text ?? ""
        let text = prefix.isEmpty ? balance : "\(prefix) \(balance)"
        groupResult = GroupResult(text: text, undoAvailable: keepUndo, retryFileWrite: retry)
    }

    private func startDirectFilePump() {
        guard directWritePump == nil else { return }
        fileWriteLaunches += 1
        fileWriteInFlight = true
        directWritePump = Task { await self.drainDirectFileWrites() }
    }

    private func drainDirectFileWrites() async {
        let backups = fileWriteBackups ?? FileWriteBackup.directory()
        while !Task.isCancelled, let work = directQueue.takeNext() {
            switch work {
            case let .write(target, valeur, epoch):
                directValueInFlight[target.assetID] = valeur
                await performDirectWrite(target, valeur: valeur, epoch: epoch, backups: backups)
                directValueInFlight[target.assetID] = nil
            case let .restore(target):
                await performDirectRestore(target, backups: backups)
            }
            directQueue.finish(work.assetID)
        }
        directWritePump = nil
        fileWriteInFlight = false
        if !directQueue.pending.isEmpty, !Task.isCancelled {
            startDirectFilePump()
        }
    }

    private func performDirectWrite(
        _ target: DirectFileTarget, valeur: ValeurEcrite, epoch: UInt64, backups: URL
    ) async {
        guard let catalog, let access else {
            recordDirectFailure(assetID: target.assetID, valeur: valeur, reason: .access)
            return
        }
        guard libraries.first(where: { $0.id == target.libraryID })?.notesWriteEnabled == true else {
            rememberUnwritten(target.assetID, valeur: valeur)
            return
        }
        let observer = fileObserver
        let epochs = fileWriteEpochs
        let outcome = await FileActivitySerializer.shared.run {
            await Task.detached {
                await DirectFileWriteExecution.write(
                    catalog: catalog, access: access, observer: observer, target: target,
                    valeur: valeur, epoch: epoch, epochs: epochs, backups: backups
                )
            }.value
        }
        applyDirectOutcome(outcome, target: target, valeur: valeur)
    }

    private func performDirectRestore(_ target: DirectFileTarget, backups: URL) async {
        guard let catalog, let access else {
            decisionError = FileWriteCopy.failed(.access)
            return
        }
        let observer = fileObserver
        let outcome = await FileActivitySerializer.shared.run {
            await Task.detached {
                await DirectFileWriteExecution.restore(
                    catalog: catalog, access: access, observer: observer,
                    target: target, backups: backups
                )
            }.value
        }
        applyDirectOutcome(outcome, target: target, valeur: nil)
    }

    /// Choix explicite du dossier déjà parcouru. Le signet de lecture reste en place.
    func grantWriteAccess() {
        guard let access, let library = selectedLibrary else { return }
        FolderPicker.grantContext = (library.name, URL(fileURLWithPath: library.lastPath))
        let url = chooseWriteFolder()
        requestGridFocus()
        guard let url else { return }
        do {
            _ = try access.grantWrite(for: library, folder: url)
            if let listed = try catalog?.libraries() { libraries = listed }
            decisionError = nil
            writeGrantDeclined.remove(library.id)
            writeGrantInvalid.remove(library.id)
        } catch CatalogError.writeGrantMismatch {
            decisionError = FileWriteCopy.grantMismatch(libraryName: library.name)
        } catch {
            decisionError = FileWriteCopy.blocked(fileName: library.name, reason: .access, detail: nil)
        }
    }

    private func valeurLocaleEcrite(for photoID: Int64) -> ValeurEcrite? {
        if let stars = ratings[photoID] { return ValeurEcrite(etoiles: stars.value) }
        if ratingClears[photoID] != nil { return ValeurEcrite(etoiles: nil) }
        return nil
    }

    /// Abandonne l'intention Culling. Aucun fichier n'est modifié.
    func releaseNote() {
        if !isComparing, !isViewerOpen, actionTargetPhotoIDs().count >= 2 {
            releaseGroup()
            return
        }
        guard let catalog, let photoID = selectedPhotoID else { return }
        defer { requestGridFocus() }
        do {
            let result = try catalog.releaseRatings([photoID])
            if result.missing.contains(photoID), result.changed.isEmpty {
                decisionError = AppShellText.notePhotoGone
            } else {
                decisionError = nil
                noteSuccessfulDecisionWrite()
                abandonUnstartedWrites([photoID])
            }
        } catch {
            decisionError = AppShellText.noteSaveFailed
        }
    }

    func applyNoteFilter(_ choice: NoteFilterChoice) {
        guard selectedLibraryID != nil else { return }
        closeKeywordList()
        replaceScope(with: .note(choice))
    }

    func clearNoteFilter() {
        guard activeNoteFilter != nil else { return }
        leaveActiveScope()
    }

    private func noteSourcesChanged() {
        guard displayDependsOnNotes else { return }
        recomputeDisplayedPhotos()
    }

    /// Les deux notes normalisées concordent, mais l'accord enregistré dit encore le contraire.
    /// On le recalcule sans relire ni réécrire le fichier. Une note locale encore différente reste en attente.
    private func settleAgreedNotes() {
        guard let catalog, !settlingNotes else { return }
        let ids = fileRatings.keys.filter(agreedButNotRecorded)
        guard !ids.isEmpty else { return }
        settlingNotes = true
        defer { settlingNotes = false }
        for id in ids {
            try? catalog.reconcileCurrentRating(forPhoto: id)
        }
    }

    private func agreedButNotRecorded(_ id: Int64) -> Bool {
        switch ratingSync[id]?.relation {
        case .conflict, .needsWrite: break
        default: return false
        }
        guard let read = fileRatings[id], !ExternalRatingRules.sourcesContradict(read) else { return false }
        let external = ExternalRatingRules.external(from: read)
        if external.review != nil || external.failed { return false }
        if let stars = ratings[id]?.value { return external.token == .stars(stars) }
        if ratingClears[id] != nil { return external.token == .absent || external.token == .zero }
        return false
    }

    private func externalNote(for photoID: Int64) -> ExternalNote {
        fileRatings[photoID].map(ExternalRatingRules.external(from:)) ?? .none
    }

    private func releaseGroup() {
        guard let catalog else { return }
        let ids = actionTargetPhotoIDs()
        guard ids.count >= 2 else { return }
        armCoupleWriteReport(ids)
        beforeGroupWrite?()
        let selectionBefore = selectedPhotoID
        defer { returnFocusAfterAction(selectionBefore: selectionBefore) }
        do {
            let result = try catalog.releaseRatings(ids)
            decisionError = nil
            abandonUnstartedWrites(ids)
            if result.changed.isEmpty {
                expireGroupUndo()
            } else {
                noteSuccessfulDecisionWrite()
                registerGroupRatingUndo(stars: nil, previous: result.previous, decisions: [])
            }
            groupResult = GroupResult(
                text: AppShellText.releaseRatingGroupResult(changed: result.changed.count),
                undoAvailable: !result.changed.isEmpty
            )
        } catch {
            decisionError = RatingText.groupError(count: ids.count)
        }
    }

    /// Note la cible copiée au déclenchement. Aucune avance.
    func rateGroup(_ stars: PhotoRating?) {
        guard let catalog else { return }
        let ids = actionTargetPhotoIDs()
        guard ids.count >= 2 else { return }
        armCoupleWriteReport(ids)
        beforeGroupWrite?()
        let selectionBefore = selectedPhotoID
        defer { returnFocusAfterAction(selectionBefore: selectionBefore) }
        do {
            let result: GroupRatingResult
            var keptDecisions: [PreviousDecision] = []
            if let stars {
                let assignment = try catalog.assignStars(ids.map { RatingChange(photoID: $0, stars: stars) })
                result = assignment.ratings
                keptDecisions = assignment.decisions
            } else {
                let requests = ids.compactMap { id -> (photoID: Int64, identity: String)? in
                    let external = externalNote(for: id)
                    guard ExternalRatingRules.recordsClear(
                        stars: ratings[id], clearIdentity: ratingClears[id], external: external
                    ) else { return nil }
                    return (id, external.identity)
                }
                result = try catalog.clearRatings(requests)
            }
            decisionError = nil
            abandonUnstartedWrites(ids)
            let decisionIDs = Set(keptDecisions.map(\.photoID))
            let changedCount = result.changed.count + decisionIDs.subtracting(result.changed).count
            let alreadyCount = result.unchanged.filter { !decisionIDs.contains($0) }.count
            if result.changed.isEmpty, keptDecisions.isEmpty {
                expireGroupUndo()
            } else {
                noteSuccessfulDecisionWrite()
                registerGroupRatingUndo(stars: stars, previous: result.previous, decisions: keptDecisions)
            }
            groupResult = GroupResult(
                text: RatingText.groupResult(
                    stars: stars, total: ids.count, changed: changedCount,
                    already: alreadyCount, missing: result.missing.count
                ),
                undoAvailable: !result.changed.isEmpty || !keptDecisions.isEmpty
            )
            if let library = selectedLibrary, let valeur = ValeurEcrite(etoiles: stars?.value) {
                scheduleGroupFileWrites(
                    ids: result.changed + result.unchanged, valeur: valeur, library: library
                )
            }
        } catch {
            decisionError = RatingText.groupError(count: ids.count)
        }
    }

    /// Sélectionne la photo qui suit `id` dans la grille **affichée** (jamais une
    /// photo masquée par le filtre). Ne fait
    /// rien si la sélection a quitté `id` entre-temps ou si `id` est la dernière.
    private func selectPhoto(after id: Int64) {
        guard selectedPhotoID == id,
              let index = displayedPhotos.firstIndex(where: { $0.id == id }),
              index + 1 < displayedPhotos.count
        else { return }
        selectedPhotoID = displayedPhotos[index + 1].id
    }

    // MARK: - Vue agrandie (slice 009)

    /// Ouvre la vue agrandie sur la photo sélectionnée. Sans effet sans sélection dans la grille affichée, ou si elle
    /// est déjà ouverte. Le geste (Espace, double-clic) a déjà passé la garde du clavier.
    func openViewer() {
        if selectionCount >= 2 { reduceSelectionToPrimary() }
        guard !isViewerOpen, let id = selectedPhotoID, displayedPhotos.contains(where: { $0.id == id }) else { return }
        isViewerOpen = true
        syncViewer()
        syncFilterPanelWithSurface()
    }

    /// Ferme la vue agrandie : demandes annulées, images libérées, clavier rendu à la grille. La sélection est
    /// celle de la dernière photo vue. Sans effet si elle est fermée.
    func closeViewer() {
        guard isViewerOpen else { return }
        isViewerOpen = false
        viewer.close()
        syncFilterPanelWithSurface()
        requestGridFocus()
    }

    /// Photo précédente (`-1`) ou suivante (`+1`) **de la grille affichée** ; s'arrête aux extrémités. La sélection
    /// suit, la vue agrandie s'ouvre sur la nouvelle photo en mode ajusté.
    func stepViewer(_ delta: Int) {
        guard isViewerOpen, let id = selectedPhotoID,
              let index = displayedPhotos.firstIndex(where: { $0.id == id })
        else { return }
        let target = index + delta
        guard displayedPhotos.indices.contains(target) else { return }
        selectedPhotoID = displayedPhotos[target].id
    }

    /// Position de la photo sélectionnée dans la grille affichée (à partir de 1), et nombre de photos affichées.
    var viewerPosition: (position: Int, count: Int)? {
        guard let id = selectedPhotoID, let index = displayedPhotos.firstIndex(where: { $0.id == id }) else { return nil }
        return (index + 1, displayedPhotos.count)
    }

    /// Aligne le contrôleur de la vue agrandie sur la sélection (idempotent : sans changement, rien ne se passe).
    func syncViewer() {
        guard isViewerOpen else { return }
        let shown = selectedPhotoID.flatMap { consultedFile(forEntry: $0) } ?? selectedPhoto
        viewer.show(photo: shown, library: selectedLibrary, root: selectedRoot)
    }

    // MARK: - Comparaison de deux photos (slice 010)

    /// `C` : marque la photo sélectionnée, retire la marque, ou ouvre la comparaison (`ComparePairRules.markAction`).
    /// Le geste a déjà passé la garde du clavier. Sans effet pendant la comparaison, sans photo sélectionnée dans la
    /// grille affichée, ou si la marque n'a plus de photo dans la grille.
    func markOrCompare() {
        guard selectionCount < 2 else { return }
        guard !isComparing, let id = selectedPhotoID, displayedPhotos.contains(where: { $0.id == id }) else { return }
        switch ComparePairRules.markAction(mark: compareMark, selected: id) {
        case let .mark(photo):
            compareMark = photo
        case .unmark:
            compareMark = nil
        case let .open(left, right):
            openComparison(left: left, right: right)
        }
    }

    /// Échap dans la grille : retire la marque, s'il y en a une ; sinon rien.
    @discardableResult
    func cancelCompareMark() -> Bool {
        guard compareMark != nil, !isComparing else { return false }
        compareMark = nil
        return true
    }

    /// Ouvre la comparaison (photo marquée à gauche, seconde photo à droite et **active**). Les deux photos doivent
    /// être **différentes** et dans la grille affichée. La vue agrandie, si elle était ouverte, est fermée.
    private func openComparison(left: Int64, right: Int64) {
        guard left != right,
              let leftPhoto = consultedFile(forEntry: left) ?? displayedPhotos.first(where: { $0.id == left }),
              let rightPhoto = consultedFile(forEntry: right) ?? displayedPhotos.first(where: { $0.id == right })
        else {
            compareMark = nil
            return
        }
        compareMark = nil
        if isViewerOpen {
            isViewerOpen = false
            viewer.close()
        }
        comparison.open(leftPhoto: leftPhoto, rightPhoto: rightPhoto, library: selectedLibrary, root: selectedRoot)
        isComparing = true
        syncFilterPanelWithSurface()
        // C2 : la photo active (la seconde) est la photo sélectionnée.
        if selectedPhotoID != right { selectedPhotoID = right }
        requestGridFocus()
    }

    /// Ferme la comparaison : demandes annulées, images et billets libérés, clavier rendu à la grille. **La photo
    /// active reste sélectionnée** (C2) et la grille la montre. Sans effet si elle est fermée.
    func closeComparison() {
        guard isComparing else { return }
        isComparing = false
        comparison.close()
        syncFilterPanelWithSurface()
        requestGridFocus()
    }

    /// Rend `pane` actif (Tab, clic) : **aucune image ne bouge**, la sélection suit (C2). Sans effet pour un volet
    /// dont la photo n'est plus dans la liste.
    func activateComparisonPane(_ pane: ViewerPane) {
        guard isComparing, comparison.activate(pane), let id = comparison.photoID(of: pane) else { return }
        let entryID = entryIdentity(forFile: id)
        if selectedPhotoID != entryID { selectedPhotoID = entryID }
        requestGridFocus()
    }

    /// Tab / Maj + Tab : l'autre volet devient actif.
    func switchComparisonPane() {
        guard isComparing else { return }
        activateComparisonPane(comparison.active.other)
    }

    /// ← / → : remplace la photo **active** par la précédente (`-1`) ou la suivante (`+1`) de la grille affichée, en
    /// **sautant** la photo de l'autre volet ; s'arrête aux extrémités. S'il n'y a aucune autre photo, **rien ne se
    /// passe** : jamais la photo de l'autre volet en double. L'autre volet n'est pas touché.
    func stepComparison(_ delta: Int) {
        guard isComparing, let activeFile = comparison.activePhotoID,
              let otherFile = comparison.photoID(of: comparison.active.other)
        else { return }
        let activeID = entryIdentity(forFile: activeFile)
        let otherID = entryIdentity(forFile: otherFile)
        guard let targetID = ComparePairRules.neighbour(
            of: activeID, other: otherID, in: displayedPhotos.map(\.id), step: delta
        ), let photo = consultedFile(forEntry: targetID) ?? displayedPhotos.first(where: { $0.id == targetID })
        else { return }
        comparison.replaceActive(with: photo, library: selectedLibrary, root: selectedRoot)
        if selectedPhotoID != targetID { selectedPhotoID = targetID }
    }

    /// Position (à partir de 1) de la photo d'un volet dans la grille affichée, et nombre de photos affichées.
    func comparisonPosition(of pane: ViewerPane) -> (position: Int, count: Int)? {
        guard let id = comparison.photoID(of: pane) else { return nil }
        let entryID = entryIdentity(forFile: id)
        guard let index = displayedPhotos.firstIndex(where: { $0.id == entryID }) else { return nil }
        return (index + 1, displayedPhotos.count)
    }

    func photo(withID id: Int64?) -> Photo? {
        guard let id else { return nil }
        return photos.first { $0.id == id }
    }

    /// La photo marquée, si elle est toujours dans la grille affichée.
    var markedPhoto: Photo? {
        guard let compareMark else { return nil }
        return displayedPhotos.first { $0.id == compareMark }
    }

    /// Aligne les volets sur l'état des photos (idempotent), comme `syncViewer`.
    func syncComparison() {
        guard isComparing else { return }
        comparison.sync(photo: { [photos] id in photos.first { $0.id == id } }, library: selectedLibrary, root: selectedRoot)
    }

    /// La sélection a changé **sans passer par la comparaison** : règle pure de `ComparePairRules`.
    private func applyExternalSelectionToComparison() {
        guard let leftFile = comparison.photoID(of: .left), let rightFile = comparison.photoID(of: .right) else { return }
        let left = entryIdentity(forFile: leftFile)
        let right = entryIdentity(forFile: rightFile)
        switch ComparePairRules.afterExternalSelection(
            newID: selectedPhotoID, left: left, right: right, active: comparison.active
        ) {
        case .none:
            break
        case .close:
            closeComparison()
        case let .activate(pane):
            comparison.activate(pane)
        case let .replace(_, id):
            guard let photo = consultedFile(forEntry: id) ?? displayedPhotos.first(where: { $0.id == id }) else { return }
            comparison.replaceActive(with: photo, library: selectedLibrary, root: selectedRoot)
        }
    }

    /// La grille affichée a été recalculée : la marque qui n'y est plus est effacée ; le volet inactif dont la photo
    /// n'y est plus le dit. La photo **active** retirée vide la sélection et ferme la comparaison (règle existante).
    private func syncComparisonAfterGridChange() {
        var ids = Set(displayedPhotos.map(\.id))
        for entry in browseEntries where ids.contains(entry.identity) {
            ids.formUnion(entry.memberIDs)
        }
        if let mark = compareMark, !ids.contains(mark) { compareMark = nil }
        comparison.updateRemoved(displayedIDs: ids)
    }

    /// Change l'option « Avance automatique » (geste de la personne) et la mémorise. Le clavier revient à la grille :
    /// un clic sur l'interrupteur ne doit pas priver les raccourcis de leur focus. Une activation au clavier depuis
    /// l'inspecteur (`performInspectorSetting`) laisse le focus sur l'interrupteur (specs/040, contracts/focus.md, F10).
    func setAdvanceAfterDecision(_ value: Bool) {
        advanceAfterDecision = value
        preferences.set(value, forKey: Self.advancePreferenceKey)
        if !keepsInspectorFocus { requestGridFocus() }
    }

    /// Coupe ou reprend le calcul à la sélection. Les lectures déjà enregistrées restent.
    /// Une demande explicite en cours n'est pas annulée.
    func setAutomaticTechnicalReading(_ enabled: Bool) {
        automaticTechnicalReading = enabled
        preferences.set(enabled, forKey: TechnicalAutomaticRules.preferenceKey)
        if enabled {
            automaticSuppressedID = nil
            scheduleAutomaticReading()
        } else {
            clearAutomaticWait()
            if technicalJobIsAutomatic, technicalJob?.phase == .running {
                technicalGate?.cancel()
                technicalJob?.phase = .cancelled
            }
        }
        if !keepsInspectorFocus { requestGridFocus() }
    }

    /// Réessaie d'ouvrir le dossier (disque rebranché, dossier remis en place).
    /// Geste explicite : les fichiers dont la lecture des mots-clés avait échoué sont retentés.
    func retry(libraryID: Int64) {
        select(libraryID: libraryID, restart: true, retryUnreadable: true)
    }

    private func refreshAccessAndDiscover(libraryID: Int64, retryUnreadable: Bool, kind: LibraryRunKind) {
        guard let catalog, let access, let library = try? catalog.library(id: libraryID) else { return }
        let scope = WorkScope()
        self.scope = scope
        activeRun = kind
        refreshReport = nil
        relocationNotice = nil
        discovery = .running(found: 0)
        cancelSemanticAutoStartSchedule()
        let observer = fileObserver
        let bypassSuspectGuard = bypassSuspectGuardOnce
        bypassSuspectGuardOnce = false
        let model = self
        let indexer = makeKeywordIndexer(catalog)
        scope.launch(priority: .userInitiated) {
            func run() async {
                var session: FolderSession? = await model.currentSession(libraryID)
                if session == nil || library.state != .online {
                    session = try? access.reopen(library)
                    await model.store(session, for: libraryID)
                }
                guard let session, !Task.isCancelled else {
                    await model.discoveryEnded(libraryID: libraryID, scope: scope)
                    return
                }
                let result = await LibraryDiscovery(
                    catalog: catalog, observer: observer, bypassesSuspectFolderGuard: bypassSuspectGuard
                ).runReporting(
                    library: library, root: session.url
                ) { found in
                    Task { @MainActor in model.discoveryProgress(found, libraryID: libraryID, scope: scope) }
                }
                // La grille est déjà complète : la lecture des mots-clés vient après et ne la retient pas.
                await model.discoveryEnded(
                    libraryID: libraryID, scope: scope, outcome: result.outcome, relocation: result.relocation
                )
                guard case .completed = result.outcome, !Task.isCancelled else { return }
                let forcePick = kind == .refresh
                scope.launch(priority: .utility) {
                    await model.runPickSync(
                        libraryID: libraryID, root: session.url, force: forcePick, scope: scope
                    )
                }
                await model.keywordIndexingStarted(libraryID: libraryID, scope: scope)
                let throttle = ProgressThrottle()
                let outcome = await indexer.run(
                    library: library, root: session.url, sidecarFiles: result.sidecars, retryUnreadable: retryUnreadable
                ) { done, total in
                    guard throttle.shouldReport(done: done, total: total) else { return }
                    Task { @MainActor in model.keywordProgress(done: done, total: total, libraryID: libraryID, scope: scope) }
                }
                await model.keywordIndexingEnded(libraryID: libraryID, outcome: outcome, scope: scope)
            }
            await run()
            await model.runFinished(libraryID: libraryID, scope: scope)
        }
    }

    /// Tous les rappels d'une découverte ou d'une lecture vérifient la portée de
    /// travail : un résultat d'une lecture arrêtée par un changement de bibliothèque
    /// ou une relance, reçu après coup ou dans le désordre, ne peut rien changer à
    /// l'état de la suivante.
    private func keywordIndexingStarted(libraryID: Int64, scope: WorkScope) {
        guard libraryID == selectedLibraryID, self.scope === scope else { return }
        keywordIndexing = .running(done: 0, total: 0)
    }

    private func keywordProgress(done: Int, total: Int, libraryID: Int64, scope: WorkScope) {
        guard libraryID == selectedLibraryID, self.scope === scope, case .running = keywordIndexing else { return }
        keywordIndexing = .running(done: done, total: total)
    }

    private func keywordIndexingEnded(libraryID: Int64, outcome: KeywordIndexOutcome, scope: WorkScope) {
        guard libraryID == selectedLibraryID, self.scope === scope else { return }
        keywordIndexing = .idle
        switch outcome {
        case let .completed(read, failed, notReread):
            // Une lecture qui va au bout rend les données à jour, sauf pour les photos
            // dont le fichier n'était plus là : leurs mots-clés datent d'avant.
            keywordFreshness = notReread > 0 ? .stale(.filesNotReread(notReread)) : .current
            if activeRun == .refresh {
                refreshReport = KeywordRefreshReport(reread: read, unreadablePhotos: failed, notReread: notReread)
            }
        case let .catalogFailed(read, message):
            keywordFreshness = .stale(.readStopped(read: read))
            keywordError = AppShellText.keywordReadStopped(message: message, read: read)
        case .cancelled:
            // Arrêtée avant la fin : ce qui est affiché peut dater d'avant.
            keywordFreshness = .stale(.readStopped(read: 0))
        }
        semanticAutoStartNoteDiscoveryOrKeywordsEnded()
    }

    /// Fin de la tâche de lecture de cette portée, quelle que soit la sortie
    /// (dossier introuvable, découverte échouée, lecture finie ou arrêtée).
    private func runFinished(libraryID: Int64, scope: WorkScope) {
        guard libraryID == selectedLibraryID, self.scope === scope else { return }
        activeRun = nil
    }

    private func currentSession(_ id: Int64) -> FolderSession? { sessions[id] }

    private func store(_ session: FolderSession?, for id: Int64) {
        sessions[id]?.stop()
        sessions[id] = session
    }

    private func discoveryProgress(_ found: Int, libraryID: Int64, scope: WorkScope) {
        guard libraryID == selectedLibraryID, self.scope === scope, case .running = discovery else { return }
        discovery = .running(found: found)
        if filterSearchMode == .content, semanticRunToken != nil {
            refreshContentSearchPanelPresentation()
        }
    }

    /// `outcome` vaut nil quand le dossier n'a pas pu être ouvert : rien n'a été comparé ni relu.
    private func discoveryEnded(
        libraryID: Int64, scope: WorkScope, outcome: DiscoveryOutcome? = nil, relocation: RelocationSummary = .none
    ) {
        guard libraryID == selectedLibraryID, self.scope === scope else { return }
        if case .cancelled = outcome { return }
        discovery = .idle
        switch outcome {
        case nil:
            let state = (try? catalog?.library(id: libraryID))?.state ?? .missing
            keywordFreshness = .stale(.libraryUnavailable(state == .online ? .missing : state))
        case let .unavailable(state):
            keywordFreshness = .stale(.libraryUnavailable(state))
            cancelSemanticIndexing(keepingModelReadiness: true)
            cancelSemanticAutoStartSchedule()
        case let .failed(reason):
            let message = ContentSearchL10n.discoveryFailureMessage(reason)
            keywordFreshness = .stale(.discoveryFailed(message))
            notice = AppShellText.discoveryFailed(message: message)
        case .completed:
            relocationNotice = RelocationNotice(relocation)
            refreshRelocationProposals()
            recomputeDisplayedPhotos()
        case .cancelled:
            break
        }
        semanticAutoStartNoteDiscoveryOrKeywordsEnded()
    }

    // MARK: - Sélection multiple

    /// Porte unique. Une écriture directe de `selectedPhotoID` ne passe pas ici : elle ramène à une seule photo.
    func applySelection(_ state: SelectionState) {
        isApplyingSelection = true
        defer { isApplyingSelection = false }
        selection = state
        let primary = state.primary
        if selectedPhotoID != primary { selectedPhotoID = primary }
    }

    func applySelectionGesture(_ gesture: SelectionGesture) {
        applySelection(SelectionRules.apply(gesture, to: selection, displayed: displayedPhotos.map(\.id)))
    }

    func selectAllDisplayed() {
        applySelection(SelectionRules.apply(.selectAll, to: selection, displayed: displayedPhotos.map(\.id)))
    }

    func reduceSelectionToPrimary() {
        applySelection(SelectionRules.apply(.collapse, to: selection, displayed: displayedPhotos.map(\.id)))
    }

    /// Décision sur la cible copiée au déclenchement. Aucune avance. La sélection ne bouge pas.
    func decideGroup(_ action: DecisionAction) {
        guard let catalog else { return }
        let ids = actionTargetPhotoIDs()
        guard ids.count >= 2 else { return }
        disarmCoupleWriteReport()
        beforeGroupWrite?()
        let selectionBefore = selectedPhotoID
        defer { returnFocusAfterAction(selectionBefore: selectionBefore) }
        do {
            let result = try catalog.setDecisions(ids.map { DecisionChange(photoID: $0, decision: action.decision) })
            decisionError = nil
            if result.changed.isEmpty {
                expireGroupUndo()
            } else {
                noteSuccessfulDecisionWrite()
                registerGroupUndo(action: action, previous: result.previous)
                schedulePickWrites(result.changed)
            }
            groupResult = GroupResult(
                text: GroupActionText.decisionResult(
                    action: action, total: ids.count, changed: result.changed.count,
                    already: result.unchanged.count, missing: result.missing.count
                ),
                undoAvailable: !result.changed.isEmpty
            )
        } catch {
            decisionError = GroupActionText.decisionError(cause: error.localizedDescription, count: ids.count)
        }
    }

    // MARK: - Glisser vers une collection

    func photoDropChrome(manualID: Int64) -> PhotoDropChrome {
        if case let .accept(id) = photoDropCue, id == manualID { return .accept }
        return .none
    }

    func photoDropChrome(smartID: Int64) -> PhotoDropChrome {
        if case let .refuseSmart(id) = photoDropCue, id == smartID { return .refuse }
        return .none
    }

    func manualCollectionID(named name: String) -> Int64? {
        manualCollections.first { $0.collection.name == name }?.id
    }

    func smartCollectionID(named name: String) -> Int64? {
        collections.first { $0.collection.name == name }?.id
    }

    /// Fige les photos transportées. N'écrit rien.
    func beginPhotoDrag(_ payload: PhotoDrag.Payload) {
        guard !payload.photoIDs.isEmpty else { return }
        let ids = BrowsePublication.expand(payload.photoIDs, entries: browseEntries)
        let frozen = PhotoDrag.Payload(libraryID: payload.libraryID, photoIDs: ids)
        draggedPhotos = frozen
        photoDragCount = frozen.photoIDs.count
        photoDropCue = nil
    }

    /// Fin du glissement sans dépôt, ou après le dépôt. N'écrit rien.
    func finishPhotoDrag() {
        guard draggedPhotos != nil || photoDragCount != nil || photoDropCue != nil else { return }
        draggedPhotos = nil
        photoDragCount = nil
        photoDropCue = nil
    }

    func clearPhotoDropTarget() {
        guard photoDropCue != nil else { return }
        photoDropCue = nil
    }

    /// Surbrillance selon la ligne sous le pointeur. Une collection d'une autre bibliothèque est refusée.
    func setPhotoDropTarget(_ target: PhotoDropTarget) {
        guard let payload = draggedPhotos else {
            photoDropCue = nil
            return
        }
        switch target {
        case let .manual(id):
            if manualCollections.contains(where: {
                $0.id == id && $0.collection.libraryID == payload.libraryID && payload.libraryID == selectedLibraryID
            }) {
                photoDropCue = .accept(id)
            } else {
                photoDropCue = .refuseIncompatible
            }
        case let .smart(id):
            photoDropCue = .refuseSmart(id)
        case .none:
            photoDropCue = .refuseIncompatible
        }
    }

    /// Dépose les photos figées dans une collection manuelle de la même bibliothèque.
    /// Ajout : les appartenances précédentes restent. Un échec n'écrit rien et n'est pas annoncé comme une réussite.
    @discardableResult
    func dropDraggedPhotos(on collectionID: Int64) -> Bool {
        guard let payload = draggedPhotos, let catalog else { return false }
        guard payload.libraryID == selectedLibraryID,
              let summary = manualCollections.first(where: { $0.id == collectionID }),
              summary.collection.kind == .manual,
              summary.collection.libraryID == payload.libraryID
        else {
            groupResult = GroupResult(text: PhotoDragText.incompatibleRefusal, undoAvailable: false)
            finishPhotoDrag()
            return false
        }
        let name = summary.collection.name
        let ids = payload.photoIDs
        defer {
            finishPhotoDrag()
            requestGridFocus()
        }
        beforeGroupWrite?()
        do {
            let result = try catalog.addPhotos(ids, toCollection: collectionID)
            refreshCollectionsNow()
            refreshMembershipNow()
            if memberPhotoIDs != nil, activeCollectionID == collectionID { refreshMemberScopeNow() }
            groupResult = GroupResult(
                text: GroupActionText.addResult(
                    name: name, total: ids.count, added: result.added.count,
                    already: result.alreadyMember.count, missing: result.missing.count
                ) + CoreModelL10n.capturePairFilesConcerned(coupleFileNames(in: ids)),
                undoAvailable: false
            )
            return true
        } catch let error as CollectionError {
            refreshCollectionsNow()
            groupResult = GroupResult(
                text: GroupActionText.addError(cause: CollectionText.message(for: error)),
                undoAvailable: false
            )
            return false
        } catch {
            refreshCollectionsNow()
            groupResult = GroupResult(
                text: GroupActionText.addError(cause: error.localizedDescription),
                undoAvailable: false
            )
            return false
        }
    }

    /// Dépôt refusé (collection intelligente ou zone incompatible). Aucune appartenance n'est écrite.
    func refusePhotoDrop(_ target: PhotoDropTarget) {
        guard draggedPhotos != nil else { return }
        let text: String
        switch target {
        case .smart: text = PhotoDragText.smartRefusal
        case .manual, .none: text = PhotoDragText.incompatibleRefusal
        }
        groupResult = GroupResult(text: text, undoAvailable: false)
        finishPhotoDrag()
    }

    /// Ajoute la cible copiée à une collection manuelle. Ni la sélection ni la vue ne changent.
    func addSelection(toCollection collectionID: Int64) {
        guard let catalog else { return }
        let ids = actionTargetPhotoIDs()
        guard ids.count >= 2 else { return }
        let name = manualCollections.first { $0.id == collectionID }?.collection.name ?? ""
        beforeGroupWrite?()
        let selectionBefore = selectedPhotoID
        defer { returnFocusAfterAction(selectionBefore: selectionBefore) }
        do {
            let result = try catalog.addPhotos(ids, toCollection: collectionID)
            refreshCollectionsNow()
            groupResult = GroupResult(
                text: GroupActionText.addResult(
                    name: name, total: ids.count, added: result.added.count,
                    already: result.alreadyMember.count, missing: result.missing.count
                ) + CoreModelL10n.capturePairFilesConcerned(coupleFileNames(in: ids)),
                undoAvailable: false
            )
        } catch let error as CollectionError {
            refreshCollectionsNow()
            groupResult = GroupResult(
                text: GroupActionText.addError(cause: CollectionText.message(for: error)),
                undoAvailable: false
            )
        } catch {
            groupResult = GroupResult(
                text: GroupActionText.addError(cause: error.localizedDescription),
                undoAvailable: false
            )
        }
    }

    func dismissGroupResult() {
        groupResult = nil
        expireGroupUndo()
        requestGridFocus()
    }

    /// Restaure les décisions d'avant le groupe. Refuse sans écrire si une décision a été enregistrée depuis.
    func performGroupUndo() {
        guard let pending = pendingGroupUndo, pending.revision == decisionRevision, let catalog else {
            expireGroupUndo()
            return
        }
        switch pending {
        case let .decision(_, previous, _):
            let changes = previous.map { DecisionChange(photoID: $0.photoID, decision: $0.decision) }
            do {
                let result = try catalog.setDecisions(changes)
                decisionRevision += 1
                pendingGroupUndo = nil
                decisionError = nil
                groupResult = GroupResult(
                    text: GroupActionText.restored(count: result.changed.count, missing: result.missing.count),
                    undoAvailable: false
                )
                schedulePickWrites(result.changed)
                requestGridFocus()
            } catch {
                decisionError = GroupActionText.decisionError(cause: error.localizedDescription, count: previous.count)
            }
        case let .rating(_, previous, decisions, _):
            abandonUnstartedWrites(previous.map(\.photoID))
            do {
                let result = try catalog.restoreStarGesture(ratings: previous, decisions: decisions)
                decisionRevision += 1
                pendingGroupUndo = nil
                decisionError = nil
                groupResult = GroupResult(
                    text: RatingText.restored(count: result.touchedCount, missing: result.ratings.missing.count),
                    undoAvailable: false
                )
                requestGridFocus()
            } catch {
                decisionError = RatingText.groupError(count: previous.count + decisions.count)
            }
        }
    }

    private func noteSuccessfulDecisionWrite() {
        decisionRevision += 1
        expireGroupUndo()
    }

    private func expireGroupUndo() {
        pendingGroupUndo = nil
        undoManager.removeAllActions()
        if var result = groupResult, result.undoAvailable {
            result.undoAvailable = false
            groupResult = result
        }
    }

    private func registerGroupUndo(action: DecisionAction, previous: [PreviousDecision]) {
        pendingGroupUndo = .decision(revision: decisionRevision, previous: previous, action: action)
        undoManager.registerUndo(withTarget: self) { model in
            model.performGroupUndo()
        }
        undoManager.setActionName(GroupActionText.undoActionName(action: action, count: previous.count))
    }

    private func registerGroupRatingUndo(
        stars: PhotoRating?, previous: [PreviousRating], decisions: [PreviousDecision]
    ) {
        pendingGroupUndo = .rating(
            revision: decisionRevision, previous: previous, decisions: decisions, stars: stars
        )
        undoManager.registerUndo(withTarget: self) { model in
            model.performGroupUndo()
        }
        let count = Set(previous.map(\.photoID)).union(decisions.map(\.photoID)).count
        undoManager.setActionName(RatingText.undoActionName(stars: stars, count: count))
    }

    /// Rattrapage explicite. Le décompte est montré avant toute écriture.
    /// Rien n'est lancé au démarrage. Aucune décision n'est écrite dans un fichier.
    func confirmKeepAlreadyStarred() {
        guard let catalog else { return }
        let counts: [StarKeepLibraryCount]
        do {
            counts = try catalog.starKeepCatchUpCounts()
        } catch {
            decisionError = StarKeepText.notSaved
            return
        }
        let alert = StarKeepCatchUpAlert.prepared(counts: counts)
        let total = counts.reduce(0) { $0 + $1.photoCount }
        guard total > 0 else {
            alert.runModal()
            return
        }
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        applyKeepAlreadyStarred()
    }

    /// Réécrit seulement les photos encore admissibles. N'arme pas l'écriture des décisions.
    func applyKeepAlreadyStarred() {
        guard let catalog else { return }
        do {
            let changed = try catalog.applyStarKeepCatchUp()
            decisionError = nil
            if changed > 0 { noteSuccessfulDecisionWrite() }
        } catch {
            decisionError = StarKeepText.notSaved
        }
    }

    /// Au retour dans l'application : taille, date et note des photos affichées.
    /// Le reste de la bibliothèque n'est pas parcouru.
    private func checkDisplayedFiles() {
        guard let catalog, let libraryID = selectedLibraryID, let root = selectedRoot else { return }
        guard discovery == .idle else { return }
        if case .running = keywordIndexing { return }
        guard !fileWriteInFlight else { return }
        var gatheredFocus: [Int64] = []
        if let id = selectedPhotoID { gatheredFocus.append(id) }
        if isViewerOpen, let id = viewer.photoID { gatheredFocus.append(id) }
        if isComparing {
            if let id = comparison.photoID(of: .left) { gatheredFocus.append(id) }
            if let id = comparison.photoID(of: .right) { gatheredFocus.append(id) }
        }
        let focused = gatheredFocus
        let ids = DisplayedFilePlan.identifiers(visible: visiblePickCache, focused: focused)
        let wanted = Set(ids)
        let targets = photos.filter { wanted.contains($0.id) }
        guard !targets.isEmpty else { return }
        displayedCheckToken &+= 1
        let token = displayedCheckToken
        let peers = photos
        let started = Date()
        let scope = self.scope ?? WorkScope()
        if self.scope == nil { self.scope = scope }
        scope.launch(priority: .utility) {
            let report = DisplayedMetadataRead.collect(
                photos: targets, focused: Set(focused), root: root, peers: peers
            )
            let current = await MainActor.run {
                token == self.displayedCheckToken && self.selectedLibraryID == libraryID
            }
            guard current else { return }
            var discovered: [DiscoveredPhoto] = []
            var ratings: [Int64: FileRatingRead] = [:]
            for (id, outcome) in report {
                if let photo = outcome.discovered { discovered.append(photo) }
                if let rating = outcome.rating { ratings[id] = rating }
            }
            if !discovered.isEmpty {
                // Aucune observation n'est jointe : le tableau renvoyé est vide
                // et n'est pas réconcilié. Les changements d'identité le sont
                // seulement à la fin d'une découverte complète. Si l'écriture
                // échoue, la taille et la date déjà connues restent ; le
                // prochain retour relance cette vérification. La note relue
                // est enregistrée quand même.
                do {
                    let identityChanges = try catalog.upsertPhotos(discovered, inLibrary: libraryID)
                    assert(identityChanges.isEmpty)
                } catch {
                }
            }
            try? catalog.recordReadRatings(ratings, at: started)
        }
    }

    var ratingConflictText: String? {
        guard selectionCount < 2, let id = selectedPhotoID,
              ratingSync[id]?.relation == .conflict else { return nil }
        if let read = fileRatings[id], ExternalRatingRules.sourcesContradict(read) { return nil }
        let external = fileRatings[id].map(ExternalRatingRules.external(from:)) ?? .none
        if external.review == nil, !external.failed {
            if let stars = ratings[id]?.value, external.token == .stars(stars) { return nil }
            if ratings[id] == nil, ratingClears[id] != nil,
               external.token == .absent || external.token == .zero { return nil }
        }
        return CoreModelL10n.ratingConflictSentence(
            RatingSyncRules.conflictFacts(localStars: ratings[id]?.value, file: external.token)
        )
    }

    /// Pose une lecture juste écrite, avant que l'observation du catalogue ne republie le dictionnaire.
    func noteVisiblePhotos(_ ids: [Int64]) {
        guard ids != visiblePickCache else { return }
        visiblePickCache = ids
        pickVisible.set(ids)
    }

    /// Relit les décisions intégrées même si la taille et la date n'ont pas changé.
    func recheckPickLabels() {
        guard let libraryID = selectedLibraryID, let root = selectedRoot else { return }
        let scope = self.scope ?? WorkScope()
        if self.scope == nil { self.scope = scope }
        scope.launch(priority: .utility) {
            await self.runPickSync(libraryID: libraryID, root: root, force: true, scope: scope)
        }
    }

    func writeSelectedPick() {
        guard let id = selectedPhotoID else { return }
        schedulePickWrites([id], askForGrant: true, rebind: true)
    }

    func keepLocalPick() {
        guard let id = selectedPhotoID else { return }
        schedulePickWrites([id], askForGrant: true, force: true, rebind: true)
    }

    func showNextPickConflict() {
        guard let catalog, let libraryID = selectedLibraryID else { return }
        guard let id = try? catalog.nextPickConflict(inLibrary: libraryID, after: selectedPhotoID) else { return }
        applySelection(SelectionState(order: [id], anchor: id))
        requestGridFocus()
    }

    func adoptFilePick() {
        guard let catalog, let id = selectedPhotoID else { return }
        do {
            _ = try catalog.adoptPickFile(assetID: id)
            decisionError = nil
            refreshPickNotice()
        } catch {
            decisionError = AppShellText.imageDecisionNotRestored
        }
    }

    private func runPickSync(libraryID: Int64, root: URL, force: Bool, scope: WorkScope) async {
        guard let catalog else { return }
        await MainActor.run {
            guard libraryID == selectedLibraryID, self.scope === scope else { return }
            pickSync = .running(done: 0, total: 0)
        }
        let indexer = PickSyncIndexer(catalog: catalog)
        let stats = await indexer.run(libraryID: libraryID, root: root, force: force, visible: { [pickVisible] in
            pickVisible.get()
        }) { done, total in
            Task { @MainActor in
                guard libraryID == self.selectedLibraryID, self.scope === scope else { return }
                self.pickSync = .running(done: done, total: total)
            }
        }
        await MainActor.run {
            guard libraryID == selectedLibraryID, self.scope === scope else { return }
            pickSync = .idle
            refreshPickNotice()
            _ = stats
        }
    }

    private func schedulePickWrites(_ ids: [Int64], askForGrant: Bool = false, force: Bool = false, rebind: Bool = false) {
        guard let catalog else { return }
        var candidates: [Int64] = []
        for id in ids {
            guard let photo = photos.first(where: { $0.id == id }) else { continue }
            let writable = PickLabelFile.isWritable(photo.fileExtension) && photo.state == .present
            try? catalog.notePickLocalChange(
                assetID: id, writable: writable, size: photo.byteSize,
                mtime: photo.modifiedAt.timeIntervalSince1970
            )
            if writable { candidates.append(id) }
        }
        refreshPickNotice()
        guard !candidates.isEmpty, let library = selectedLibrary else { return }
        var current = libraries.first { $0.id == library.id } ?? library
        if current.decisionsWriteEnabled != true, current.writeBookmark != nil, !writeBookmarkOpens(current) {
            writeGrantInvalid.insert(current.id)
            current = libraries.first { $0.id == library.id } ?? current
        }
        if current.writeBookmark == nil || writeGrantInvalid.contains(current.id) {
            let mayAsk = askForGrant && !writeGrantDeclined.contains(current.id)
            guard mayAsk, offerWriteGrant(for: current) else {
                if mayAsk { writeGrantDeclined.insert(current.id) }
                return
            }
            current = libraries.first { $0.id == library.id } ?? current
        }
        guard current.writeBookmark != nil, !writeGrantInvalid.contains(current.id) else { return }
        var justActivated = false
        if current.decisionsWriteEnabled != true {
            guard current.decisionsWriteEnabled == nil else { return }
            let activate = chooseDecisionsActivation(current.name)
            requestGridFocus()
            storeDecisionsChoice(activate, libraryID: current.id)
            guard activate else { return }
            justActivated = true
        }
        enqueuePickWrites(candidates, force: force, rebind: rebind)
        if justActivated {
            resumePendingPickWrites(in: current.id, excluding: Set(candidates))
        }
    }

    private func enqueuePickWrites(_ ids: [Int64], force: Bool, rebind: Bool) {
        pickEpochs.bump(ids)
        for id in ids {
            pickJobs.removeAll { $0.assetID == id }
            pickJobs.append((id, pickEpochs.current(id), force, rebind))
        }
        startPickPump()
    }

    private func startPickPump() {
        guard pickPump == nil else { return }
        pickPump = Task { await self.drainPickWrites() }
    }

    private func drainPickWrites() async {
        let backups = fileWriteBackups ?? FileWriteBackup.directory()
        while !Task.isCancelled, !pickJobs.isEmpty {
            let job = pickJobs.removeFirst()
            if pickEpochs.current(job.assetID) != job.epoch { continue }
            pickInFlight = job.assetID
            await writePick(
                assetID: job.assetID, epoch: job.epoch, force: job.force, rebind: job.rebind, backups: backups
            )
            pickInFlight = nil
        }
        pickPump = nil
        if !pickJobs.isEmpty { startPickPump() }
    }

    /// Le fichier capturé au geste, ou celui qu'une note de Culling vient d'écrire.
    /// Tout autre fichier arrête l'écriture.
    private static func pickFingerprint(
        catalog: Catalog, assetID: Int64, url: URL, captured: PickLabelFile.Fingerprint
    ) -> PickLabelFile.Fingerprint? {
        guard let now = PickLabelFile.fingerprint(of: url) else { return nil }
        if now.matches(captured) { return now }
        guard let photo = try? catalog.photo(id: assetID) else { return nil }
        let adopted = PickLabelFile.Fingerprint(
            size: Int(photo.byteSize), mtime: photo.modifiedAt.timeIntervalSince1970
        )
        guard now.matches(adopted),
              (try? catalog.ownStarExplainsFile(
                assetID: assetID, size: photo.byteSize, modifiedAt: adopted.mtime
              )) == true
        else { return nil }
        return now
    }

    private func writePick(assetID: Int64, epoch: UInt64, force: Bool, rebind: Bool, backups: URL) async {
        guard let catalog, let access else { return }
        guard let photo = try? catalog.photo(id: assetID),
              let library = try? catalog.library(id: photo.libraryId)
        else { return }
        guard library.decisionsWriteEnabled == true, pickEpochs.current(assetID) == epoch else { return }
        let stored: PhotoDecision?
        do { stored = try catalog.decision(forPhoto: assetID) }
        catch { return }
        guard pickEpochs.current(assetID) == epoch else { return }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else {
            try? catalog.notePickFailure(assetID: assetID, failure: "access")
            await MainActor.run { refreshPickNotice() }
            return
        }
        defer { session.stop() }
        let url = session.url.appendingPathComponent(photo.relativePath)
        guard let live = PickLabelFile.fingerprint(of: url) else {
            try? catalog.notePickFailure(assetID: assetID, failure: "unreadable")
            await MainActor.run { refreshPickNotice() }
            return
        }
        let catalogIdentity = PickLabelFile.Fingerprint(
            size: Int(photo.byteSize), mtime: photo.modifiedAt.timeIntervalSince1970
        )
        let own = pickWrittenIdentity[assetID]?.matches(live) ?? false
        let baseline = try? catalog.pickBaseline(forPhoto: assetID)
        let header = PickLabelFile.readHeader(at: url).kind
        let gate = PickSyncRules.writeGate(
            local: stored, file: header, baseline: baseline,
            identityMatches: rebind || live.matches(catalogIdentity), ownWrite: own, force: force
        )
        let label = PickFileLabel.written(for: stored)
        switch gate {
        case .conflict:
            if case let .label(fileLabel) = header {
                try? catalog.notePickConflict(assetID: assetID, label: fileLabel)
            } else {
                try? catalog.notePickFailure(assetID: assetID, failure: "externalChange")
            }
            await MainActor.run { refreshPickNotice() }
            return
        case .externalChange:
            try? catalog.notePickFailure(assetID: assetID, failure: "externalChange")
            await MainActor.run { refreshPickNotice() }
            return
        case .unreadable:
            try? catalog.notePickFailure(assetID: assetID, failure: "unreadable")
            await MainActor.run { refreshPickNotice() }
            return
        case .already:
            try? catalog.notePickWritten(
                assetID: assetID, label: label, decision: stored,
                observedSize: photo.byteSize, observedMTime: photo.modifiedAt, adoption: nil
            )
            await MainActor.run { refreshPickNotice() }
            return
        case .write:
            break
        }
        guard pickEpochs.current(assetID) == epoch else { return }
        let attempt: String?? = await FileActivitySerializer.shared.run { () -> String?? in
            guard pickEpochs.current(assetID) == epoch,
                  (try? catalog.library(id: photo.libraryId))?.decisionsWriteEnabled == true
            else { return nil }
            let fingerprint = Self.pickFingerprint(catalog: catalog, assetID: assetID, url: url, captured: live)
            guard let fingerprint else { return .some("externalChange") }
            return .some(PickLabelFile.write(at: url, label: label, backupDirectory: backups, fingerprint: fingerprint))
        }
        guard let failure = attempt else { return }
        let confirmed = failure == nil
            && PickLabelFile.readHeader(at: url).kind == .label(label)
            ? PickLabelFile.fingerprint(of: url) : nil
        if let produced = confirmed {
            pickWrittenIdentity[assetID] = produced
        }
        guard pickEpochs.current(assetID) == epoch else { return }
        if let produced = confirmed {
            let identity = fileObserver.rootIdentity(of: session.url)
            var seen = fileObserver.observe(fileAt: url, root: identity, at: Date())
            seen?.basis = .observed
            let adoption = seen.map {
                FileWriteAdoption(
                    size: Int64(produced.size),
                    modifiedAt: Date(timeIntervalSince1970: produced.mtime),
                    observation: $0
                )
            }
            try? catalog.notePickWritten(
                assetID: assetID, label: label, decision: stored,
                observedSize: Int64(produced.size),
                observedMTime: Date(timeIntervalSince1970: produced.mtime),
                adoption: adoption
            )
        } else if failure != nil {
            try? catalog.notePickFailure(assetID: assetID, failure: failure ?? "unreadable")
        } else {
            try? catalog.notePickFailure(assetID: assetID, failure: "externalChange")
        }
        await MainActor.run { refreshPickNotice() }
    }

    private func refreshPickNotice() {
        guard let catalog, let id = selectedPhotoID else {
            pickNotice = nil
            return
        }
        pickNotice = (try? catalog.pickStatus(forPhoto: id)).flatMap(PickNotice.make)
    }

    func integrateTechnicalReading(_ record: TechnicalRecord) {
        guard record.libraryID == selectedLibraryID else { return }
        technicalReadings[record.assetID] = record
    }

    // MARK: - Fermeture

    func shutDown() {
        directWritePump?.cancel()
        directWritePump = nil
        pickPump?.cancel()
        pickPump = nil
        pickJobs.removeAll()
        pickWrittenIdentity.removeAll()
        directQueue = DirectFileWriteQueue()
        expireGroupUndo()
        closeViewer()
        closeComparison()
        compareMark = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        cancelSemanticIndexing(keepingModelReadiness: true)
        scope?.cancelAll()
        scope = nil
        semanticScope?.cancelAll()
        semanticScope = nil
        photoSubscription = nil
        decisionSubscription = nil
        ratingSubscription = nil
        ratingClearSubscription = nil
        fileRatingSubscription = nil
        ratingSyncSubscription = nil
        fileWriteSubscription = nil
        pickAttentionSubscription = nil
        technicalSubscription = nil
        abandonTechnicalReading()
        relocationSubscription = nil
        keywordSubscription = nil
        filterSubscription = nil
        limitsSubscription = nil
        keywordListSubscription = nil
        collectionSubscription = nil
        manualCollectionSubscription = nil
        memberSubscription = nil
        membershipSubscription = nil
        peopleSubscription = nil
        peopleLimitsSubscription = nil
        personSubscription = nil
        peopleInfoSubscription = nil
        sessions.values.forEach { $0.stop() }
        sessions.removeAll()
    }

    /// Essai : remplace le catalogue actif pour valider les lectures servies asynchrones.
    func testingReplaceCatalogForSemanticServeValidation(catalog: Catalog, access: LibraryAccess) {
        self.catalog = catalog
        self.access = access
    }

    // MARK: - Recherche par contenu (slice 042)

    func replaceContentSearchControllerForTests(_ controller: ContentSearchController) {
        wireContentSearchController(controller)
    }

    func installContentSearchController() {
        guard contentSearchController == nil else { return }
        reinstallRefusedContentSearchController()
    }

    func wireContentSearchController(_ controller: ContentSearchController) {
        controller.onCorpusSnapshotPublished = { [weak self] in
            self?.contentSearchCaptureFrozenCorpusToken()
        }
        controller.onRankingPublished = { [weak self] in
            self?.recomputeDisplayedPhotos()
        }
        contentSearchController = controller
        contentSearchStateSink = controller.objectWillChange.sink { [weak self] in
            self?.refreshContentSearchPanelPresentation()
            self?.objectWillChange.send()
        }
    }

    var contentSearch: ContentSearchState {
        contentSearchController?.state ?? .inactive
    }

    var contentSearchChipText: String? {
        guard let text = contentSearchController?.activeQueryText else { return nil }
        return ContentSearchText.Chip.title(description: text)
    }

    func validateContentSearch(description: String) {
        if isSimilarPhotoSearchActive {
            similarPhotoSearchController?.removeActiveSearch()
            similarPhotoRankedScope = nil
        }
        installContentSearchController()
        guard let controller = contentSearchController else { return }
        contentSearchSessionSort = .proximity
        let readiness: SemanticModelReadiness = {
            if semanticServices.configuration.activeVectorSpace.isSimulated { return .ready }
            switch contentSearchModelAvailability {
            case .ready: return .ready
            case .absent, .verifying: return .unconfigured
            case let .invalid(notice): return .unavailable(message: ContentSearchL10n.semanticNotice(notice))
            case .importing: return semanticModelReadiness
            }
        }()
        let online = selectedLibrary?.state == .online
        controller.validate(description: description, readiness: readiness, libraryOnline: online)
    }

    func setContentSearchShowDespiteWeakMatch() {
        contentSearchController?.setShowDespiteWeakMatch(true)
        objectWillChange.send()
        recomputeDisplayedPhotos()
    }

    func showMoreContentSearchResults() {
        guard let controller = contentSearchController else { return }
        guard controller.showTwoHundredMoreEntriesIfPossible() else { return }
        if controller.rankedEntries.count >= controller.displayWindow.visibleCount {
            recomputeDisplayedPhotos()
            return
        }
        controller.preserveWeakMatchPresentationOnNextPublish = true
        let readiness: SemanticModelReadiness = {
            if semanticServices.configuration.activeVectorSpace.isSimulated { return .ready }
            switch contentSearchModelAvailability {
            case .ready: return .ready
            case .absent, .verifying: return .unconfigured
            case let .invalid(notice): return .unavailable(message: ContentSearchL10n.semanticNotice(notice))
            case .importing: return semanticModelReadiness
            }
        }()
        let online = selectedLibrary?.state == .online
        controller.refreshRanking(readiness: readiness, libraryOnline: online)
    }

    func removeContentSearchChip() {
        contentSearchController?.removeActiveSearch()
        contentSearchSessionSort = nil
        isContentSearchDetailsPresented = false
        isContentSearchLimitsPresented = false
        contentSearchClearFrozenCorpusToken()
        contentSearchClearCorpusRuntimeState()
        recomputeDisplayedPhotos()
        requestGridFocus()
    }

    func retryActiveContentSearch() {
        guard let text = contentSearchController?.activeQueryText else { return }
        validateContentSearch(description: text)
    }

    func requestInspectorSettingsForContentSearchModel() {
        inspectorSettingsPresentRequest &+= 1
    }

    func contentSearchWillChangeLibrary() {
        contentSearchClearFrozenCorpusToken()
        contentSearchClearCorpusRuntimeState()
        contentSearchController?.libraryWillChange()
        similarPhotoSearchWillChangeLibrary()
        contentSearchSessionSort = nil
    }

    func rankContentSearch(input: ContentSearchRankingInput) async throws -> ContentSearchRankingOutput {
        try Task.checkCancellation()
        let corpusStart = ContentSearchDebugTrace.begin("corpus")
        let snapshotStart = ContentSearchDebugTrace.begin("browseSnapshot")
        let snapshot = try buildBrowseSnapshotForContentSearch()
        ContentSearchDebugTrace.end("browseSnapshot", started: snapshotStart)
        guard let catalog else { throw CancellationError() }
        guard let libraryID = selectedLibraryID else { throw CancellationError() }
        let space = semanticServices.configuration.activeVectorSpace
        let photoList = photos
        let pairList = capturePairs
        guard let context = semanticEmbeddingServeContext() else { throw CancellationError() }
        let catalogInstanceID = try catalog.catalogInstanceID()
        let token = try await currentContentSearchCorpusToken()
        guard let token else { throw CancellationError() }
        let corpus = try await contentSearchCorpusCache.corpus(
            catalog: catalog,
            libraryID: libraryID,
            space: space,
            token: token,
            catalogInstanceID: catalogInstanceID
        )
        ContentSearchDebugTrace.end("corpus", started: corpusStart)
        let scanLimit = contentSearchController?.scanEntryLimit ?? SearchCut.limit
        let rankStart = ContentSearchDebugTrace.begin("rank")
        let output = try await Self.rankContentSearchDetached(
            entries: snapshot.entries,
            corpus: corpus,
            catalog: catalog,
            libraryID: libraryID,
            space: space,
            photoList: photoList,
            pairList: pairList,
            queryVector: input.queryVector,
            context: context,
            scanEntryLimit: scanLimit
        )
        ContentSearchDebugTrace.end("rank", started: rankStart)
        contentSearchRankedEntryIDs = Set(snapshot.entries.map(\.identity))
        return output
    }

    nonisolated private static func rankContentSearchDetached(
        entries: [BrowseEntry],
        corpus: SemanticSearchCorpus,
        catalog: Catalog,
        libraryID: Int64,
        space: SemanticVectorSpace,
        photoList: [Photo],
        pairList: [StoredCapturePair],
        queryVector: [Float],
        context: SemanticEmbeddingServeContext,
        scanEntryLimit: Int
    ) async throws -> ContentSearchRankingOutput {
        try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
            defer { try? index.shutDown() }
            let photosByID = Dictionary(uniqueKeysWithValues: photoList.map { ($0.id, $0) })
            let (ranked, coverage) = try ContentRanking.rank(
                entries: entries,
                corpus: corpus,
                index: index,
                photosByID: photosByID,
                pairs: pairList,
                queryVector: queryVector,
                context: context,
                space: space,
                scanEntryLimit: scanEntryLimit
            )
            return ContentSearchRankingOutput(ranked: ranked, coverage: coverage)
        }.value
    }

    private func syncContentSearchRanking(for entries: [BrowseEntry]) {
        guard let controller = contentSearchController,
              let vector = controller.cachedQueryVector,
              controller.isActive else { return }
        if contentSearchCorpusIsStaleForFrozenResult() { return }
        switch controller.state {
        case .preparing, .searching:
            return
        case .result:
            let identities = Set(entries.map(\.identity))
            if let previous = contentSearchRankedEntryIDs {
                if previous == identities { return }
                if discoveryIsRunning, previous.isSubset(of: identities) { return }
            }
        default:
            break
        }
        guard let catalog, let libraryID = selectedLibraryID else { return }
        let space = semanticServices.configuration.activeVectorSpace
        guard let token = contentSearchLatestCorpusToken,
              let catalogInstanceID = try? catalog.catalogInstanceID()
        else {
            scheduleAsyncContentSearchRerank()
            return
        }
        let cacheKey = contentSearchCorpusCache.key(
            catalogInstanceID: catalogInstanceID,
            libraryID: libraryID,
            vectorSpaceID: space.id,
            token: token
        )
        guard contentSearchCorpusCache.corpusIfMatching(cacheKey) != nil else {
            scheduleAsyncContentSearchRerank()
            return
        }
        if entries.count > contentSearchSynchronousRankEntryBudget {
            scheduleAsyncContentSearchRerank()
            return
        }
        guard let output = try? rankContentSearchSynchronously(entries: entries, vector: vector) else {
            scheduleAsyncContentSearchRerank()
            return
        }
        contentSearchRankedEntryIDs = Set(entries.map(\.identity))
        controller.applySynchronousRanking(output)
    }

    private func scheduleAsyncContentSearchRerank() {
        guard let controller = contentSearchController, controller.isActive else { return }
        let readiness: SemanticModelReadiness = {
            if semanticServices.configuration.activeVectorSpace.isSimulated { return .ready }
            switch contentSearchModelAvailability {
            case .ready: return .ready
            case .absent, .verifying: return .unconfigured
            case let .invalid(notice): return .unavailable(message: ContentSearchL10n.semanticNotice(notice))
            case .importing: return semanticModelReadiness
            }
        }()
        let online = selectedLibrary?.state == .online
        controller.refreshRanking(readiness: readiness, libraryOnline: online)
    }

    func rankContentSearchSynchronously(entries: [BrowseEntry], vector: [Float]) throws -> ContentSearchRankingOutput {
        guard let catalog, let libraryID = selectedLibraryID else { throw CancellationError() }
        let space = semanticServices.configuration.activeVectorSpace
        guard let token = contentSearchLatestCorpusToken,
              let catalogInstanceID = try? catalog.catalogInstanceID(),
              let corpus = contentSearchCorpusCache.corpusIfMatching(
                  contentSearchCorpusCache.key(
                      catalogInstanceID: catalogInstanceID,
                      libraryID: libraryID,
                      vectorSpaceID: space.id,
                      token: token
                  )
              ),
              let context = semanticEmbeddingServeContext()
        else {
            throw CancellationError()
        }
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        let photosByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let scanLimit = contentSearchController?.scanEntryLimit ?? SearchCut.limit
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            pairs: capturePairs,
            queryVector: vector,
            context: context,
            space: space,
            scanEntryLimit: scanLimit
        )
        return ContentSearchRankingOutput(ranked: ranked, coverage: coverage)
    }

    func buildBrowseSnapshotForContentSearch() throws -> BrowseSnapshot {
        let scoped: [Photo]
        switch currentScope {
        case .library:
            scoped = photos
        case let .keyword(_, ids, _):
            scoped = photos.filter { ids.contains($0.id) }
        case let .manualCollection(_, members):
            scoped = photos.filter { members.contains($0.id) }
        case let .person(_, ids):
            scoped = photos.filter { ids.contains($0.id) }
        case let .period(selection):
            scoped = periodIndex.photos(in: selection, of: photos)
        case let .note(choice):
            scoped = photos.filter { choice.matches(displayedNote(for: $0.id)) }
        case let .rule(_, criteria, keywordIDs):
            scoped = photos.filter { matches(criteria, $0, keywordIDs: keywordIDs) }
        }
        let filtered = filters.isEmpty ? scoped : scoped.filter { matches(filters, $0, keywordIDs: filterKeywordIDs) }
        let pairs = capturePairs
        let ordered = sortDirection == .descending ? Array(filtered.reversed()) : filtered
        let entries = BrowsePublication.entries(orderedPhotos: ordered, pairs: pairs)
        return BrowseSnapshot(
            entries: entries,
            capturePairs: pairs,
            displayedPhotoIDs: entries.map(\.identity)
        )
    }

    private func applyContentSearchRankingIfNeeded(
        entries: [BrowseEntry],
        displayed: inout [Photo],
        result: inout [BrowseEntry]
    ) {
        syncContentSearchRanking(for: entries)
        guard let controller = contentSearchController, controller.isActive,
              case .result = controller.state,
              !controller.rankedEntries.isEmpty
        else { return }
        let visible = controller.displayWindow.visibleCount
        let order = controller.rankedEntries.prefix(visible).map(\.entryIdentity)
        let entryByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.identity, $0) })
        var rankedEntries = order.compactMap { entryByID[$0] }
        guard !rankedEntries.isEmpty else { return }
        if let session = contentSearchSessionSort, session != .proximity {
            let byIdentity = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0.relativePath) })
            rankedEntries.sort { lhs, rhs in
                let left = byIdentity[lhs.identity] ?? ""
                let right = byIdentity[rhs.identity] ?? ""
                let ascending = LibraryPathOrder.comesBefore(left, right)
                return session == .pathAscending ? ascending : !ascending
            }
        }
        result = rankedEntries
        let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        displayed = rankedEntries.compactMap { byID[$0.identity] }
    }
}

struct BrowseSnapshot {
    var entries: [BrowseEntry]
    var capturePairs: [StoredCapturePair]
    var displayedPhotoIDs: [Int64]
}

