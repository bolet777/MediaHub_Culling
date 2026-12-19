import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Disposition de la vraie `LibraryWindow` avec la section « Collections », le bloc « Collections »
/// du panneau de droite, la barre de la collection affichée et le message des photos introuvables
/// (slice 005, T002), à la lumière de la régression de la slice 003 : un texte multiligne posé avec
/// `.fixedSize(horizontal: false, vertical: true)` dans un conteneur de largeur flexible faisait passer
/// la taille minimale de la fenêtre de 640 à plus de 2 200 points. Ces tests montent la fenêtre entière
/// hors écran (1020 × 640, minimale) et comparent la géométrie avant, pendant et après.
///
/// Ils prouvent la géométrie de la hiérarchie de vues et le comportement des feuilles (attachées, champ au
/// focus, frappe reçue par le champ), **pas le rendu graphique** ni l'ouverture du vrai menu : l'essai dans
/// la vraie fenêtre reste à faire à la main (`quickstart.md`). Aucune touche système : les événements sont
/// remis au premier répondeur de la fenêtre ou de la feuille.
@MainActor
final class ManualCollectionLayoutTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!
    private var host: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-manual-layout-\(UUID().uuidString)")
        preferencesName = "culling-test-manual-layout-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-manual-layout")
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
        await waitUntil { self.model.photos.count == KeywordFixtures.photoCount && self.model.libraryRun.activeRun == nil }
        await waitUntil { self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle }
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        await settle()
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    // MARK: - Géométrie (même mesure que CollectionLayoutTests)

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

    private func assertLayoutIsStable(
        _ now: Geometry, against reference: Geometry, _ context: String, checksGrid: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(now.fitting, reference.fitting, "\(context) : la taille minimale de la fenêtre a changé", file: file, line: line)
        XCTAssertLessThanOrEqual(now.fitting.height, 640, "\(context) : la fenêtre exigerait plus de 640 pt de haut", file: file, line: line)
        XCTAssertLessThanOrEqual(now.fitting.width, 1020, "\(context) : la fenêtre exigerait plus de 1020 pt de large", file: file, line: line)
        XCTAssertEqual(now.content, reference.content, "\(context) : le contenu a bougé", file: file, line: line)
        XCTAssertEqual(now.split, now.content, "\(context) : le split view doit occuper exactement la fenêtre", file: file, line: line)
        XCTAssertEqual(now.sidebar, reference.sidebar, "\(context) : la barre latérale a changé de dimensions ou de place", file: file, line: line)
        guard checksGrid else { return }
        XCTAssertEqual(now.grid.minX, reference.grid.minX, accuracy: 0.5, "\(context) : colonne centrale déplacée", file: file, line: line)
        XCTAssertEqual(now.grid.width, reference.grid.width, accuracy: 0.5, "\(context) : colonne centrale élargie ou rétrécie", file: file, line: line)
        XCTAssertGreaterThanOrEqual(now.grid.minY, now.content.minY - 0.5, "\(context) : grille sortie de la fenêtre (bas)", file: file, line: line)
        XCTAssertLessThanOrEqual(now.grid.maxY, now.content.maxY + 0.5, "\(context) : grille sortie de la fenêtre (haut coupé)", file: file, line: line)
    }

    // MARK: - Aides

    private let longName = String(repeating: "Collection au nom très long ", count: 3).prefix(80)

    @discardableResult
    private func create(_ name: String) -> Int64? {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName(name)
        model.submitCollectionDraft()
        return model.collectionLists.manualCollections.first { $0.collection.name == name }?.id
    }

    private func typeKey(_ characters: String, into target: NSWindow, to responder: NSResponder? = nil) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: target.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        )!
        (responder ?? target.firstResponder)?.keyDown(with: event)
    }

    // MARK: - Section de la barre latérale

    func testSidebarSectionWithFortyOneCollectionsAndVeryLongNamesKeepsTheMinimumSize() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        create("Une")
        assertLayoutIsStable(await settle(), against: reference, "une collection")
        for index in 0..<40 {
            create("\(index) \(index.isMultiple(of: 2) ? String(longName) : "Court")".prefix(80).description)
        }
        XCTAssertEqual(model.collectionLists.manualCollections.count, 41)
        assertLayoutIsStable(await settle(), against: reference, "41 collections manuelles aux noms très longs")
    }

    // MARK: - Bloc du panneau de droite

    func testTheMembershipBlockWithAPhotoInFortyOneCollectionsOfLongNamesKeepsTheLayout() async throws {
        await mount()
        model.selectedPhotoID = nil
        let bare = await settle()
        model.selectedPhotoID = try XCTUnwrap(model.photos.first).id
        let reference = await settle()
        XCTAssertEqual(reference.fitting, bare.fitting, "ouvrir l'inspecteur ne change pas la taille minimale")
        XCTAssertEqual(reference.sidebar, bare.sidebar)
        XCTAssertEqual(
            reference.grid.width, bare.grid.width, accuracy: 0.5,
            "la colonne d'inspection déjà réservée ne réduit pas une seconde fois la grille"
        )
        XCTAssertTrue(model.selectedPhotoCollections.isEmpty)

        for index in 0..<41 {
            let name = "\(index) \(longName)".prefix(80).description
            let id = try XCTUnwrap(create(name))
            model.addSelectedPhoto(toCollection: id)
        }
        XCTAssertEqual(model.selectedPhotoCollections.count, 41)
        XCTAssertEqual(model.manualCollectionChoices.count, 41)
        let full = await settle()
        assertLayoutIsStable(full, against: reference, "une photo dans 41 collections de noms très longs")
        XCTAssertGreaterThan(full.grid.height, 150)
    }

    func testTheMenuOffersOnlyManualCollectionsOfTheLibraryAndNothingIsListedWithoutASelectedPhoto() async throws {
        await mount()
        create("Alpha")
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertTrue(model.selectedPhotoCollections.isEmpty, "sans photo sélectionnée : aucune ligne dans le bloc")

        model.selectedPhotoID = try XCTUnwrap(model.photos.first).id
        await settle()
        XCTAssertEqual(model.manualCollectionChoices.map(\.collection.name), ["Alpha"])
        XCTAssertTrue(model.manualCollectionChoices.allSatisfy { $0.collection.kind == .manual })
    }

    // MARK: - Collection affichée : barre, message, grille vide

    func testTheCollectionBarAndTheMissingNoticeKeepTheLayoutAtTheNarrowestWindow() async throws {
        await mount()
        let reference = await settle()
        let id = try XCTUnwrap(create(String(longName)))
        for index in [3, 7, 11] {
            model.selectedPhotoID = model.photos[index].id
            model.addSelectedPhoto(toCollection: id)
        }
        // Trois photos ajoutées, puis trois lignes introuvables aux chemins très longs (catalogue réel, hors fichiers).
        let catalogFile = support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        let longPath = Array(repeating: "Dossier-au-chemin-très-long", count: 6).joined(separator: "/") + "/IMG_0042.jpg"
        for ghost in 0..<3 {
            try TestCatalog.rawExecute("""
                INSERT INTO cull_member (collection_id, asset_id, added_at, rel_path)
                VALUES (\(id), \(900_000 + ghost), 1, '\(longPath)')
                """, at: catalogFile)
        }
        model.selectManualCollection(id: id)
        model.select(libraryID: try XCTUnwrap(model.selectedLibraryID), restart: true)
        await waitUntil { self.model.collectionLists.manualCollections.first?.missingCount == 3 }
        model.selectManualCollection(id: id)
        let inCollection = await settle()
        XCTAssertEqual(model.activeManualCollection?.missingCount, 3)
        assertLayoutIsStable(inCollection, against: reference, "barre « Collection : … » et message de 3 introuvables")
        XCTAssertGreaterThan(inCollection.grid.height, 100)
        XCTAssertEqual(model.displayedPhotoCount, 3)

        model.leaveCollection()
        let left = await settle()
        XCTAssertEqual(left, reference, "collection quittée : disposition d'origine")
    }

    func testAnEmptyDisplayedCollectionShowsItsMessageAndKeepsTheLayout() async throws {
        await mount()
        let reference = await settle()
        let id = try XCTUnwrap(create("Vide"))
        model.selectManualCollection(id: id)
        let empty = await settle()
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        assertLayoutIsStable(empty, against: reference, "collection vide affichée", checksGrid: false)
        model.leaveCollection()
        assertLayoutIsStable(await settle(), against: reference, "collection vide quittée")
    }

    // MARK: - Feuilles et confirmations

    func testTheManualNameSheetFromAPhotoIsAttachedHasTheFocusAndReceivesTheTypingWithoutDecidingAnything() async throws {
        await mount()
        model.selectedPhotoID = try XCTUnwrap(model.photos.first).id
        let reference = await settle()
        let decisionsBefore = model.decisionState.decisions

        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        await waitUntil { self.window.attachedSheet != nil }
        let sheet = try XCTUnwrap(window.attachedSheet, "la feuille est attachée à la fenêtre")
        await waitUntil { (sheet.firstResponder as? NSTextView)?.isFieldEditor == true }
        let editor = try XCTUnwrap(sheet.firstResponder as? NSTextView, "le champ de nom a le focus à l'ouverture")
        XCTAssertEqual(editor.string, "", "champ vide")
        assertLayoutIsStable(await settle(), against: reference, "feuille de création manuelle ouverte")

        for letter in "pxrU" { typeKey(String(letter), into: sheet) }
        await waitUntil { self.model.collectionDraft?.name == "pxrU" }
        XCTAssertEqual(model.collectionDraft?.name, "pxrU", "la frappe va au champ de nom")
        XCTAssertEqual(model.decisionState.decisions, decisionsBefore, "aucune décision de tri déclenchée")

        let token = model.gridFocusToken
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token, "pas de jeton de focus pendant la feuille")

        let grid = try XCTUnwrap(find(PhotoGridView.self, in: host).first)
        grid.collectionView.windowIsMainAndActive = { _ in true }
        typeKey("x", into: window, to: grid.collectionView)
        XCTAssertEqual(model.decisionState.decisions, decisionsBefore, "feuille attachée : la garde refuse")

        model.cancelCollectionDraft()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertTrue(model.collectionLists.manualCollections.isEmpty, "annuler ne crée rien")
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier est rendu à la grille à la fermeture")
        // La feuille modale peut laisser la grille à ±1 pt tant que AppKit n'a pas fini le layout ;
        // on attend la géométrie de référence exacte avant l'assertion finale (pas de tolérance sur l'égalité).
        await waitUntil(timeout: 3) {
            guard self.window.attachedSheet == nil else { return false }
            return self.measure() == reference
        }
        let closed = try XCTUnwrap(measure())
        XCTAssertEqual(closed, reference)
    }

    func testTheForgetAndDeletionConfirmationsAreAttachedBlockTheSortKeysAndKeepTheLayout() async throws {
        await mount()
        let id = try XCTUnwrap(create("À imprimer"))
        model.selectedPhotoID = model.photos[2].id
        model.addSelectedPhoto(toCollection: id)
        let catalogFile = support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        try TestCatalog.rawExecute("""
            INSERT INTO cull_member (collection_id, asset_id, added_at, rel_path) VALUES (\(id), 900001, 1, 'Lieux/IMG_0042.jpg')
            """, at: catalogFile)
        model.select(libraryID: try XCTUnwrap(model.selectedLibraryID), restart: true)
        await waitUntil { self.model.collectionLists.manualCollections.first?.missingCount == 1 }
        model.selectManualCollection(id: id)
        model.selectedPhotoID = model.displayedPhotos.first?.id
        let reference = await settle()
        let decisionsBefore = model.decisionState.decisions

        // Oubli : confirmation attachée, rien n'est supprimé avant.
        model.requestForgetMissingMembers()
        await waitUntil { self.window.attachedSheet != nil }
        XCTAssertNotNil(window.attachedSheet, "la confirmation d'oubli est attachée à la fenêtre")
        XCTAssertEqual(model.collectionLists.manualCollections.first?.missingCount, 1)
        assertLayoutIsStable(await settle(), against: reference, "confirmation d'oubli ouverte")
        let grid = try XCTUnwrap(find(PhotoGridView.self, in: host).first)
        grid.collectionView.windowIsMainAndActive = { _ in true }
        typeKey("x", into: window, to: grid.collectionView)
        XCTAssertEqual(model.decisionState.decisions, decisionsBefore, "confirmation ouverte : aucune décision de tri")
        model.cancelForgetMissingMembers()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertEqual(model.collectionLists.manualCollections.first?.missingCount, 1, "annuler ne change rien")
        assertLayoutIsStable(await settle(), against: reference, "après annulation de l'oubli")

        model.requestForgetMissingMembers()
        model.confirmForgetMissingMembers()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertEqual(model.collectionLists.manualCollections.first?.missingCount, 0)
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, 1)
        assertLayoutIsStable(await settle(), against: reference, "après oubli", checksGrid: false)

        // Suppression de la collection affichée : confirmation puis retour de la bibliothèque.
        model.requestCollectionDeletion(id: id)
        await waitUntil { self.window.attachedSheet != nil }
        XCTAssertNotNil(window.attachedSheet)
        model.confirmCollectionDeletion()
        await waitUntil { self.window.attachedSheet == nil }
        XCTAssertTrue(model.collectionLists.manualCollections.isEmpty)
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        assertLayoutIsStable(await settle(), against: reference, "après suppression", checksGrid: false)
    }
}
