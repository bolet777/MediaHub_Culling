import AppKit
import CullingCore
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 024 : à la largeur minimale (1020 × 640), la barre pleine reste dans la fenêtre, passe à la ligne au lieu
/// de déborder, garde la grille, et n'affiche l'enregistrement que lorsqu'il est possible.
///
/// Slice 026 : l'en-tête compact. Fermé et sans critère, il tient dans la fenêtre minimale. Les anciens contrôles
/// (Décisions, Étoiles, Mots-clés, Plus de filtres, densité) ne sont pas dans l'en-tête : les critères sont dans le panneau.
///
/// Slice 034 : « Trier » et « Affichage » sont à droite de « Filtres ». Les autres absences de l'en-tête restent exigées.
@MainActor
final class FilterBarLayoutTests: XCTestCase {
    /// Hauteur du haut de la fenêtre au haut de la grille, mesurée avant la slice 026 sur les mêmes fixtures
    /// (en-tête fermé, sans critère) : 142,5 pt aux deux tailles de fenêtre.
    /// Mesuré avec le sélecteur Nom | Contenu dans le champ (slice 042, phase 3b).
    static let gridTopBefore: CGFloat = 148.5

    func testTheClosedHeaderIsTwoShortLinesWithSearchAndTheFiltersButtonOnly() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        host.model.selectedPhotoID = nil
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
            let sort = try XCTUnwrap(marker("sort-button", in: view), "« Trier » absent à \(context)")
            let display = try XCTUnwrap(marker("display-button", in: view), "« Affichage » absent à \(context)")
            for (name, control) in [("recherche", search), ("Filtres", filters), ("Trier", sort), ("Affichage", display)] {
                assertInside(control, view, name)
            }
            for (name, control) in [("Filtres", filters), ("Trier", sort)] {
                XCTAssertTrue(
                    frame(header).insetBy(dx: -1, dy: -1).contains(frame(control)),
                    "\(name) n'est pas dans l'en-tête à \(context)"
                )
            }
            XCTAssertEqual(filters.accessibilityLabel(), "Filtres")
            XCTAssertEqual(sort.accessibilityLabel(), "Trier")
            XCTAssertEqual(sort.accessibilityValue() as? String, "Croissant")
            XCTAssertEqual(display.accessibilityLabel(), "Affichage")
            XCTAssertEqual(display.accessibilityValue() as? String, "Vignettes")
            XCTAssertGreaterThan(frame(search).width, 150, "la recherche reste utilisable à \(context)")
            let modeName = try XCTUnwrap(marker("search-mode-name", in: view), "Nom absent à \(context)")
            let modeContent = try XCTUnwrap(marker("search-mode-content", in: view), "Contenu absent à \(context)")
            XCTAssertTrue(frame(search).insetBy(dx: -2, dy: -2).contains(frame(modeName)), "Nom hors recherche")
            XCTAssertTrue(frame(search).insetBy(dx: -2, dy: -2).contains(frame(modeContent)), "Contenu hors recherche")
            let sortFrame = frame(sort)
            let searchFrame = frame(search)
            if sortFrame.minY <= searchFrame.maxY + 1 {
                XCTAssertGreaterThanOrEqual(
                    sortFrame.minX, searchFrame.maxX - 2,
                    "Trier chevauche la recherche (recherche maxX=\(searchFrame.maxX), Trier minX=\(sortFrame.minX)) à \(context)"
                )
            }
            // Sur la rangée de la recherche, les boutons prennent sa hauteur.
            for (name, control) in [("Filtres", filters), ("Trier", sort), ("Affichage", display)]
            where abs(frame(control).midY - searchFrame.midY) < 2 {
                XCTAssertEqual(frame(control).height, searchFrame.height, accuracy: 1, "\(name) n'a pas la hauteur de la recherche à \(context)")
            }
            XCTAssertEqual(frame(filters).midY, searchFrame.midY, accuracy: 2, "Filtres reste sur la rangée de la recherche à \(context)")
            if size.width > 1200 {
                XCTAssertGreaterThan(frame(sort).minX, frame(filters).maxX - 1, "Trier est à droite de Filtres")
                XCTAssertGreaterThan(frame(display).minX, frame(sort).maxX - 1, "Affichage est à droite de Trier")
                XCTAssertEqual(frame(filters).midY, frame(sort).midY, accuracy: 2)
                XCTAssertEqual(frame(sort).midY, frame(display).midY, accuracy: 2)
            }

            for name in [
                "filter-chip", "filters-clear-all", "filters-badge", "density-button",
                "decision-filter-button", "star-filter-button", "keyword-list-button", "more-filters-button",
                "save-smart-collection", "filter-panel", "filter-panel-veil",
            ] {
                XCTAssertNil(marker(name, in: view), "\(name) ne doit pas être dans l'en-tête fermé à \(context)")
            }

            // Plus court que l'en-tête d'avant, à fenêtre égale ; la grille commence aussitôt dessous.
            let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first, "grille absente à \(context)")
            let gridTop = view.bounds.height - frame(grid).maxY
            if size.width > 1200 {
                XCTAssertLessThan(gridTop, Self.gridTopBefore + 6, "fenêtre large : l'en-tête reste compact à \(context) : \(gridTop)")
            } else {
                XCTAssertLessThan(
                    gridTop, Self.gridTopBefore,
                    "fenêtre étroite : le retour à la ligne reste plus court que l'en-tête d'avant la slice 026 à \(context) : \(gridTop)"
                )
            }
            XCTAssertGreaterThanOrEqual(frame(grid).maxY, frame(header).minY - 400, "la grille suit l'en-tête")
            XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5, context)
            XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5, context)
            if let root = ProcessInfo.processInfo.environment["PRESENTATION_SNAPSHOT"] {
                let folder = URL(fileURLWithPath: root, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try snapshot(view, to: folder.appendingPathComponent("vignettes-\(Int(size.width)).png").path)
                host.model.setDisplayMode(.list)
                try await settle(view)
                try snapshot(view, to: folder.appendingPathComponent("liste-\(Int(size.width)).png").path)
                host.model.setDisplayMode(.thumbnails)
                try await settle(view)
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
        // Depuis la tranche 035, la colonne d'aperçu n'existe que lorsqu'une photo est sélectionnée.
        try host.select(["2024/03/a.jpg"])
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
            // Mesuré avec « Trier » et « Affichage » : la taille idéale passe à 645,5. Les pastilles,
            // le titre et « Tout effacer » restent dans la fenêtre de 640 (assertInside, plus bas).
            XCTAssertLessThanOrEqual(view.fittingSize.height, 646, "\(context) : \(view.fittingSize.height)")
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

    /// « Trier » et « Affichage » sont dans l'en-tête. Le choix courant est marqué. Échap ferme sans changer
    /// l'ordre. Le bouton de densité reste absent, panneau ouvert compris.
    func testSortAndDisplayMenusMarkTheCurrentChoiceAndDensityStaysAbsent() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let mounted = mount(host, NSSize(width: 1280, height: 800))
        let view = mounted.view
        try await settle(view)

        host.model.togglePresentationMenu(.sort)
        try await settle(view)
        let sortOptions = markers("sort-option", in: view)
        XCTAssertEqual(sortOptions.map { $0.accessibilityLabel() ?? "" }, ["Croissant", "Décroissant"])
        XCTAssertEqual(sortOptions.first?.accessibilityValue() as? String, "choisi")
        let before = host.model.displayedPhotos.map(\.id)
        let token = host.model.presentation.revealToken
        host.model.closePresentationMenu()
        try await settle(view)
        XCTAssertNil(host.model.presentation.openMenu)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), before)
        XCTAssertEqual(host.model.presentation.revealToken, token)
        XCTAssertTrue(markers("sort-option", in: view).isEmpty)

        host.model.togglePresentationMenu(.display)
        try await settle(view)
        let displayOptions = markers("display-option", in: view)
        XCTAssertEqual(displayOptions.map { $0.accessibilityLabel() ?? "" }, ["Vignettes", "Liste"])
        XCTAssertEqual(displayOptions.first?.accessibilityValue() as? String, "choisi")
        host.model.closePresentationMenu()

        if let root = ProcessInfo.processInfo.environment["PRESENTATION_SNAPSHOT"] {
            host.model.togglePresentationMenu(.sort)
            try await settle(view)
            let folder = URL(fileURLWithPath: root, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try snapshot(view, to: folder.appendingPathComponent("menu-trier-1280.png").path)
            host.model.closePresentationMenu()
        }

        host.model.openFilterPanel()
        try await settle(view)
        XCTAssertNil(marker("density-button", in: view))
        XCTAssertNil(host.model.presentation.openMenu)
        mounted.window.orderOut(nil)

        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/MediaHubCulling")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 10, "le dossier des sources est trouvé")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("density-button"), "bouton de densité dans \(file.lastPathComponent)")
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
