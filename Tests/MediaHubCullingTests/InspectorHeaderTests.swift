import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

/// En-tête, aperçu, couple et sélecteur JPEG | DNG (C-01 à C-16). Hors écran, événements synthétiques : ni essai réel
/// ni VoiceOver.
@MainActor
final class InspectorHeaderTests: XCTestCase {
    func testPhotoAloneNamesThePhotoOnceWithACompactInfoLine() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])

        XCTAssertEqual(host.markers("inspector-header-title").count, 1)
        XCTAssertEqual(host.label("inspector-header-title"), "portrait.jpg")
        XCTAssertEqual(host.announced().filter { $0 == "portrait.jpg" }.count, 1, "le nom n'apparaît qu'une fois")
        // Slice 082 : la fixture n'a pas d'EXIF ; une fois lue, la ligne le dit, jamais la date du fichier.
        var info = try XCTUnwrap(host.label("preview-info-line"))
        let deadline = Date().addingTimeInterval(5)
        while !info.hasSuffix(" · sans date de prise de vue"), Date() < deadline {
            try await host.settle()
            info = try XCTUnwrap(host.label("preview-info-line"))
        }
        XCTAssertTrue(info.hasPrefix("JPG · "), info)
        XCTAssertTrue(info.hasSuffix(" · sans date de prise de vue"), info)
        XCTAssertFalse(info.contains("déc."), "jamais la date du fichier : \(info)")
        XCTAssertFalse(info.contains("présent"))
        XCTAssertNil(host.marker("primary-photo-title"))
        XCTAssertNil(host.marker("group-panel-title"))
        XCTAssertNil(host.marker("inspector-header-menu"), "pas d'action secondaire : pas de menu « … » (FR-034)")
        XCTAssertNil(host.marker("couple-badge"))
    }

    func testPreviewBoxKeepsItsProportionAtEveryWidth() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        for path in ["portrait.jpg", "paysage.jpg"] {
            try await host.select([path])
            let box = try XCTUnwrap(host.frame("preview-box"))
            XCTAssertEqual(box.width, 300, accuracy: 1, path)
            XCTAssertEqual(box.height, 184, accuracy: 1, "300 × 184 pt à 340 pt, portrait comme paysage : \(path)")
        }
        try await host.remount(width: InspectorComparisonBench.narrowWidth)
        try await host.select([InspectorComparisonBench.longName])
        let narrow = try XCTUnwrap(host.frame("preview-box"))
        let column = try XCTUnwrap(host.frame("preview-effective-state"))
        XCTAssertEqual(narrow.width, 240, accuracy: 1, "la boîte suit la colonne : 300 pt n'est pas une largeur fixe")
        XCTAssertEqual(narrow.height, narrow.width * 184 / 300, accuracy: 1)
        XCTAssertLessThanOrEqual(narrow.maxX, column.maxX + 0.5, "aucun débordement à 280 pt")
        // Nom de 126 caractères : deux lignes au plus, sans élargir la colonne.
        let title = try XCTUnwrap(host.frame("inspector-header-title"))
        XCTAssertLessThanOrEqual(title.height, 40)
        XCTAssertLessThanOrEqual(title.maxX, column.maxX + 0.5)
    }

    func testEnlargeButtonOpensTheViewerFromTheSelectedPhoto() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg", "paysage.jpg"])
        XCTAssertEqual(host.label("inspector-header-subtitle"), "Photo principale · 2 photos sélectionnées")
        XCTAssertEqual(host.label("preview-open-viewer"), "Agrandir")
        XCTAssertFalse(host.model.viewerSession.isViewerOpen)
        try await host.click("preview-open-viewer")
        XCTAssertTrue(host.model.viewerSession.isViewerOpen)
        XCTAssertEqual(host.model.selectionCount, 1, "l'agrandissement réduit la sélection à la photo principale")
    }

    func testMultiSelectionHasASubtitleAndNoSecondTitle() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg", "paysage.jpg", "IMG_2001.jpg"])
        XCTAssertEqual(host.markers("inspector-header-title").count, 1)
        XCTAssertEqual(host.label("inspector-header-title"), "IMG_2001.jpg")
        XCTAssertEqual(
            host.label("inspector-header-subtitle"), "Photo principale · 3 photos sélectionnées · 4 fichiers"
        )
        XCTAssertNil(host.marker("primary-photo-title"))
        XCTAssertNil(host.marker("group-panel-title"))
        XCTAssertNil(host.marker("inspector-header-menu"))
    }

    func testCoupleShowsOneNameABadgeAndFoldedFileDetails() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        XCTAssertEqual(host.label("inspector-header-title"), "IMG_2001")
        XCTAssertEqual(host.label("couple-badge"), "DNG + JPG")
        XCTAssertEqual(host.label("couple-files"), "2 fichiers")
        XCTAssertEqual(host.value("couple-files"), "replié")
        XCTAssertNil(host.marker("couple-file-details"))
        XCTAssertEqual(host.label("inspector-header-menu"), "Actions du couple")

        try await host.click("couple-files")
        XCTAssertEqual(host.value("couple-files"), "déplié")
        let details = try XCTUnwrap(host.label("couple-file-details"))
        XCTAssertTrue(details.contains("IMG_2001.jpg"), details)
        XCTAssertTrue(details.contains("IMG_2001.dng"), details)
        XCTAssertFalse(details.contains("présent"), "« présent » n'est jamais écrit")
        XCTAssertTrue(details.contains("illisible"), "un état à signaler l'est : \(details)")
        XCTAssertTrue(host.model.photos.count == 6)
    }

    func testMemberPickerChangesTheConsultedFileNeverTheTargetNorTheFiles() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        let selected = host.model.selectedPhotoID
        let selection = host.model.selection
        let targets = host.model.actionTargetPhotoIDs()
        let folder = try host.snapshotOfFolder()
        let rows = try host.catalogRowCounts()
        XCTAssertEqual(host.value("member-picker"), "Consulté : JPEG")

        try await host.click("member-picker-dng")
        try await host.settle()
        XCTAssertEqual(host.value("member-picker"), "Consulté : DNG")
        XCTAssertEqual(host.model.selectedPhotoID, selected)
        XCTAssertEqual(host.model.selection, selection)
        XCTAssertEqual(host.model.actionTargetPhotoIDs(), targets)
        let dngID = try host.bench.id("IMG_2001.dng")
        try await InspectorComparisonBench.wait("aperçu du DNG") { self.host(host, shows: dngID) }
        if case .image = host.model.preview.phase {
            XCTFail("l'aperçu du DNG illisible ne doit pas montrer le JPEG")
        }
        XCTAssertEqual(host.model.preview.photoID, dngID)

        try await host.click("member-picker-jpeg")
        XCTAssertEqual(host.value("member-picker"), "Consulté : JPEG")
        XCTAssertEqual(host.model.selectedPhotoID, selected)
        XCTAssertEqual(host.model.actionTargetPhotoIDs(), targets)
        XCTAssertEqual(try host.snapshotOfFolder(), folder, "aucun fichier modifié")
        XCTAssertEqual(try host.catalogRowCounts(), rows, "aucune ligne de catalogue modifiée")
    }

    private func host(_ host: InspectorTestHost, shows id: Int64) -> Bool {
        host.model.preview.photoID == id && { if case .loading = host.model.preview.phase { return false } else { return true } }()
    }

    func testSeparatedCoupleOffersToRegroupFromTheHeaderMenu() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        host.model.performHeaderAction(.showSeparately)
        try await host.settle()
        // Les deux fichiers séparés restent sélectionnés : le regroupement reste atteignable depuis l'en-tête.
        XCTAssertNil(host.marker("couple-badge"))
        XCTAssertNil(host.marker("member-picker"), "pas de sélecteur pour des fichiers séparés")
        XCTAssertEqual(host.label("inspector-header-menu"), "Actions du couple")
        try await host.select(["IMG_2001.dng"])
        XCTAssertEqual(host.label("couple-files"), "2 fichiers · séparés", "un membre séparé seul")
        XCTAssertEqual(host.label("inspector-header-menu"), "Actions du couple")
        host.model.performHeaderAction(.regroup)
        try await host.settle()
        XCTAssertEqual(host.label("couple-badge"), "DNG + JPG")
        XCTAssertNotNil(host.marker("member-picker"))
    }
}
