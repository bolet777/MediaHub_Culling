import AppKit
import CullingCore
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 024 : à la largeur minimale (1020 × 640), la barre pleine reste dans la fenêtre, passe à la ligne au lieu
/// de déborder, garde la grille, et n'affiche l'enregistrement que lorsqu'il est possible.
///
/// Slice 026 : l'en-tête compact. Fermé et sans critère, il tient sur deux lignes (nom et compteur, puis recherche et
/// « Filtres »), sans pastille, sans badge, sans bouton « Trier » ni « Affichage ». Les anciens contrôles
/// (Décisions, Étoiles, Mots-clés, Plus de filtres) ne sont plus dans l'en-tête : ils sont dans le panneau. Les
/// assertions de la 024 qui exigeaient ces boutons dans la barre fermée sont réécrites parce que la règle a changé
/// (voir `specs/026-compact-filter-header/verification.md`).
@MainActor
final class FilterBarLayoutTests: XCTestCase {
    /// Hauteur du haut de la fenêtre au haut de la grille, mesurée avant la slice 026 sur les mêmes fixtures
    /// (en-tête fermé, sans critère) : 142,5 pt aux deux tailles de fenêtre.
    static let gridTopBefore: CGFloat = 142.5

    func testTheClosedHeaderIsTwoShortLinesWithSearchAndTheFiltersButtonOnly() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        for size in [NSSize(width: 1020, height: 640), NSSize(width: 1280, height: 800)] {
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .resizable], backing: .buffered, defer: false
            )
            let view = NSHostingView(rootView: AnyView(
                LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
            ))
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            window.setContentSize(size)
            try await settle(view)
            let context = "\(Int(size.width)) × \(Int(size.height))"

            let header = try XCTUnwrap(marker("library-header", in: view), "en-tête absent à \(context)")
            let search = try XCTUnwrap(marker("filter-search-field", in: view), "recherche absente à \(context)")
            let filters = try XCTUnwrap(marker("filters-button", in: view), "« Filtres » absent à \(context)")
            for (name, control) in [("recherche", search), ("Filtres", filters)] {
                assertInside(control, view, name)
                XCTAssertTrue(
                    frame(header).insetBy(dx: -1, dy: -1).contains(frame(control)),
                    "\(name) n'est pas dans l'en-tête à \(context)"
                )
            }
            XCTAssertEqual(filters.accessibilityLabel(), "Filtres")
            XCTAssertGreaterThan(frame(search).width, 150, "la recherche reste utilisable à \(context)")

            // Rien d'autre que ces deux lignes : ni pastille, ni badge, ni Trier, ni Affichage, ni anciens contrôles.
            for name in [
                "filter-chip", "filters-clear-all", "filters-badge", "sort-button", "display-button",
                "decision-filter-button", "star-filter-button", "keyword-list-button", "more-filters-button",
                "save-smart-collection", "filter-panel", "filter-panel-veil",
            ] {
                XCTAssertNil(marker(name, in: view), "\(name) ne doit pas être dans l'en-tête fermé à \(context)")
            }

            // Plus court que l'en-tête d'avant, à fenêtre égale ; la grille commence aussitôt dessous.
            let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first, "grille absente à \(context)")
            let gridTop = view.bounds.height - frame(grid).maxY
            XCTAssertLessThan(gridTop, Self.gridTopBefore - 50, "l'en-tête compact doit gagner de la place à \(context) : \(gridTop)")
            XCTAssertGreaterThanOrEqual(frame(grid).maxY, frame(header).minY - 400, "la grille suit l'en-tête")
            XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5, context)
            XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5, context)
            if size.width > 1200 {
                // Fenêtre large : la recherche et « Filtres » tiennent sur une ligne.
                XCTAssertEqual(frame(search).midY, frame(filters).midY, accuracy: 2, "une seule ligne à \(context)")
            }
            if let path = ProcessInfo.processInfo.environment["FILTERBAR_SNAPSHOT_CLOSED"] {
                try snapshot(view, to: "\(path)-\(Int(size.width)).png")
            }
            window.orderOut(nil)
        }
    }

    func testTheFullBarStaysInsideTheMinimumWindowAndOnlyOffersWhatWorks() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        try await settle(view)

        let empty = view.fittingSize

        // Toutes les catégories à la fois, plus les quatre décisions : les pastilles passent à la ligne.
        DecisionChoice.allCases.forEach { host.model.toggleDecisionFilter($0) }
        host.model.setStarFilter(.atLeast(4))
        host.model.setFilterSearchText("IMG_très_long_nom_de_fichier")
        host.model.toggleFormatFilter(.jpeg)
        host.model.toggleFormatFilter(.heic)
        try await settle(view)

        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        XCTAssertEqual(view.fittingSize.width, empty.width, accuracy: 0.5, "les chips ne changent pas la largeur minimale")
        for name in ["filter-search-field", "filters-button", "filters-clear-all"] {
            let control = try XCTUnwrap(marker(name, in: view), "contrôle absent : \(name)")
            assertInside(control, view, name)
        }
        let chips = markers("filter-chip", in: view)
        XCTAssertEqual(chips.count, host.model.filterChips.count, "une chip par critère actif")
        chips.forEach { assertInside($0, view, "chip") }
        XCTAssertEqual(marker("filters-button", in: view)?.accessibilityValue() as? String, "\(host.model.filterChips.count) filtres appliqués")

        // Rien ne correspond : la grille laisse place à un message, la barre et « Tout effacer » restent.
        XCTAssertTrue(host.model.displayedPhotos.isEmpty)
        XCTAssertNil(find(PhotoGridView.self, in: view).first)
        try assertInside(XCTUnwrap(marker("filters-clear-all", in: view)), view, "tout effacer")

        if let path = ProcessInfo.processInfo.environment["FILTERBAR_SNAPSHOT"] {
            try snapshot(view, to: path)
        }

        host.model.clearAllFilters()
        try await settle(view)
        XCTAssertNil(marker("filters-clear-all", in: view))
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "la grille revient")
        XCTAssertEqual(view.fittingSize.width, empty.width, accuracy: 0.5)
        window.orderOut(nil)
    }

    func testSavingIsOfferedForALibraryCombinationAndHiddenInAnotherView() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))

        host.model.toggleDecisionFilter(.undecided)
        try await settle(view)
        let save = try XCTUnwrap(marker("save-smart-collection", in: view), "le bouton d'enregistrement manque")
        assertInside(save, view, "enregistrer")
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        if let path = ProcessInfo.processInfo.environment["FILTERBAR_SNAPSHOT2"] {
            try snapshot(view, to: path)
        }

        host.model.selectPeriod(.year(2024))
        try await settle(view)
        XCTAssertNil(marker("save-smart-collection", in: view), "dans une période, la combinaison n'est pas reproductible")
        XCTAssertNotNil(marker("filters-clear-all", in: view), "mais les filtres restent effaçables")
        window.orderOut(nil)
    }

    // MARK: - Panneau (slice 026)

    private struct Mounted {
        let window: NSWindow
        let view: NSHostingView<AnyView>
    }

    private func mount(_ host: SelectionTestHost, _ size: NSSize) -> Mounted {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(size)
        return Mounted(window: window, view: view)
    }

    /// T009 : le panneau est posé **sur** la grille. Ouvert ou fermé, la grille garde la même origine et la même taille,
    /// à 1 020 × 640 et sur une fenêtre large. Un contenu plus haut que l'espace défile et reste dans la fenêtre.
    func testTheOpenPanelNeverMovesTheGridAndStaysInsideTheWindow() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        for size in [NSSize(width: 1020, height: 640), NSSize(width: 1280, height: 800)] {
            let mounted = mount(host, size)
            let view = mounted.view
            try await settle(view)
            let context = "\(Int(size.width)) × \(Int(size.height))"
            let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first, "grille absente à \(context)")
            let gridClosed = frame(grid)
            let headerClosed = frame(try XCTUnwrap(marker("library-header", in: view)))
            let fitting = view.fittingSize

            host.model.openFilterPanel()
            try await settle(view)
            let panel = try XCTUnwrap(marker("filter-panel", in: view), "panneau absent à \(context)")
            let veil = try XCTUnwrap(marker("filter-panel-veil", in: view), "voile absent à \(context)")
            XCTAssertEqual(frame(grid), gridClosed, "la grille ne bouge pas, panneau ouvert, à \(context)")
            XCTAssertEqual(frame(try XCTUnwrap(marker("library-header", in: view))), headerClosed, "l'en-tête ne bouge pas à \(context)")
            XCTAssertEqual(view.fittingSize, fitting, "la taille minimale ne change pas à \(context)")
            // Le voile couvre la grille mais pas l'en-tête ; le panneau est sous l'en-tête.
            XCTAssertTrue(frame(veil).insetBy(dx: -1, dy: -1).contains(gridClosed), "le voile couvre la grille à \(context)")
            XCTAssertLessThanOrEqual(frame(veil).maxY, headerClosed.minY + 1, "le voile ne couvre pas l'en-tête à \(context)")
            XCTAssertLessThanOrEqual(frame(panel).maxY, headerClosed.minY + 6, "le panneau est sous l'en-tête à \(context)")
            assertInside(panel, view, "panneau")
            for name in ["filter-panel-apply", "filter-panel-close"] {
                assertInside(try XCTUnwrap(marker(name, in: view), "\(name) absent à \(context)"), view, name)
            }
            XCTAssertNotNil(marker("filter-panel-veil-sidebar", in: view), "la barre latérale est voilée")
            XCTAssertNotNil(marker("filter-panel-veil-preview", in: view), "l'aperçu est voilé")

            // La liste des mots-clés grandit le panneau, jamais la grille : le panneau défile et reste dans la fenêtre.
            host.model.loadKeywordList()
            try await settle(view)
            XCTAssertEqual(frame(grid), gridClosed, "la grille ne bouge pas, liste ouverte, à \(context)")
            XCTAssertEqual(view.fittingSize, fitting, "liste ouverte : taille minimale inchangée à \(context)")
            let tall = try XCTUnwrap(marker("filter-panel", in: view))
            assertInside(tall, view, "panneau avec la liste")
            XCTAssertLessThanOrEqual(frame(tall).maxY, headerClosed.minY + 6, context)
            let scroll = try XCTUnwrap(marker("filter-panel-scroll", in: view))
            XCTAssertLessThan(frame(scroll).height, frame(tall).height, "le défilement est dans le panneau, pied compris")
            for name in ["filter-panel-apply", "filter-panel-close"] {
                assertInside(try XCTUnwrap(marker(name, in: view)), view, "\(name) liste ouverte")
            }
            if size.height < 700 {
                // Fenêtre minimale : le contenu complet est plus haut que la place : le panneau a atteint son plafond.
                XCTAssertLessThanOrEqual(frame(tall).height, size.height - (size.height - headerClosed.minY) + 1, context)
            }

            host.model.abandonFilterDraft()
            try await settle(view)
            XCTAssertNil(marker("filter-panel", in: view), "abandonner retire le panneau à \(context)")
            XCTAssertNil(marker("filter-panel-veil", in: view))
            XCTAssertEqual(frame(grid), gridClosed, "après abandon, la grille est là où elle était à \(context)")
            mounted.window.orderOut(nil)
        }
    }

    /// T019 et T021 : au moins dix pastilles et un titre long à 1 020 pt. Les pastilles passent à la ligne,
    /// « Tout effacer » reste visible, rien ne sort de la fenêtre, et pendant que le panneau est ouvert les pastilles
    /// restent au-dessus du voile et du panneau : un seul clic les atteint.
    func testManyChipsWrapAndStayReachableWhileThePanelIsOpen() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let mounted = mount(host, NSSize(width: 1020, height: 640))
        let view = mounted.view
        try await settle(view)
        let empty = view.fittingSize

        DecisionChoice.allCases.forEach { host.model.toggleDecisionFilter($0) }
        host.model.setStarFilter(.atLeast(4))
        host.model.setFilterSearchText("IMG_très_long_nom_de_fichier")
        FileFormat.allCases.forEach { host.model.toggleFormatFilter($0) }
        XCTAssertGreaterThanOrEqual(host.model.filterChips.count, 10)
        try await settle(view)

        func check(_ context: String) throws {
            XCTAssertEqual(view.fittingSize.width, empty.width, accuracy: 0.5, "\(context) : la largeur minimale ne change pas")
            XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5, context)
            let header = markerFrame("library-header")
            let chips = markers("filter-chip", in: view)
            XCTAssertEqual(chips.count, host.model.filterChips.count, context)
            for chip in chips {
                assertInside(chip, view, "chip \(context)")
                XCTAssertTrue(header.insetBy(dx: -1, dy: -1).contains(frame(chip)), "\(context) : la pastille est dans l'en-tête")
            }
            XCTAssertGreaterThan(Set(chips.map { Int(frame($0).midY) }).count, 1, "\(context) : les pastilles passent à la ligne")
            let clear = marker("filters-clear-all", in: view)
            XCTAssertNotNil(clear, "\(context) : « Tout effacer » reste visible")
            if let clear {
                assertInside(clear, view, "tout effacer \(context)")
                XCTAssertGreaterThan(frame(clear).width, 30)
            }
            let title = marker("header-title", in: view)
            XCTAssertNotNil(title)
            if let title { assertInside(title, view, "titre \(context)") }
        }
        func markerFrame(_ name: String) -> CGRect { self.frame(self.marker(name, in: view)!) }

        try check("panneau fermé")
        host.model.openFilterPanel()
        try await settle(view)
        try check("panneau ouvert")
        let header = markerFrame("library-header")
        let panel = try XCTUnwrap(marker("filter-panel", in: view))
        let veil = try XCTUnwrap(marker("filter-panel-veil", in: view))
        XCTAssertLessThanOrEqual(frame(panel).maxY, header.minY + 6, "le panneau est sous les pastilles")
        XCTAssertLessThanOrEqual(frame(veil).maxY, header.minY + 1, "le voile est sous les pastilles")
        for chip in markers("filter-chip", in: view) {
            XCTAssertFalse(frame(chip).intersects(frame(panel)), "une pastille n'est pas sous le panneau")
            XCTAssertFalse(frame(chip).intersects(frame(veil)), "une pastille n'est pas sous le voile")
        }
        let clear = try XCTUnwrap(marker("filters-clear-all", in: view))
        XCTAssertFalse(frame(clear).intersects(frame(veil)), "« Tout effacer » n'est pas sous le voile")
        XCTAssertFalse(frame(clear).intersects(frame(panel)))

        // Un clic sur une pastille : l'effet est écrit et la session prend fin.
        host.model.removeFilterChip(.stars)
        try await settle(view)
        XCTAssertNil(marker("filter-panel", in: view), "le geste a terminé la session")
        XCTAssertNil(marker("filter-panel-veil", in: view))
        mounted.window.orderOut(nil)
    }

    /// T022 : l'en-tête n'a ni « Trier » ni « Affichage ». L'ordre reste le chemin relatif et la densité reste celle de
    /// `GridMetrics` : aucune source de l'application n'offre ces commandes.
    func testThereIsNoSortOrDisplayControlAnywhere() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let mounted = mount(host, NSSize(width: 1020, height: 640))
        let view = mounted.view
        try await settle(view)
        for scene in ["fermé", "ouvert"] {
            if scene == "ouvert" { host.model.openFilterPanel(); try await settle(view) }
            for name in ["sort-button", "display-button", "sort-menu", "display-menu", "density-button"] {
                XCTAssertNil(marker(name, in: view), "\(name) ne doit exister nulle part (\(scene))")
            }
            var texts: [String] = []
            func walk(_ node: NSView) {
                if let field = node as? NSTextField { texts.append(field.stringValue) }
                let label = node.accessibilityLabel() ?? ""
                if !label.isEmpty { texts.append(label) }
                node.subviews.forEach(walk)
            }
            walk(view)
            XCTAssertFalse(texts.contains { $0 == "Trier" || $0 == "Affichage" }, "aucun libellé « Trier » ou « Affichage » (\(scene))")
        }
        mounted.window.orderOut(nil)

        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/MediaHubCulling")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 10, "le dossier des sources est trouvé")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("\"Trier\""), "« Trier » dans \(file.lastPathComponent)")
            XCTAssertFalse(text.contains("\"Affichage\""), "« Affichage » dans \(file.lastPathComponent)")
        }
    }

    // MARK: - Aides

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 250_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func assertInside(_ control: NSView, _ root: NSView, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let content = root.convert(root.bounds, to: nil)
        let frame = control.convert(control.bounds, to: nil)
        XCTAssertTrue(
            content.insetBy(dx: -1, dy: -1).contains(frame), "\(name) sort de la fenêtre : \(frame)", file: file, line: line
        )
    }

    private func snapshot(_ view: NSView, to path: String) throws {
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path))
    }

    private func markers(_ name: String, in root: NSView) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name { found.append(marker) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? { markers(name, in: root).first }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
