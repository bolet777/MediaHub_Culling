import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Ajout groupé à une collection manuelle. Décisions et fichiers inchangés. Aucun retrait groupé.
@MainActor
final class GroupCollectionModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testAddingKeepsExistingMembersAndDoesNotTouchDecisions() async throws {
        let existing = ["2024/03/a.jpg", "2024/03/b.jpg"]
        let added = ["2024/03/c.jpg", "2024/04/d.jpg", "vrac/e.jpg", "vrac/f.jpg"]
        let id = try collection("Essai", photos: existing)
        let beforeMembers = try host.members()
        let beforeDecisions = try host.decisions()
        let beforeFiles = try SelectionFixtures.fingerprint(of: host.library.root)
        try host.select(existing + added)
        let selection = host.model.selection
        host.model.addSelection(toCollection: id)
        await host.waitUntil { (try? self.host.members().count) == 6 }
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "4 photos ajoutées à « Essai ». 2 y étaient déjà.")
        XCTAssertEqual(host.model.groupActions.groupResult?.undoAvailable, false)
        XCTAssertEqual(host.model.selection, selection)
        XCTAssertNil(host.model.viewScope.activeCollectionID)
        let after = try host.members()
        for row in beforeMembers {
            XCTAssertTrue(after.contains(row), "date et chemin du membre existant")
        }
        XCTAssertEqual(try host.decisions(), beforeDecisions)
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: host.library.root), beforeFiles)
        host.model.selectManualCollection(id: id)
        await host.waitUntil { self.host.model.displayedPhotos.count == 6 }
    }

    func testAlreadyMembersWriteNothing() async throws {
        let paths = ["vrac/e.jpg", "vrac/f.jpg"]
        let id = try collection("Déjà", photos: paths)
        let before = try host.members()
        try host.select(paths)
        host.model.addSelection(toCollection: id)
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "Rien à ajouter : les 2 photos sont déjà dans « Déjà ».")
        XCTAssertEqual(try host.members(), before)
    }

    func testADeletedOrNonManualCollectionAddsNothing() throws {
        let id = try collection("Fragile", photos: ["2024/03/a.jpg"])
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.groupActions.beforeGroupWrite = {
            try? TestCatalog.rawExecute("DELETE FROM cull_collection WHERE id = \(id)", at: self.host.databaseURL)
        }
        host.model.addSelection(toCollection: id)
        XCTAssertTrue(host.model.groupActions.groupResult?.text.contains("Rien n'a été ajouté.") == true)
        let added = try host.id("2024/03/b.jpg")
        XCTAssertFalse(try host.members().contains { $0.contains(String(added)) }, "la suppression de la collection n'ajoute personne")

        let other = try collection("Manuelle", photos: ["vrac/g.jpg"])
        let beforeOther = try host.members()
        try host.select(["vrac/e.jpg", "vrac/f.jpg"])
        host.model.groupActions.beforeGroupWrite = {
            try? TestCatalog.rawExecute(
                "UPDATE cull_collection SET kind = 'smart', rule_version = 1, rule_json = '{}' WHERE id = \(other)",
                at: self.host.databaseURL
            )
        }
        host.model.addSelection(toCollection: other)
        XCTAssertTrue(host.model.groupActions.groupResult?.text.contains("Rien n'a été ajouté.") == true)
        XCTAssertEqual(try host.members(), beforeOther)
    }

    func testAMissingPhotoIsReported() async throws {
        let id = try collection("Trou", photos: ["2024/03/a.jpg"])
        let missing = try host.id("2024/03/b.jpg")
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.groupActions.beforeGroupWrite = {
            try? TestCatalog.rawExecute("DELETE FROM src_asset WHERE id = \(missing)", at: self.host.databaseURL)
        }
        host.model.addSelection(toCollection: id)
        await host.waitUntil { (try? self.host.members().count) == 2 }
        XCTAssertEqual(
            host.model.groupActions.groupResult?.text,
            "1 photo ajoutée à « Trou ». 1 y était déjà. 1 photo n'existe plus : ignorée."
        )
    }

    private func collection(_ name: String, photos: [String]) throws -> Int64 {
        host.model.selectedPhotoID = nil
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName(name)
        host.model.submitCollectionDraft()
        let id = try XCTUnwrap(host.model.collectionLists.manualCollections.first { $0.collection.name == name }?.id)
        for path in photos {
            host.model.selectedPhotoID = try host.id(path)
            host.model.addSelectedPhoto(toCollection: id)
        }
        return id
    }
}
