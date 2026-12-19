import AppKit
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Fenêtre minimale : le choix actif se lit, et « Retirer le filtre » reste dans la fenêtre.
/// Slice 024 : le critère « Étoiles » écrit un critère de la barre (`filters.stars`) et non la vue ;
/// la vue « Note » (entrée héritée, `applyNoteFilter`) garde sa propre barre et son retrait.
/// Slice 026 (règle changée) : ce critère se choisit dans la section « Étoiles » du panneau, plus dans un bouton de
/// l'en-tête ; l'en-tête fermé ne porte que « Filtres » et sa pastille (voir `verification.md`).
@MainActor
final class StarLayoutTests: XCTestCase {
    func testTheStarButtonAndTheClearControlFitTheMinimumWindow() async throws {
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
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)

        XCTAssertNil(marker("star-filter-button", in: view), "plus de bouton Étoiles dans l'en-tête")
        XCTAssertEqual(try XCTUnwrap(marker("filters-button", in: view)).accessibilityLabel(), "Filtres")
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "la grille manque avant le filtre")
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        let before = view.fittingSize

        host.model.openKeywordList()
        host.model.applyNoteFilter(.unrated)
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)

        XCTAssertFalse(host.model.keywordList.isOpen)
        XCTAssertEqual(host.model.viewScope.activeNoteFilter, .unrated)
        // Règle changée (slice 024) : la vue « Note » n'est pas un critère de la barre : aucune pastille, aucun badge.
        XCTAssertNil(marker("filters-badge", in: view))
        XCTAssertNil(marker("filter-chip", in: view))
        assertClearStaysInside(view)
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "le filtre Sans note retire la grille")
        XCTAssertEqual(view.fittingSize, before)

        host.model.applyNoteFilter(.atLeast(5))
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        assertClearStaysInside(view)
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)

        host.model.clearNoteFilter()
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNil(host.model.viewScope.activeNoteFilter)
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "retirer le filtre ne rend pas la grille")

        // Le critère de la barre : le bouton se lit, la fenêtre ne bouge pas, rien ne sort.
        host.model.setStarFilter(.atLeast(5))
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        let chip = try XCTUnwrap(marker("filter-chip", in: view), "le critère de la barre est une pastille")
        XCTAssertEqual(chip.accessibilityLabel(), "Au moins 5 étoiles")
        XCTAssertEqual(marker("filters-button", in: view)?.accessibilityValue() as? String, "1 filtre appliqué")
        XCTAssertNil(host.model.viewScope.activeNoteFilter, "un critère de la barre n'est pas une vue")
        // Le panneau montre la section « Étoiles » active, qui se lit sans la couleur.
        host.model.openFilterPanel()
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        let section = try XCTUnwrap(marker("filter-section-stars", in: view))
        XCTAssertEqual(section.accessibilityLabel(), "Étoiles")
        XCTAssertEqual(section.accessibilityValue() as? String, "actif")
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        host.model.abandonFilterDraft()
        host.model.clearAllFilters()
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNil(marker("filter-chip", in: view))
        window.orderOut(nil)
    }

    private func assertClearStaysInside(_ view: NSView, file: StaticString = #filePath, line: UInt = #line) {
        let clear = marker("note-filter-clear", in: view)
        XCTAssertNotNil(clear, "le retrait n'est pas accessible", file: file, line: line)
        guard let clear else { return }
        let content = view.convert(view.bounds, to: nil)
        let clearFrame = clear.convert(clear.bounds, to: nil)
        XCTAssertTrue(
            content.insetBy(dx: -1, dy: -1).contains(clearFrame),
            "le retrait sort de la fenêtre \(clearFrame)", file: file, line: line
        )
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? {
        var found: LayoutMarker.MarkerView?
        func walk(_ view: NSView) {
            if found != nil { return }
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            view.subviews.forEach(walk)
        }
        // Slice 096 : les commandes sont dans la barre d'outils, hors de `contentView` : la recherche part du cadre.
        walk(WindowChrome.root(of: root))
        return found
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
