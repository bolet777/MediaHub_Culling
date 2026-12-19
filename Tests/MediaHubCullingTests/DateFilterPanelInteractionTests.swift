import AppKit
import CullingCore
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 081 (T-UI) : la sous-partie « Date » du panneau dans une vraie fenêtre. Au-dessus de « Format », deux champs
/// vides par défaut, « Choisir une date » ouvre sur le premier et le dernier jour daté de la vue.
@MainActor
final class DateFilterPanelInteractionTests: XCTestCase {
    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }

    private func dated(_ host: SelectionTestHost, _ path: String, _ text: String) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try host.model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: .dated(day(text), .original)
        ), forPhoto: photo.id), .written)
    }

    func testTheDateSubsectionSitsAboveTheFormatsWithTwoEmptyFieldsThatOpenOnTheViewDays() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        try dated(host, "2024/03/b.jpg", "2024-07-28")
        try dated(host, "2024/03/c.jpg", "2024-08-09")
        try dated(host, "vrac/e.jpg", "2023-12-31")
        let (window, view) = try await mount(host)

        try click(marker("filters-button", in: view), in: window)
        try await settle(view)
        XCTAssertNil(marker("filter-date-section", in: view), "section repliée à l'ouverture")
        XCTAssertFalse(host.model.isObservingCaptureDays, "rien n'est lu tant que la date n'est pas visible")
        XCTAssertEqual(marker("filter-section-other", in: view)?.accessibilityLabel(), "Autres filtres")

        try click(marker("filter-section-other", in: view), in: window)
        try await settle(view)
        let section = try XCTUnwrap(marker("filter-date-section", in: view))
        let firstFormat = try XCTUnwrap(markers("filter-option", in: view).first { $0.accessibilityLabel() == "JPEG" })
        XCTAssertGreaterThan(frame(section).minY, frame(firstFormat).maxY - 1, "Date au-dessus de Format (repère AppKit : y vers le haut)")
        XCTAssertEqual(marker("filter-date-from", in: view)?.accessibilityValue() as? String ?? "", "", "« Du » vide par défaut")
        XCTAssertEqual(marker("filter-date-to", in: view)?.accessibilityValue() as? String ?? "", "", "« Au » vide par défaut")
        XCTAssertNotNil(marker("filter-date-from", in: view), "le champ « Du » existe")
        XCTAssertTrue(host.model.isObservingCaptureDays)
        try await waitUntil { host.model.captureDayStats != nil }

        let choose = try XCTUnwrap(marker("filter-date-from-choose", in: view))
        XCTAssertEqual(choose.accessibilityLabel(), "Choisir une date : Du")
        try click(choose, in: window)
        try await settle(view)
        XCTAssertEqual(host.model.filterPanel.draft?.captureFrom, day("2023-12-31"), "premier jour daté de la vue (Q1)")
        XCTAssertEqual(marker("filter-date-from", in: view)?.accessibilityValue() as? String, "31 déc. 2023")
        XCTAssertTrue(host.model.filterBar.filters.isEmpty, "rien n'est appliqué avant « Appliquer »")

        try click(marker("filter-panel-apply", in: view), in: window)
        try await settle(view)
        XCTAssertEqual(host.model.filterBar.filters.captureDays, CaptureDayRange(day: day("2023-12-31")))
        XCTAssertEqual(Set(host.model.displayedPhotos.map(\.relativePath)), ["vrac/e.jpg"])
        let chip = try XCTUnwrap(marker("filter-chip", in: view))
        XCTAssertEqual(chip.accessibilityLabel(), "31 déc. 2023")
        window.orderOut(nil)
    }

    // MARK: - Aides (celles de `FilterPanelInteractionTests`)

    private func mount(_ host: SelectionTestHost) async throws -> (NSWindow, NSHostingView<AnyView>) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 760),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 760)))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 760))
        try await settle(view)
        return (window, view)
    }

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func waitUntil(timeout: TimeInterval = 6, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTFail("délai dépassé")
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    private func click(_ target: NSView?, in window: NSWindow) throws {
        let target = try XCTUnwrap(target, "cible du clic absente")
        let area = frame(target)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: area.midX, y: area.midY), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1
            ))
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
