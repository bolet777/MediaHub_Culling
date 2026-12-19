import AppKit
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 026 : les gestes du panneau dans une vraie fenêtre (hors écran du point de vue du modèle, mais avec un
/// vrai `NSWindow`, un vrai répondeur et de vrais événements clavier envoyés à la fenêtre).
@MainActor
final class FilterPanelInteractionTests: XCTestCase {
    private func mount(_ host: SelectionTestHost) async throws -> (NSWindow, NSHostingView<AnyView>) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        try await settle(view)
        return (window, view)
    }

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        view.layoutSubtreeIfNeeded()
    }

  private func waitUntil(
        timeout: TimeInterval = 6,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ condition: () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTFail("délai dépassé", file: file, line: line)
    }

    private func key(_ code: UInt16, in window: NSWindow) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: code
            )!
            window.sendEvent(event)
        }
    }

    func testEscapeAbandonsThePanelAndNothingIsApplied() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)
        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.keep)
        try await settle(view)
        XCTAssertTrue(host.model.isFilterPanelOpen)
        key(53, in: window)
        try await settle(view)
        XCTAssertFalse(host.model.isFilterPanelOpen, "Échap ferme le panneau")
        XCTAssertEqual(host.model.filterPanel.phase, .absent)
        XCTAssertTrue(host.model.filterBar.filters.isEmpty, "rien n'est appliqué")
        window.orderOut(nil)
    }

    func testReturnAppliesTheDraft() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)
        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.keep)
        try await settle(view)
        key(36, in: window)
        try await settle(view)
        XCTAssertEqual(host.model.filterBar.filters.decisions, [.keep], "Entrée applique")
        XCTAssertFalse(host.model.isFilterPanelOpen)
        window.orderOut(nil)
    }

    func testClicksOnFiltersTheVeilAndAChipReachTheirTargetWithOneClick() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)

        // « Filtres » ouvre, un second clic abandonne.
        try click(marker("filters-button", in: view), in: window)
        try await settle(view)
        XCTAssertTrue(host.model.isFilterPanelOpen, "un clic sur Filtres ouvre le panneau")
        host.model.toggleDraftDecision(.keep)
        try click(marker("filters-button", in: view), in: window)
        try await settle(view)
        XCTAssertFalse(host.model.isFilterPanelOpen, "un second clic abandonne")
        XCTAssertTrue(host.model.filterBar.filters.isEmpty)

        // Un clic sur le voile (bande de grille à gauche du panneau) abandonne.
        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.keep)
        try await settle(view)
        let veil = frame(try XCTUnwrap(marker("filter-panel-veil", in: view)))
        let panel = frame(try XCTUnwrap(marker("filter-panel", in: view)))
        XCTAssertGreaterThan(panel.minX - veil.minX, 20, "une bande de voile reste visible à gauche du panneau")
        try clickPoint(CGPoint(x: veil.minX + 10, y: veil.midY), in: window)
        try await settle(view)
        XCTAssertFalse(host.model.isFilterPanelOpen, "un clic sur le voile de la grille abandonne")
        XCTAssertTrue(host.model.filterBar.filters.isEmpty, "rien n'est appliqué")

        // Le voile de la barre latérale et celui de l'aperçu abandonnent aussi.
        // La colonne d'aperçu n'est présente que si une photo est sélectionnée.
        try host.select(["2024/03/a.jpg"])
        try await settle(view)
        for name in ["filter-panel-veil-sidebar", "filter-panel-veil-preview"] {
            host.model.openFilterPanel()
            host.model.toggleDraftDecision(.keep)
            try await settle(view)
            try click(marker(name, in: view), in: window)
            try await settle(view)
            XCTAssertFalse(host.model.isFilterPanelOpen, "un clic sur \(name) abandonne")
            XCTAssertTrue(host.model.filterBar.filters.isEmpty)
        }

        // Un clic sur une pastille, panneau ouvert : une pastille retirée d'un seul clic, la session terminée.
        host.model.toggleDecisionFilter(.keep)
        host.model.setStarFilter(.atLeast(2))
        try await settle(view)
        host.model.openFilterPanel()
        host.model.toggleDraftDecision(.reject)
        try await settle(view)
        let chip = try XCTUnwrap(markers("filter-chip", in: view).first { $0.accessibilityLabel() == "Au moins 2 étoiles" })
        try click(chip, in: window)
        try await settle(view)
        XCTAssertNil(host.model.filterBar.filters.stars, "la pastille est retirée d'un seul clic")
        XCTAssertEqual(host.model.filterBar.filters.decisions, [.keep], "le brouillon n'est pas appliqué")
        XCTAssertFalse(host.model.isFilterPanelOpen, "le geste termine la session")
        window.orderOut(nil)
    }

    /// Le parcours entier à la souris : ouvrir, déployer une section, choisir, appliquer. Le focus revient à la grille.
    func testChoosingInASectionThenApplyingWritesTheFiltersAndGivesTheKeyboardBackToTheGrid() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)

        try click(marker("filters-button", in: view), in: window)
        try await settle(view)
        XCTAssertNil(markers("filter-option", in: view).first, "les sections sont repliées à l'ouverture")
        try click(marker("filter-section-decisions", in: view), in: window)
        try await settle(view)
        let keep = try XCTUnwrap(markers("filter-option", in: view).first { $0.accessibilityLabel() == "Sans décision" })
        try click(keep, in: window)
        try await settle(view)
        XCTAssertEqual(host.model.filterPanel.draft?.decisions, [.undecided], "le choix écrit le brouillon")
        XCTAssertTrue(host.model.filterBar.filters.isEmpty, "rien n'est appliqué avant « Appliquer »")
        XCTAssertEqual(host.model.displayedPhotoCount, 8)
        XCTAssertEqual(
            markers("filter-option", in: view).first { $0.accessibilityLabel() == "Sans décision" }?.accessibilityValue() as? String, "choisi"
        )
        XCTAssertEqual(marker("filter-section-decisions", in: view)?.accessibilityValue() as? String, "actif")
        XCTAssertNil(marker("filters-badge", in: view), "le badge ne compte pas le brouillon")

        try click(marker("filter-panel-apply", in: view), in: window)
        try await settle(view)
        XCTAssertEqual(host.model.filterBar.filters.decisions, [.undecided])
        XCTAssertFalse(host.model.isFilterPanelOpen)
        XCTAssertNil(marker("filter-panel", in: view))
        XCTAssertEqual(marker("filters-badge", in: view)?.accessibilityLabel(), "1", "le badge compte la condition appliquée")
        let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first)
        let responder = window.firstResponder as? NSView
        XCTAssertTrue(responder === grid || responder?.isDescendant(of: grid) == true, "le clavier est rendu à la grille : \(String(describing: window.firstResponder))")

        // « Fermer » abandonne : rien n'est écrit, et la grille ne reprend pas le clavier (il revient à « Filtres »).
        try click(marker("filters-button", in: view), in: window)
        try await settle(view)
        try click(marker("filter-section-stars", in: view), in: window)
        try await settle(view)
        try click(markers("filter-option", in: view).first { $0.accessibilityLabel() == "Au moins 3 étoiles" }, in: window)
        try await settle(view)
        XCTAssertEqual(host.model.filterPanel.draft?.stars, .atLeast(3))
        try click(marker("filter-panel-close", in: view), in: window)
        try await settle(view)
        XCTAssertNil(host.model.filterBar.filters.stars, "Fermer n'applique rien")
        XCTAssertFalse(host.model.isFilterPanelOpen)
        let after = window.firstResponder as? NSView
        XCTAssertFalse(after === grid || after?.isDescendant(of: grid) == true, "la grille ne vole pas le focus après un abandon")
        window.orderOut(nil)
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    /// Le dialogue à trois choix est une vraie feuille de la fenêtre ; Échap vaut « Annuler » et réaffiche le panneau.
    func testTheSaveDialogIsARealSheetAndEscapeCancelsIt() async throws {
        guard ProcessInfo.processInfo.environment["CULLING_FILTER_PANEL_SHEET_TEST"] == "1" else {
            throw XCTSkip("CULLING_FILTER_PANEL_SHEET_TEST=1 — voir Tests/README.md § UI feuille filtre")
        }
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)
        host.model.toggleDecisionFilter(.undecided)
        host.model.openFilterPanel()
        host.model.setDraftStars(.atLeast(3))
        try await settle(view)
        try click(marker("save-smart-collection-panel", in: view), in: window)
        try await settle(view)
        window.makeKeyAndOrderFront(nil)
        XCTAssertTrue(host.model.isFilterSavePromptPresented, "le bouton du panneau demande le dialogue")
        XCTAssertNil(host.model.collectionDraft, "jamais le dialogue et la feuille ensemble")
        XCTAssertNil(marker("filter-panel", in: view), "le panneau est tenu, pas affiché")
        try await waitUntil { window.attachedSheet != nil && host.model.isFilterSavePromptPresented }
        let attached = try XCTUnwrap(window.attachedSheet, "le dialogue est présenté comme feuille de la fenêtre")
        attached.makeKeyAndOrderFront(nil)
        try await waitUntil { attached.isKeyWindow || attached.isMainWindow }
        let buttons = attached.contentView.map { Self.buttonTitles(in: $0) } ?? []
        XCTAssertEqual(
            Set(buttons), ["Appliquer puis enregistrer", "Enregistrer les critères appliqués", "Annuler"], "les trois choix : \(buttons)"
        )
        XCTAssertTrue(host.model.filterBar.filters.stars == nil, "rien n'est appliqué par le dialogue")
        // `NSApp.sendEvent` propose d'abord l'équivalent clavier à la fenêtre : c'est ce que fait Échap sur une feuille.
        let escape = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: attached.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false, keyCode: 53
        ))
        XCTAssertTrue(attached.performKeyEquivalent(with: escape), "la feuille traite Échap")
        try await waitUntil {
            !host.model.isFilterSavePromptPresented && host.model.filterPanel.phase == .open
        }
        XCTAssertFalse(host.model.isFilterSavePromptPresented, "Échap vaut Annuler")
        XCTAssertEqual(host.model.filterPanel.phase, .open, "le panneau revient")
        XCTAssertEqual(host.model.filterPanel.draft?.stars, .atLeast(3), "avec le même brouillon")
        try await waitUntil { marker("filter-panel", in: view) != nil }
        XCTAssertNotNil(marker("filter-panel", in: view))
        window.orderOut(nil)
    }

    private static func buttonTitles(in view: NSView) -> [String] {
        var titles: [String] = []
        if let button = view as? NSButton, !button.title.isEmpty { titles.append(button.title) }
        for sub in view.subviews { titles += buttonTitles(in: sub) }
        return titles
    }

    // MARK: - Aides

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func click(_ target: NSView?, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) throws {
        let target = try XCTUnwrap(target, "cible du clic absente", file: file, line: line)
        let area = frame(target)
        try clickPoint(CGPoint(x: area.midX, y: area.midY), in: window, file: file, line: line)
    }

    private func clickPoint(_ point: CGPoint, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ), file: file, line: line)
            window.sendEvent(event)
        }
    }

    private func markers(_ name: String, in root: NSView) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name { found.append(marker) }
            view.subviews.forEach(walk)
        }
        // Slice 096 : les commandes sont dans la barre d'outils, hors de `contentView` : la recherche part du cadre.
        walk(WindowChrome.root(of: root))
        return found
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? { markers(name, in: root).first }
}
