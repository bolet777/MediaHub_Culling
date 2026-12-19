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
///
/// Slice 096 : ces commandes sont dans la barre d'outils native (cherchées depuis le cadre de la fenêtre). Trier et
/// Affichage sont des menus natifs, lus menu ouvert. Le contenu sous la barre ne garde que les pastilles et les états.
@MainActor
final class FilterBarLayoutTests: XCTestCase {
    /// Commandes de la barre, dans l'ordre (slice 096).
    static let toolbarControls = [
        "filter-search-field", "search-mode-name", "search-mode-content", "filters-button", "sort-button", "display-button",
    ]

    /// Slice 096 (remplace « l'en-tête fermé tient en deux lignes ») : sans critère, les commandes sont dans la barre
    /// d'outils, dans l'ordre, avec leurs libellés et valeurs ; rien d'autre n'y est ; sous la barre, l'en-tête est vide
    /// et la grille commence aussitôt après la bande de période.
    func testTheClosedLibraryShowsItsCommandsInTheToolbarAndNothingAboveTheGrid() async throws {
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

            var frames: [CGRect] = []
            for name in Self.toolbarControls {
                let control = try XCTUnwrap(marker(name, in: view), "\(name) absent à \(context) : \(WindowChrome.describeToolbar(of: window))")
                XCTAssertTrue(WindowChrome.isInToolbar(control), "\(name) hors de la barre à \(context)")
                XCTAssertTrue(WindowChrome.isInsideWindow(control), "\(name) sort de la fenêtre à \(context)")
                frames.append(frame(control))
            }
            let filters = try XCTUnwrap(marker("filters-button", in: view))
            let sort = try XCTUnwrap(marker("sort-button", in: view))
            let display = try XCTUnwrap(marker("display-button", in: view))
            XCTAssertEqual(filters.accessibilityLabel(), "Filtres")
            XCTAssertEqual(sort.accessibilityLabel(), "Trier")
            XCTAssertEqual(sort.accessibilityValue() as? String, "Croissant")
            XCTAssertEqual(display.accessibilityLabel(), "Affichage")
            XCTAssertEqual(display.accessibilityValue() as? String, "Vignettes")
            XCTAssertGreaterThan(frames[0].width, 150, "la recherche reste utilisable à \(context)")
            for index in 1 ..< frames.count {
                XCTAssertGreaterThanOrEqual(
                    frames[index].minX, frames[index - 1].maxX - 1,
                    "\(Self.toolbarControls[index]) est à droite de \(Self.toolbarControls[index - 1]) à \(context)"
                )
                XCTAssertEqual(frames[index].midY, frames[0].midY, accuracy: 3, "\(Self.toolbarControls[index]) sur la ligne de la recherche")
            }

            for name in [
                "filter-chip", "filters-clear-all", "filters-badge", "density-button",
                "decision-filter-button", "star-filter-button", "keyword-list-button", "more-filters-button",
                "save-smart-collection", "filter-panel", "filter-panel-veil", "header-title", "header-counter",
            ] {
                XCTAssertNil(marker(name, in: view), "\(name) ne doit être ni dans la barre ni dans le contenu à \(context)")
            }

            // Sous la barre, rien n'est posé avant la grille que la bande de période (plus strict qu'avant la 096).
            let header = try XCTUnwrap(marker("library-header", in: view), "ancre de l'en-tête absente à \(context)")
            XCTAssertLessThanOrEqual(frame(header).height, 0.5, "l'en-tête vide n'occupe aucune hauteur à \(context)")
            let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first, "grille absente à \(context)")
            let gridTop = view.bounds.height - frame(grid).maxY
            let period = marker("keyword-filter-bar", in: view).map { frame($0).height } ?? 0
            XCTAssertLessThanOrEqual(gridTop, period + 2, "la grille suit la bande de période à \(context) : \(gridTop), bande \(period)")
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
        try assertInside(XCTUnwrap(marker("filters-clear-all", in: view), "« Tout effacer » absent"), view, "tout effacer")
        // Slice 096 : la recherche et « Filtres » sont dans la barre ; aucune commande visible de la barre ne sort
        // de la fenêtre à 1 020 pt.
        for name in Self.toolbarControls {
            let control = try XCTUnwrap(marker(name, in: view), "contrôle absent : \(name)")
            XCTAssertTrue(WindowChrome.isInToolbar(control), "\(name) hors de la barre")
            XCTAssertTrue(WindowChrome.isInsideWindow(control), "\(name) sort de la fenêtre")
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
        // Slice 096 (D3) : au bout de la rangée des pastilles, pas dans la barre.
        let chips = try XCTUnwrap(marker("filter-chips", in: view))
        XCTAssertTrue(frame(chips).insetBy(dx: -1, dy: -1).contains(frame(save)), "le bouton est sur la rangée des pastilles")
        XCTAssertFalse(WindowChrome.isInToolbar(save), "le bouton n'est pas dans la barre")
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
            // Slice 096 : la barre d'outils n'est jamais voilée.
            for name in ["filter-panel-veil", "filter-panel-veil-sidebar", "filter-panel-veil-preview"] {
                let piece = try XCTUnwrap(marker(name, in: view), "\(name) absent à \(context)")
                XCTAssertLessThanOrEqual(frame(piece).maxY, mounted.window.contentLayoutRect.maxY + 1, "\(name) couvre la barre à \(context)")
            }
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
            // Mesuré avec « Trier » et « Affichage » dans l'en-tête : 645,5. Slice 096 : ils sont dans la barre
            // d'outils, et la taille idéale tombe à 640, la fenêtre minimale. Le plafond suit. Les pastilles et
            // « Tout effacer » restent dans la fenêtre de 640 (assertInside, plus bas).
            XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5, "\(context) : \(view.fittingSize.height)")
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
            // Slice 096 : le titre est celui de la fenêtre, dans la barre ; il ne pousse plus le contenu.
            XCTAssertEqual(mounted.window.title, host.model.selectedLibrary?.name, "\(context) : le titre est dans la barre")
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

    /// « Trier » et « Affichage » sont des menus natifs de la barre (slice 096). L'option courante porte la coche du
    /// système. Fermer sans choisir ne change ni l'ordre ni le jeton. **Choisir change l'ordre ou l'affichage** (D5).
    /// Choisir pendant un brouillon de filtres l'abandonne ; ouvrir puis fermer le laisse (D7). Pas de densité.
    func testSortAndDisplayMenusMarkTheCurrentChoiceChangeTheGridAndDensityStaysAbsent() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let mounted = mount(host, NSSize(width: 1280, height: 800))
        let view = mounted.view
        let window = mounted.window
        try await settle(view)
        // L'élément de barre porte le libellé natif (lu par VoiceOver et par le menu de débordement) ; son
        // `NSPopUpButton` n'a pas de titre propre, il est pris dans cet élément.
        func popUp(_ label: String) throws -> NSPopUpButton {
            let item = try XCTUnwrap(
                window.toolbar?.items.first { $0.label == label }, "élément \(label) absent : \(WindowChrome.describeToolbar(of: window))"
            )
            return try XCTUnwrap(WindowChrome.toolbarPopUp(in: item), "menu \(label) absent : \(WindowChrome.describeToolbar(of: window))")
        }

        let before = host.model.displayedPhotos.map(\.id)
        let token = host.model.presentation.revealToken
        var seen = WindowChrome.openMenu(try popUp("Trier"))
        XCTAssertEqual(seen, [.init(title: "Croissant", checked: true), .init(title: "Décroissant", checked: false)])
        try await settle(view)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), before, "fermer sans choisir ne change pas l'ordre")
        XCTAssertEqual(host.model.presentation.revealToken, token)

        WindowChrome.choose("Décroissant", in: try popUp("Trier"))
        try await settle(view)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), before.reversed(), "choisir Décroissant inverse l'ordre affiché")
        XCTAssertEqual(host.model.presentation.sortDirection, .descending)
        XCTAssertEqual(marker("sort-button", in: view)?.accessibilityValue() as? String, "Décroissant")
        seen = WindowChrome.openMenu(try popUp("Trier"))
        XCTAssertEqual(seen.map(\.checked), [false, true], "la coche suit le choix")

        seen = WindowChrome.openMenu(try popUp("Affichage"))
        XCTAssertEqual(seen, [.init(title: "Vignettes", checked: true), .init(title: "Liste", checked: false)])
        WindowChrome.choose("Liste", in: try popUp("Affichage"))
        try await settle(view)
        XCTAssertEqual(host.model.presentation.displayMode, .list, "choisir Liste passe la grille en liste")
        XCTAssertEqual(marker("display-button", in: view)?.accessibilityValue() as? String, "Liste")

        // D7 : ouvrir puis fermer laisse le brouillon ; choisir l'abandonne, sans l'appliquer.
        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.keep)
        try await settle(view)
        WindowChrome.openMenu(try popUp("Trier"))
        try await settle(view)
        XCTAssertTrue(host.model.isFilterPanelOpen, "ouvrir puis fermer le menu laisse le brouillon")
        WindowChrome.choose("Croissant", in: try popUp("Trier"))
        try await settle(view)
        XCTAssertFalse(host.model.isFilterPanelOpen, "choisir abandonne le brouillon")
        XCTAssertTrue(host.model.filterBar.filters.decisions.isEmpty, "le brouillon n'est pas appliqué")
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), before, "le choix s'applique")
        host.model.setDisplayMode(.thumbnails)

        host.model.openFilterPanel()
        try await settle(view)
        XCTAssertNil(marker("density-button", in: view))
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
        // Slice 096 : depuis le cadre de la fenêtre, barre d'outils comprise.
        walk(WindowChrome.root(of: root))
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
