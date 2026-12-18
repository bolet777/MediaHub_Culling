import AppKit
@testable import MediaHubCulling
import XCTest

/// Consulter, déplier, ouvrir ne modifie ni fichier ni catalogue (FR-030, SC-006). Dossier et catalogue
/// temporaires ; empreinte = taille et date de chaque fichier, et nombre de lignes des tables d'écriture.
/// Hors écran : l'ouverture d'un vrai menu système n'est pas pilotée (réserve dans `verification.md`).
@MainActor
final class InspectorNoWriteTests: XCTestCase {
    func testConsultingUnfoldingAndOpeningWriteNothing() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        host.model.inspectorFocus.activationIsPointer = { true }
        try await host.select(["IMG_2001.jpg"])
        let folder = try host.snapshotOfFolder()
        let rows = try host.catalogRowCounts()

        try await host.click("member-picker-dng")
        try await host.click("member-picker-jpeg")
        try await host.click("member-picker-dng")
        try await host.click("couple-files")
        for section in ["keywords", "collections", "people", "technical"] {
            try await host.click("inspector-toggle-\(section)")
        }
        try await host.click("inspector-settings")
        try await host.settle()
        XCTAssertEqual(host.value("couple-files"), "déplié")
        XCTAssertEqual(host.value("inspector-row-technical"), "ouvert")

        try await host.select(["portrait.jpg", "paysage.jpg"])
        try await host.select(["conflit.jpg"])
        try await host.settle()
        XCTAssertEqual(try host.snapshotOfFolder(), folder, "aucun octet, aucune date de fichier modifiés")
        XCTAssertEqual(try host.catalogRowCounts(), rows, "aucune ligne de décision, de note, de mot-clé ou d'écriture ajoutée")
    }
}
