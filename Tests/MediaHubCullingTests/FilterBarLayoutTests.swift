import AppKit
import CullingCore
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 024 : à la largeur minimale (1020 × 640), la barre pleine reste dans la fenêtre, passe à la ligne au lieu
/// de déborder, garde la grille, et n'affiche l'enregistrement que lorsqu'il est possible.
@MainActor
final class FilterBarLayoutTests: XCTestCase {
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

        for name in ["decision-filter-button", "star-filter-button", "keyword-list-button", "filter-search-field", "more-filters-button"] {
            let control = try XCTUnwrap(marker(name, in: view), "contrôle absent : \(name)")
            assertInside(control, view, name)
        }
        XCTAssertNil(marker("save-smart-collection", in: view), "sans critère, aucun bouton inopérant")
        XCTAssertNil(marker("filters-clear-all", in: view))
        XCTAssertNil(marker("filter-chip", in: view))
        let empty = view.fittingSize

        // Toutes les catégories à la fois, plus les quatre décisions : la rangée passe à la ligne.
        DecisionChoice.allCases.forEach { host.model.toggleDecisionFilter($0) }
        host.model.setStarFilter(.atLeast(4))
        host.model.setFilterSearchText("IMG_très_long_nom_de_fichier")
        host.model.toggleFormatFilter(.jpeg)
        host.model.toggleFormatFilter(.heic)
        try await settle(view)

        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        XCTAssertEqual(view.fittingSize.width, empty.width, accuracy: 0.5, "les chips ne changent pas la largeur minimale")
        for name in ["decision-filter-button", "star-filter-button", "filter-search-field", "more-filters-button", "filters-clear-all"] {
            let control = try XCTUnwrap(marker(name, in: view), "contrôle absent : \(name)")
            assertInside(control, view, name)
        }
        let chips = markers("filter-chip", in: view)
        XCTAssertEqual(chips.count, host.model.filterChips.count, "une chip par critère actif")
        chips.forEach { assertInside($0, view, "chip") }
        XCTAssertEqual(marker("star-filter-button", in: view)?.accessibilityLabel(), "Au moins 4 étoiles")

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

    // MARK: - Aides

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 250_000_000)
        view.layoutSubtreeIfNeeded()
    }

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
