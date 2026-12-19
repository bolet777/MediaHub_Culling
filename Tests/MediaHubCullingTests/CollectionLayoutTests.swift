import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Disposition de la vraie `LibraryWindow` avec la section « Collections intelligentes »
/// (slice 004, FR-019, SC-008), à la lumière de la régression de la slice 003 : un texte
/// multiligne posé avec `.fixedSize(horizontal: false, vertical: true)` dans un conteneur
/// de largeur flexible faisait passer la taille minimale de la fenêtre de 640 à plus de
/// 2 200 points. Ces tests montent la fenêtre entière hors écran et comparent la géométrie
/// **avant, pendant et après** : section vide, section très garnie, noms et règles
/// très longs, barre « Collection : … », feuille de nom, confirmation de suppression.
///
/// Ils prouvent la géométrie de la hiérarchie de vues et le comportement de la feuille
/// (attachée, champ qui a le focus, frappe reçue par le champ), **pas le rendu graphique**
/// ni le vrai clic droit : l'essai dans la vraie fenêtre reste à faire à la main
/// (`quickstart.md`). Aucune touche système : les événements sont remis au premier
/// répondeur de la fenêtre ou de la feuille.
@MainActor
final class CollectionLayoutTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!
    private var host: NSHostingView<AnyView>!

    private let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-collection-layout-\(UUID().uuidString)")
        preferencesName = "culling-test-collection-layout-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-collection-layout")
        try KeywordFixtures.populate(library)
    }

    override func tearDown() async throws {
        model?.shutDown()
        if let sheet = window?.attachedSheet { window.endSheet(sheet) }
        window?.orderOut(nil)
        window = nil
        host = nil
        model = nil
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Montage

    private func mount() async {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == KeywordFixtures.photoCount }
        model.openKeywordList()
        await waitUntil {
            self.model.keywordList.keywords.first { $0.pathKey == self.lieuxArchitecture.pathKey }?.photoCount == 8
                && self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle
        }
        model.closeKeywordList()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        // Même racine que l'application : taille minimale 1020 × 640, thème sombre.
        host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        await settle()
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    // MARK: - Géométrie (même mesure que KeywordLayoutTests)

    struct Geometry: Equatable {
        var fitting: CGSize
        var content: CGRect
        var split: CGRect
        var sidebar: CGRect
        var grid: CGRect
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func measure() -> Geometry? {
        host.layoutSubtreeIfNeeded()
        guard let split = find(NSSplitView.self, in: host).first,
              let sidebar = split.arrangedSubviews.first
        else { return nil }
        let grid = find(PhotoGridView.self, in: host).first.map(frame) ?? .zero
        return Geometry(fitting: host.fittingSize, content: frame(host), split: frame(split), sidebar: frame(sidebar), grid: grid)
    }

    @discardableResult
    private func settle() async -> Geometry {
        var last = measure()
        var stable = 0
        let deadline = Date().addingTimeInterval(5)
        while stable < 3, Date() < deadline {
            try? await Task.sleep(nanoseconds: 60_000_000)
            let current = measure()
            stable = current == last ? stable + 1 : 0
            last = current
        }
        return last ?? Geometry(fitting: .zero, content: .zero, split: .zero, sidebar: .zero, grid: .zero)
    }

    /// Ce qui ne doit **jamais** changer : taille minimale, trois colonnes, place de la grille.
    /// `allowsTallerBar` : la barre au-dessus de la grille peut prendre de la place, aux dépens
    /// de la grille seule.
    private func assertLayoutIsStable(
        _ now: Geometry, against reference: Geometry, _ context: String, checksGrid: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(now.fitting, reference.fitting, "\(context) : la taille minimale de la fenêtre a changé", file: file, line: line)
        XCTAssertLessThanOrEqual(now.fitting.height, 640, "\(context) : la fenêtre exigerait plus de 640 pt de haut", file: file, line: line)
        XCTAssertEqual(now.content, reference.content, "\(context) : le contenu a bougé", file: file, line: line)
        XCTAssertEqual(now.split, now.content, "\(context) : le split view doit occuper exactement la fenêtre", file: file, line: line)
        XCTAssertEqual(now.sidebar, reference.sidebar, "\(context) : la barre latérale a changé de dimensions ou de place", file: file, line: line)
        guard checksGrid else { return }
        XCTAssertEqual(now.grid.minX, reference.grid.minX, accuracy: 0.5, "\(context) : colonne centrale déplacée", file: file, line: line)
        XCTAssertEqual(now.grid.width, reference.grid.width, accuracy: 0.5, "\(context) : colonne centrale élargie ou rétrécie", file: file, line: line)
        XCTAssertGreaterThanOrEqual(now.grid.minY, now.content.minY - 0.5, "\(context) : grille sortie de la fenêtre (bas)", file: file, line: line)
        XCTAssertLessThanOrEqual(now.grid.maxY, now.content.maxY + 0.5, "\(context) : grille sortie de la fenêtre (haut coupé)", file: file, line: line)
    }

    private func assertGridScrolls(_ context: String, file: StaticString = #filePath, line: UInt = #line) {
        let grid = find(PhotoGridView.self, in: host).first!
        XCTAssertGreaterThan(grid.documentView!.frame.height, grid.contentView.bounds.height,
                             "\(context) : la grille doit être plus haute que sa zone visible pour défiler", file: file, line: line)
        grid.contentView.scroll(to: NSPoint(x: 0, y: 300))
        grid.reflectScrolledClipView(grid.contentView)
        XCTAssertEqual(grid.documentVisibleRect.origin.y, 300, accuracy: 1, "\(context) : la grille ne défile pas", file: file, line: line)
        grid.contentView.scroll(to: .zero)
        grid.reflectScrolledClipView(grid.contentView)
    }

    // MARK: - Aides collections

    private func saveLieuxArchitecture(named name: String? = nil) {
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        model.beginSavingCollection()
        if let name { model.setCollectionDraftName(name) }
        model.submitCollectionDraft()
    }

    private func fill(_ count: Int, longNames: Bool) throws {
        let catalog = try Catalog(directory: support.appendingPathComponent("catalog"))
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        for index in 0..<count {
            let long = Array(repeating: "Composant de chemin très long \(index)", count: 4)
            let name = longNames ? "\(index) Un nom de collection très très long, de quatre-vingts caractères au plus".prefix(80) : "Collection \(index)"
            try catalog.createSmartCollection(
                libraryID: libraryID, name: String(name), components: longNames ? long : ["Lieux", "Architecture", "Sous \(index)"]
            )
        }
        // Une règle non reconnue, elle aussi dans la section.
        try TestCatalog.rawExecute("""
            INSERT INTO cull_collection (library_id, name, name_key, kind, rule_version, rule_json, created_at)
            VALUES (\(libraryID), 'Règle d''une version future', 'règle d''une version future', 'smart', 2, '{}', 1)
            """, at: support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName))
        // Une autre connexion a écrit : l'observation du modèle ne la voit pas. Rouvrir la même
        // bibliothèque (« Réessayer ») recrée l'observation, qui lit alors le catalogue.
        model.select(libraryID: libraryID, restart: true)
    }

    // MARK: - Section vide, garnie, noms et règles très longs

    func testAFilledSectionWithVeryLongNamesAndRulesKeepsTheMinimumSizeTheThreeColumnsAndTheScrollingGrid() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        XCTAssertEqual(reference.fitting.height, 640, "point de départ : la taille minimale est celle du cadre de l'application")
        XCTAssertEqual(model.collectionLists.collections, [], "section vide : la ligne d'aide")
        assertGridScrolls("section vide")

        try fill(40, longNames: true)
        await waitUntil { self.model.collectionLists.collections.count == 41 }
        XCTAssertEqual(model.collectionLists.collections.count, 41)
        let filled = await settle()
        assertLayoutIsStable(filled, against: reference, "section de 41 collections aux noms et règles très longs")
        assertGridScrolls("section garnie")

        // Au plus étroit.
        window.setContentSize(NSSize(width: 1020, height: 640))
        let narrowReference = await settle()
        XCTAssertGreaterThan(narrowReference.grid.height, 100)
        assertLayoutIsStable(narrowReference, against: narrowReference, "fenêtre minimale, section garnie")
        XCTAssertEqual(narrowReference.fitting.height, 640)
    }

    func testCollectionsOfAnotherNameLengthNeverChangeTheSidebarColumn() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        try fill(3, longNames: false)
        await waitUntil { self.model.collectionLists.collections.count == 4 }
        assertLayoutIsStable(await settle(), against: reference, "quelques collections")
    }

    // MARK: - Barre « Collection : … »

    func testTheCollectionBarAndTheSaveButtonKeepTheLayoutAtTheNarrowestWindow() async throws {
        await mount()
        window.setContentSize(NSSize(width: 1020, height: 640))
        let reference = await settle()

        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        XCTAssertTrue(model.canSaveCollection)
        let withSave = await settle()
        assertLayoutIsStable(withSave, against: reference, "filtre actif avec le bouton « Enregistrer comme collection… »")
        XCTAssertGreaterThan(withSave.grid.height, 150)

        let veryLong = String(repeating: "Collection au nom très long ", count: 3).prefix(80)
        model.beginSavingCollection()
        model.setCollectionDraftName(String(veryLong))
        model.submitCollectionDraft()
        XCTAssertNotNil(model.activeCollection)
        XCTAssertFalse(model.canSaveCollection)
        let inCollection = await settle()
        assertLayoutIsStable(inCollection, against: reference, "barre « Collection : … » avec un nom de 80 caractères")
        XCTAssertGreaterThan(inCollection.grid.height, 150)
        assertGridScrolls("collection active")

        model.leaveCollection()
        let left = await settle()
        XCTAssertEqual(left, reference, "collection quittée : disposition d'origine")
    }

    // MARK: - Feuille de nom (T002)

    /// Hypothèse de `research.md`, section 7 : la feuille s'attache à la fenêtre, son champ a le
    /// focus, la frappe va au champ (pas à la grille), la taille minimale ne change pas.
    func testTheNameSheetIsAttachedHasTheFocusAndReceivesTheTypingWithoutDecidingAnything() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        model.selectedPhotoID = model.displayedPhotos.first?.id
        let withBar = await settle()
        let decisionsBefore = model.decisionState.decisions
        model.beginSavingCollection()
        XCTAssertEqual(model.collectionDraft?.name, "Architecture", "nom proposé : le dernier composant")
        XCTAssertEqual(model.collectionDraft?.ruleText, "Mot-clé : Lieux › Architecture")
        await waitUntil { self.window.attachedSheet != nil }
        let sheet = try XCTUnwrap(window.attachedSheet, "la feuille est attachée à la fenêtre")
        await waitUntil { (sheet.firstResponder as? NSTextView)?.isFieldEditor == true }
        let editor = try XCTUnwrap(sheet.firstResponder as? NSTextView, "le champ de nom a le focus à l'ouverture")
        XCTAssertTrue(editor.isFieldEditor)
        XCTAssertEqual(editor.string, "Architecture")

        assertLayoutIsStable(await settle(), against: withBar, "feuille ouverte")
        let before = await settle()
        XCTAssertEqual(before.fitting, reference.fitting)

        // Le clavier : les lettres de tri sont du texte. Remises au premier répondeur de la FEUILLE.
        editor.selectAll(nil)
        for letter in "pxrU" { typeKey(String(letter), into: sheet) }
        await waitUntil { self.model.collectionDraft?.name == "pxrU" }
        XCTAssertEqual(model.collectionDraft?.name, "pxrU", "la frappe va au champ de nom")
        XCTAssertEqual(model.decisionState.decisions, decisionsBefore, "aucune décision de tri n'a été déclenchée")

        // Le focus ne retourne pas à la grille tant que la feuille est ouverte.
        let token = model.gridFocusToken
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token, "pas de jeton de focus pendant la feuille")
        XCTAssertTrue(sheet.firstResponder === editor)

        // Une touche de tri livrée à la grille pendant la feuille ne décide rien non plus.
        let grid = try XCTUnwrap(find(PhotoGridView.self, in: host).first)
        grid.collectionView.windowIsMainAndActive = { _ in true }
        typeKey("x", into: window, to: grid.collectionView)
        XCTAssertEqual(model.decisionState.decisions, decisionsBefore, "feuille attachée : la garde refuse")

        model.cancelCollectionDraft()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertNil(window.attachedSheet)
        XCTAssertEqual(model.collectionLists.collections, [], "annuler ne crée rien")
        XCTAssertNotNil(model.viewScope.keywordFilter, "le filtre reste tel quel")
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier est rendu à la grille à la fermeture")
        let closed = await settle()
        XCTAssertEqual(closed, withBar, "feuille fermée : disposition d'avant")
    }

    func testRefusedNamesKeepTheSheetOpenWithTheirMessageWithoutChangingTheLayout() async throws {
        await mount()
        saveLieuxArchitecture()
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture"])
        model.clearKeywordFilter()
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        let reference = await settle()

        model.beginSavingCollection()
        await waitUntil { self.window.attachedSheet != nil }
        model.submitCollectionDraft()   // « Architecture » est déjà pris
        XCTAssertEqual(model.collectionDraft?.message, CollectionText.nameTaken)
        XCTAssertNotNil(window.attachedSheet, "la feuille reste ouverte")
        assertLayoutIsStable(await settle(), against: reference, "feuille avec message d'erreur")
        model.setCollectionDraftName("   ")
        XCTAssertNil(model.collectionDraft?.message, "la saisie efface le message")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionDraft?.message, CollectionText.emptyName)
        model.cancelCollectionDraft()
    }

    // MARK: - Confirmation de suppression

    func testTheDeletionConfirmationIsAttachedKeepsTheLayoutAndBlocksTheSortKeys() async throws {
        await mount()
        saveLieuxArchitecture()
        let id = try XCTUnwrap(model.viewScope.activeCollectionID)
        model.selectedPhotoID = model.displayedPhotos.first?.id
        let reference = await settle()
        let decisionsBefore = model.decisionState.decisions

        model.requestCollectionDeletion(id: id)
        XCTAssertEqual(model.pendingCollectionDeletion?.name, "Architecture")
        XCTAssertEqual(model.collectionLists.collections.count, 1, "rien n'est supprimé avant la confirmation")
        await waitUntil { self.window.attachedSheet != nil }
        XCTAssertNotNil(window.attachedSheet, "la confirmation est attachée à la fenêtre")
        assertLayoutIsStable(await settle(), against: reference, "confirmation de suppression ouverte")

        let grid = try XCTUnwrap(find(PhotoGridView.self, in: host).first)
        grid.collectionView.windowIsMainAndActive = { _ in true }
        typeKey("x", into: window, to: grid.collectionView)
        XCTAssertEqual(model.decisionState.decisions, decisionsBefore, "confirmation ouverte : aucune décision de tri")

        model.cancelCollectionDeletion()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertNil(window.attachedSheet)
        XCTAssertEqual(model.collectionLists.collections.count, 1, "annuler ne change rien")
        XCTAssertEqual(model.viewScope.activeCollectionID, id)
        let afterCancel = await settle()
        XCTAssertEqual(afterCancel, reference)

        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertEqual(model.collectionLists.collections, [])
        XCTAssertNil(model.viewScope.keywordFilter, "la collection active supprimée : toute la bibliothèque")
        let after = await settle()
        assertLayoutIsStable(after, against: reference, "après suppression", checksGrid: false)
        assertGridScrolls("après suppression")
    }

    func testTheRenameSheetIsPrefilledAndRenamesWithoutChangingTheLayout() async throws {
        await mount()
        saveLieuxArchitecture()
        let id = try XCTUnwrap(model.viewScope.activeCollectionID)
        let reference = await settle()

        model.beginRenamingCollection(id: id)
        XCTAssertEqual(model.collectionDraft?.name, "Architecture")
        await waitUntil { self.window.attachedSheet != nil }
        let sheet = try XCTUnwrap(window.attachedSheet)
        await waitUntil { (sheet.firstResponder as? NSTextView)?.isFieldEditor == true }
        XCTAssertEqual((sheet.firstResponder as? NSTextView)?.string, "Architecture", "nom actuel pré-rempli, champ au focus")
        assertLayoutIsStable(await settle(), against: reference, "feuille de renommage")
        model.setCollectionDraftName("Bâtiments")
        model.submitCollectionDraft()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Bâtiments"])
        XCTAssertEqual(model.viewScope.activeCollectionID, id, "renommer ne quitte pas la collection")
        assertLayoutIsStable(await settle(), against: reference, "après renommage")
    }

    // MARK: - Événements clavier remis à un répondeur, jamais au système

    private func typeKey(_ characters: String, into target: NSWindow, to responder: NSResponder? = nil) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: target.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        )!
        (responder ?? target.firstResponder)?.keyDown(with: event)
    }
}
