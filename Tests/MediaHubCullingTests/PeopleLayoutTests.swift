import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Disposition de la vraie `LibraryWindow` avec la section « PERSONNES », la barre de la personne affichée, le
/// bloc « Personnes » du panneau de droite et le message d'une personne sans photo (slice 006, T021 et T026), à la
/// lumière de la régression de la slice 003 : un texte multiligne posé avec `.fixedSize(horizontal: false,
/// vertical: true)` dans un conteneur de largeur flexible faisait passer la taille minimale de la fenêtre de 640
/// à plus de 2 200 points. Ces tests montent la fenêtre entière hors écran (1020 × 640, minimale) et comparent
/// la géométrie avant, pendant et après.
///
/// Ils prouvent la géométrie de la hiérarchie de vues, **pas le rendu graphique** : l'essai dans la vraie fenêtre
/// reste à faire à la main (`quickstart.md`). Aucune touche système.
@MainActor
final class PeopleLayoutTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var expectedPhotos = PeopleLibraryFixtures.photoCount
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!
    private var host: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-people-layout-\(UUID().uuidString)")
        preferencesName = "culling-test-people-layout-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-people-layout")
        try PeopleLibraryFixtures.populate(library)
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
        await waitUntil { self.model.photos.count == self.expectedPhotos && self.model.libraryRun.activeRun == nil }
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

    private func marker(_ name: String) -> LayoutMarker.MarkerView? {
        find(LayoutMarker.MarkerView.self, in: host).first { $0.accessibilityIdentifier() == name }
    }

    private func click(_ target: NSView) async throws {
        if let scroll = target.enclosingScrollView {
            let clip = scroll.contentView
            let before = target.convert(target.bounds, to: nil).minY
            if before < 40 || before > 580 {
                var origin = clip.bounds.origin
                origin.y += 200
                clip.scroll(to: origin)
                scroll.reflectScrolledClipView(clip)
                let after = target.convert(target.bounds, to: nil).minY
                if abs(after - 200) > abs(before - 200) {
                    origin.y -= 400
                    clip.scroll(to: origin)
                    scroll.reflectScrolledClipView(clip)
                }
            }
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        host.layoutSubtreeIfNeeded()
        let area = frame(target)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: area.minX + 12, y: area.midY), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 80_000_000)
    }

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

    private func addManyPeople(_ count: Int = 41, longNames: Bool = true) throws {
        try PeopleLibraryFixtures.populateMany(library, people: count, longNames: longNames)
        expectedPhotos = PeopleLibraryFixtures.photoCount + count + 1
    }

    private func open(_ name: String) throws {
        let person = try XCTUnwrap(model.peopleList.people.first { $0.displayName == name }, name)
        model.selectPerson(nameKey: person.nameKey, displayName: person.displayName)
    }

    /// Hauteur du contenu défilant de la barre latérale et du panneau de droite : prouve que la section et le bloc
    /// sont **rendus** (leur contenu allonge la zone qui défile), sans prétendre à leur apparence.
    private func scrollContentHeights() -> (sidebar: CGFloat, preview: CGFloat) {
        host.layoutSubtreeIfNeeded()
        let scrolls = find(NSScrollView.self, in: host)
        let width = frame(host).width
        func height(where inside: (CGRect) -> Bool) -> CGFloat {
            scrolls.filter { inside(frame($0)) }.map { $0.documentView?.frame.height ?? 0 }.max() ?? 0
        }
        return (height { $0.maxX < 320 }, height { $0.minX > width - 360 })
    }

    // MARK: - Section de la barre latérale

    func testTheSectionWithFortyOnePeopleOfVeryLongNamesKeepsTheMinimumSizeCollapsedAndExpanded() async throws {
        try addManyPeople()
        await mount()
        let reference = try XCTUnwrap(measure())
        await waitUntil { self.model.peopleList.people.count == 41 + 5 - 1 || self.model.peopleList.people.count >= 45 }
        XCTAssertGreaterThanOrEqual(model.peopleList.people.count, 41)
        XCTAssertEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson).count, 8, "huit lignes avant le dépliant")
        assertLayoutIsStable(await settle(), against: reference, "41 personnes aux noms très longs, repliées")

        let collapsedHeight = scrollContentHeights().sidebar
        model.togglePeopleList()
        XCTAssertGreaterThanOrEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson).count, 41)
        assertLayoutIsStable(await settle(), against: reference, "41 personnes aux noms très longs, dépliées")
        XCTAssertGreaterThan(scrollContentHeights().sidebar, collapsedHeight + 33 * 20, "les 33 lignes de plus sont rendues, la barre latérale défile")
        model.togglePeopleList()
        assertLayoutIsStable(await settle(), against: reference, "repliées de nouveau")
    }

    func testTheSectionAndItsLimitLinesAreRenderedAndKeepTheLayout() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        await waitUntil { self.model.peopleList.readLimits == PeopleReadLimits(photosUnread: 3, photosPotentiallyIncomplete: 4) }
        assertLayoutIsStable(await settle(), against: reference, "limites de lecture affichées")
        XCTAssertGreaterThan(scrollContentHeights().sidebar, 150, "la section et ses lignes de limite sont rendues")
    }

    // MARK: - Barre de la personne

    func testThePersonBarWithAVeryLongNameKeepsTheLayoutAtTheNarrowestWindowAndLeavingRestoresIt() async throws {
        try addManyPeople(3)
        await mount()
        let reference = await settle()
        try open("Personne-01 au nom particulièrement long pour éprouver la mise en page")
        let inPerson = await settle()
        XCTAssertEqual(model.displayedPhotoCount, 2)
        assertLayoutIsStable(inPerson, against: reference, "barre « Personne : … » au nom très long")

        model.leavePerson()
        let left = await settle()
        XCTAssertEqual(left, reference, "personne quittée : disposition d'origine")
    }

    func testAPersonWithNoPhotoShowsItsMessageAndKeepsTheLayout() async throws {
        await mount()
        let reference = await settle()
        try open("Camille Durand")
        // Plus aucune photo : on retire le nom du fichier, puis on actualise.
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.9), to: "nom-complet.jpg", in: library)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: library.url("nom-complet.jpg").path)
        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == nil && self.model.displayedPhotos.isEmpty }
        let empty = await settle()
        XCTAssertNotNil(model.viewScope.activePerson)
        assertLayoutIsStable(empty, against: reference, "personne sans photo", checksGrid: false)
        model.leavePerson()
        assertLayoutIsStable(await settle(), against: reference, "personne sans photo quittée")
    }

    // MARK: - Bloc du panneau de droite

    func testThePanelWithAPhotoOfFortyOneLongNamesKeepsTheLayout() async throws {
        try addManyPeople()
        await mount()
        model.selectedPhotoID = nil
        let bare = await settle()
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == "portrait-camille.jpg" }).id
        await waitUntil { self.model.selectedPeopleInfo.state != .pending }
        let reference = await settle()
        XCTAssertEqual(reference.fitting, bare.fitting, "ouvrir l'inspecteur ne change pas la taille minimale")
        XCTAssertEqual(reference.sidebar, bare.sidebar)
        XCTAssertEqual(
            reference.grid.width, bare.grid.width, accuracy: 0.5,
            "la colonne d'inspection déjà réservée ne réduit pas une seconde fois la grille"
        )
        let oneName = scrollContentHeights().preview

        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == "tous.jpg" }).id
        await waitUntil { self.model.selectedPeopleInfo.people.count == 41 }
        XCTAssertEqual(model.selectedPeopleInfo.people.count, 41)
        let full = await settle()
        assertLayoutIsStable(full, against: reference, "une photo à 41 noms très longs")
        XCTAssertGreaterThan(full.grid.height, 150)
        // Slice 035 : la liste est dans la section dépliée. Fermée, elle n'allonge plus le panneau.
        XCTAssertLessThan(scrollContentHeights().preview, oneName + 40 * 20, "section fermée : les 41 noms ne sont pas rendus")
        let toggle = try XCTUnwrap(marker("inspector-toggle-people"))
        try await click(toggle)
        let opened = await settle()
        XCTAssertEqual(
            marker("inspector-row-people")?.accessibilityValue() as? String, "ouvert",
            "cadre \(NSStringFromRect(frame(toggle)))"
        )
        assertLayoutIsStable(opened, against: reference, "41 noms, section ouverte")
        XCTAssertGreaterThan(scrollContentHeights().preview, oneName + 40 * 20, "les 41 noms du bloc sont rendus une fois la section ouverte, le panneau défile")
    }

    func testEveryPanelStateKeepsTheLayoutForEveryFixture() async throws {
        await mount()
        model.selectedPhotoID = nil
        let bare = await settle()
        let paths = ["portrait-camille.jpg", "zone-sans-nom.jpg", "geometrie-invalide.jpg", "regions-non-interpretables.jpg",
                     "jpeg-tronque.jpg", "animation.gif", "heic-mwg.heic", "sidecar-illisible.png", "mot-cle-prenom.jpg"]
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == paths[0] }).id
        await waitUntil { self.model.selectedPeopleInfo.state != .pending }
        let reference = await settle()
        XCTAssertEqual(reference.grid.width, bare.grid.width, accuracy: 0.5)
        XCTAssertEqual(reference.fitting, bare.fitting)
        for path in paths {
            model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
            await waitUntil { self.model.selectedPeopleInfo.state != .pending }
            assertLayoutIsStable(await settle(), against: reference, path)
        }
    }
}
