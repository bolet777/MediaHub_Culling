import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 085, T-Layout : la ligne de coordonnées dans le vrai en-tête de l'inspecteur. Hors écran, événements
/// synthétiques : ni essai réel ni VoiceOver.
@MainActor
final class LocationLineLayoutTests: XCTestCase {
    private let path = "portrait.jpg"

    /// Attend que la vraie lecture de la fixture (sans GPS) soit rangée : la ligne d'info dit alors « sans date ».
    private func waitForTheRead(_ host: InspectorTestHost) async throws {
        let deadline = Date().addingTimeInterval(5)
        while host.label("preview-info-line")?.hasSuffix(" · sans date de prise de vue") != true, Date() < deadline {
            try await host.settle()
        }
        XCTAssertEqual(try host.model.catalog?.locationRead(forPhoto: try host.bench.id(path)), .unlocated)
    }

    private func storePosition(_ host: InspectorTestHost) throws {
        let id = try host.bench.id(path)
        let catalog = try XCTUnwrap(host.model.catalog)
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: try XCTUnwrap(host.model.selectedLibrary).id).first { $0.id == id })
        XCTAssertEqual(try catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: .read,
            keywords: [], people: PeopleExtraction(), capture: .undated,
            location: .located(GPSPosition(latitude: 48.858374, longitude: 2.294481)!)
        ), forPhoto: id), .written)
    }

    func testTLayout_NoLineWithoutAPositionThenALineUnderTheInfoLineThatOpensMaps() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        var opened: [URL] = []
        host.model.preview.openURL = { opened.append($0) }
        try await host.select([path])
        try await waitForTheRead(host)
        XCTAssertNil(host.marker("preview-location-line"), "sans position : ni ligne ni place réservée")

        try storePosition(host)
        let deadline = Date().addingTimeInterval(5)
        while host.marker("preview-location-line") == nil, Date() < deadline { try await host.settle() }
        XCTAssertEqual(host.label("preview-location-line"), "48,85837° N, 2,29448° E")
        let info = try XCTUnwrap(host.frame("preview-info-line"))
        let line = try XCTUnwrap(host.frame("preview-location-line"))
        let column = try XCTUnwrap(host.frame("preview-effective-state"))
        // Repère d'AppKit : y croît vers le haut ; la ligne est sous la ligne d'info, sans chevauchement.
        XCTAssertLessThanOrEqual(line.maxY, info.minY + 0.5, "info \(info), position \(line)")
        XCTAssertLessThanOrEqual(line.maxX, column.maxX + 0.5, "aucun débordement")

        try await host.click("preview-location-line")
        XCTAssertEqual(opened.map(\.absoluteString), ["maps://?ll=48.85837,2.29448&q=48.85837,2.29448"])
    }
}
