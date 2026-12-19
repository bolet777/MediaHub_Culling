import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Dépliage pur, puis mémoire dans la fenêtre. `specs/035-inspecteur-lateral-compact/data-model.md` :
/// `EtatDepliage.technicalOpen`, `EtatDepliage.keywordsOpen`, `EtatDepliage.calculationDetailsOpen`,
/// `CompteurCollections.count`, `CompteurPersonnes.count`, `StatutLecture.text`, `MarqueAvertissement.visible`.
@MainActor
final class InspectorFoldTests: XCTestCase {
    func testTheFiveFlagsStartClosedAndToggleAlone() {
        var fold = EtatDepliage()
        XCTAssertFalse(fold.technicalOpen)
        XCTAssertFalse(fold.keywordsOpen)
        XCTAssertFalse(fold.collectionsOpen)
        XCTAssertFalse(fold.peopleOpen)
        XCTAssertFalse(fold.calculationDetailsOpen)
        fold.keywordsOpen = true
        XCTAssertFalse(fold.technicalOpen)
        XCTAssertFalse(fold.collectionsOpen)
        fold.calculationDetailsOpen = true
        fold.technicalOpen = false
        XCTAssertTrue(fold.calculationDetailsOpen, "fermer les détails techniques laisse le calcul ouvert")
    }

    func testCountersStatusesAndWarningsFollowTheReading() {
        XCTAssertEqual(CompteurCollections(manualMemberships: 2).count, 2)
        XCTAssertEqual(CompteurCollections(manualMemberships: 0).count, 0)
        XCTAssertEqual(CompteurCollections(manualMemberships: -1).count, 0)

        XCTAssertEqual(
            InspectorHeaderRules.people(state: .pending, namedCount: 3, incomplete: false),
            .status
        )
        XCTAssertEqual(
            InspectorHeaderRules.people(state: .unread, namedCount: 0, incomplete: false),
            .status
        )
        XCTAssertEqual(
            InspectorHeaderRules.people(state: .noPerson, namedCount: 0, incomplete: true),
            .status
        )
        XCTAssertEqual(
            InspectorHeaderRules.people(state: .noPerson, namedCount: 0, incomplete: false),
            .count(CompteurPersonnes(namedCount: 0))
        )
        XCTAssertEqual(CompteurPersonnes(namedCount: 4).count, 4)

        XCTAssertEqual(StatutLecture(isStatus: true, text: "Mots-clés pas encore lus")?.text, "Mots-clés pas encore lus")
        XCTAssertEqual(StatutLecture(isStatus: true, text: "Aucun mot-clé lu")?.text, "Aucun mot-clé lu")
        XCTAssertNil(StatutLecture(isStatus: false, text: "Aucun mot-clé"))
        XCTAssertNil(StatutLecture(isStatus: false, text: "Dans aucune collection."))
        XCTAssertNil(StatutLecture(isStatus: false, text: "Aucune personne inscrite"))
        XCTAssertNil(StatutLecture(isStatus: true, text: ""))

        XCTAssertFalse(MarqueAvertissement.make(showingSummary: false, notices: 1).visible)
        XCTAssertFalse(MarqueAvertissement.make(showingSummary: true, notices: 0).visible)
        XCTAssertTrue(MarqueAvertissement.make(showingSummary: true, notices: 1).visible)
        XCTAssertTrue(MarqueAvertissement.make(showingSummary: true, notices: 0, anomalies: 1).visible)
    }

    func testChosenFoldsSurviveThreePhotoChangesAndTenTogglesWriteNothing() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)
        defer { window.orderOut(nil) }

        try host.select(["2024/03/a.jpg"])
        try await settle(view)
        try await click(marker("inspector-toggle-technical", in: view), in: window)
        try await settle(view)
        try await click(marker("inspector-toggle-keywords", in: view), in: window)
        try await settle(view)
        XCTAssertEqual(value("inspector-row-technical", in: view), "ouvert")
        let keywordToggles = markers("inspector-toggle-keywords", in: view)
        XCTAssertEqual(
            value("inspector-row-keywords", in: view), "ouvert",
            "\(keywordToggles.count) \(keywordToggles.map { NSStringFromRect(frame($0)) })"
        )

        for path in ["2024/03/b.jpg", "2024/03/c.jpg", "vrac/e.jpg"] {
            try host.select([path])
            try await settle(view)
            XCTAssertEqual(value("inspector-row-technical", in: view), "ouvert", path)
            XCTAssertEqual(value("inspector-row-keywords", in: view), "ouvert", path)
            XCTAssertEqual(value("inspector-row-collections", in: view), "fermé", path)
            XCTAssertEqual(value("inspector-row-people", in: view), "fermé", path)
        }

        let decisions = try host.decisions()
        let members = try host.members()
        let notes = try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_rating", at: host.databaseURL)
        for _ in 0..<10 {
            try await click(marker("inspector-toggle-technical", in: view), in: window)
        }
        try await settle(view)
        XCTAssertEqual(try host.decisions(), decisions)
        XCTAssertEqual(try host.members(), members)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_rating", at: host.databaseURL), notes)
        XCTAssertNil(host.model.viewScope.keywordFilter)
    }

    func testEmptyAndMultipleSelectionsKeepTheExistingBranches() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host)
        defer { window.orderOut(nil) }

        host.model.applySelection(.empty)
        try await settle(view)
        XCTAssertNil(marker("inspector-row-keywords", in: view))
        XCTAssertNil(marker("inspector-row-collections", in: view))
        XCTAssertNil(marker("inspector-row-people", in: view))
        XCTAssertNil(marker("technical-reading-action", in: view), "sans sélection, la colonne est absente")
        XCTAssertNil(marker("inspector-empty-technical", in: view))
        XCTAssertNil(marker("technical-reading-automatic", in: view))
        let emptyText = strings(in: view).joined(separator: "\n")
        XCTAssertFalse(emptyText.contains("Aucune photo sélectionnée"))
        XCTAssertFalse(emptyText.contains(TechnicalL10n.readAction))
        XCTAssertFalse(emptyText.contains(TechnicalL10n.automaticToggle))

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        try await settle(view)
        // Spec 040 (choix accepté) : l'ajout aux collections est ouvert à la sélection multiple, dans la section
        // Collections ; le menu autonome « Ajouter la sélection… » n'existe plus.
        XCTAssertNotNil(marker("inspector-row-collections", in: view))
        XCTAssertNotNil(marker("inspector-row-keywords", in: view))
        XCTAssertEqual(marker("inspector-add", in: view)?.accessibilityLabel(), GroupActionText.addMenu)
    }

    // MARK: - Fenêtre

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
        try await Task.sleep(nanoseconds: 250_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    /// Amène la cible dans la partie visible du défilement (spec 040 : le pied fixe réduit la zone visible, la
    /// vieille heuristique par décalage de 200 pt n'y suffisait plus).
    private func reveal(_ target: NSView) {
        target.scrollToVisible(target.bounds)
    }

    private func click(_ target: NSView?, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) async throws {
        let target = try XCTUnwrap(target, "cible du clic absente", file: file, line: line)
        reveal(target)
        try await Task.sleep(nanoseconds: 50_000_000)
        target.window?.contentView?.layoutSubtreeIfNeeded()
        let area = frame(target)
        let point = CGPoint(x: area.minX + 12, y: area.midY)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ), file: file, line: line)
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 80_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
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

    private func value(_ name: String, in root: NSView) -> String? {
        marker(name, in: root)?.accessibilityValue() as? String
    }

    private func button(_ identifier: String, in root: NSView) -> NSView? {
        var found: NSView?
        func walk(_ view: NSView) {
            if found == nil, view.accessibilityIdentifier() == identifier { found = view }
            if found == nil { view.subviews.forEach(walk) }
        }
        walk(root)
        return found
    }

    private func strings(in root: NSView) -> [String] {
        var texts: [String] = []
        func walk(_ view: NSView) {
            if let field = view as? NSTextField { texts.append(field.stringValue) }
            if let text = view as? NSTextView { texts.append(text.string) }
            if let button = view as? NSButton { texts.append(button.title) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return texts
    }
}
