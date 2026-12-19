import AppKit
import CullingCore
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 087, T-UI : le menu « Photos du même lieu » à côté de la ligne de coordonnées, et la chip du lieu dans la
/// barre. Hors écran, événements synthétiques : ni essai réel, ni menu déroulé, ni VoiceOver.
@MainActor
final class NearbyFilterLayoutTests: XCTestCase {
    private let path = "portrait.jpg"
    private let tour = GPSPosition(latitude: 48.858374, longitude: 2.294481)!

    // MARK: - Inspecteur

    /// Attend que la vraie lecture de la fixture (sans GPS) soit rangée : la ligne d'info dit alors « sans date ».
    private func waitForTheRead(_ host: InspectorTestHost) async throws {
        let deadline = Date().addingTimeInterval(5)
        while host.label("preview-info-line")?.hasSuffix(" · sans date de prise de vue") != true, Date() < deadline {
            try await host.settle()
        }
    }

    private func storePosition(_ host: InspectorTestHost) throws {
        let id = try host.bench.id(path)
        let catalog = try XCTUnwrap(host.model.catalog)
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: try XCTUnwrap(host.model.selectedLibrary).id).first { $0.id == id })
        XCTAssertEqual(try catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: .read,
            keywords: [], people: PeopleExtraction(), capture: .undated, location: .located(tour)
        ), forPhoto: id), .written)
    }

    func testTUI_TheMenuSitsRightOfTheCoordinatesOnlyWhenThereIsAPosition() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        var opened: [URL] = []
        host.model.preview.openURL = { opened.append($0) }
        try await host.select([path])
        try await waitForTheRead(host)
        XCTAssertNil(host.marker("preview-same-location"), "sans position : pas de menu")

        try storePosition(host)
        let deadline = Date().addingTimeInterval(5)
        while host.marker("preview-same-location") == nil, Date() < deadline { try await host.settle() }
        let line = try XCTUnwrap(host.frame("preview-location-line"))
        let menu = try XCTUnwrap(host.frame("preview-same-location"))
        let column = try XCTUnwrap(host.frame("preview-effective-state"))
        XCTAssertEqual(host.label("preview-same-location"), "Photos du même lieu")
        XCTAssertGreaterThanOrEqual(menu.minX, line.maxX - 0.5, "à droite de la ligne : \(line) \(menu)")
        XCTAssertLessThan(abs(menu.midY - line.midY), 4, "même rangée : \(line) \(menu)")
        XCTAssertLessThanOrEqual(menu.maxX, column.maxX + 0.5, "aucun débordement")
        XCTAssertEqual(host.label("preview-location-line"), "48,85837° N, 2,29448° E", "la ligne de 085 ne change pas")

        try await host.click("preview-location-line")
        XCTAssertEqual(opened.map(\.absoluteString), ["maps://?ll=48.85837,2.29448&q=48.85837,2.29448"], "le clic ouvre toujours Plans")
        XCTAssertNil(host.model.filterBar.filters.nearby, "ouvrir Plans ne pose aucun filtre")
    }

    // MARK: - Barre

    func testTUI_TheLocationChipSitsAfterTheFormatWithItsMenuAndItsCrossInsideTheWindow() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))

        host.model.toggleFormatFilter(.jpeg)
        host.model.setNearbyFilter(NearbyArea(center: tour, radius: .km10, referenceName: "IMG_4821.jpg"))
        try await settle(view)
        let menu = try XCTUnwrap(marker("nearby-chip-menu", in: view), "titre de la chip absent")
        let cross = try XCTUnwrap(marker("nearby-chip-remove", in: view), "croix absente")
        let chips = markers("filter-chip", in: view)
        XCTAssertEqual(chips.map { $0.accessibilityLabel() }, ["JPEG", "À 10 km de IMG_4821.jpg"], "après le format")
        XCTAssertEqual(menu.accessibilityLabel(), "À 10 km de IMG_4821.jpg")
        for (name, control) in [("menu", menu), ("croix", cross)] { assertInside(control, view, name) }
        XCTAssertGreaterThan(frame(cross).minX, frame(menu).maxX - 0.5, "la croix suit le titre")
        XCTAssertNotNil(marker("save-smart-collection", in: view), "bouton présent, inactif (Q5)")
        window.orderOut(nil)
    }

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 250_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func assertInside(_ control: NSView, _ root: NSView, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let content = root.convert(root.bounds, to: nil)
        XCTAssertTrue(content.insetBy(dx: -1, dy: -1).contains(frame(control)), "\(name) sort de la fenêtre", file: file, line: line)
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
