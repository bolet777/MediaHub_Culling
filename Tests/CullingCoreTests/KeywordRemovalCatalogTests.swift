import CullingTestSupport
import XCTest
@testable import CullingCore

/// Slice 098 : retrait d'une association de mot-clé, restauration exacte, absence de doublon, registre des mots-clés
/// posés dans Culling. Catalogue temporaire ; aucun fichier de photo.
final class KeywordRemovalCatalogTests: XCTestCase {
    func testRemovalTakesOnlyCullingAssociationsAndKeepsTheKeywordInTheLibrary() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(4, inLibrary: library.id)
        let ids = photos.map(\.id)
        _ = try store.catalog.associateKeyword(
            pathKey: "mer", displayPath: "Mer", photoIDs: [ids[0], ids[1], ids[2]], libraryID: library.id
        )
        // La troisième photo porte aussi « Mer » dans son fichier : la croix ne la touche pas.
        _ = try store.catalog.writeKeywordRead(read([RawKeyword(field: .dcSubject, ord: 0, value: "Mer")]), forPhoto: ids[2])

        let outcome = try store.catalog.removeKeywordAssociations(pathKey: "mer", photoIDs: ids, libraryID: library.id)

        XCTAssertEqual(outcome.removed.map(\.photoID), [ids[0], ids[1]])
        XCTAssertEqual(outcome.keptInFile, [ids[2]])
        XCTAssertEqual(outcome.untouched, [ids[3]], "sans association : rien à retirer")
        XCTAssertTrue(try store.catalog.keywordAssociations(forPhoto: ids[0]).isEmpty)
        XCTAssertEqual(try store.catalog.keywordAssociations(forPhoto: ids[2]).map(\.pathKey), ["mer"])
        XCTAssertTrue(try store.catalog.keywordInfo(forPhoto: ids[2]).keywords.contains { $0.pathKey == "mer" })
        XCTAssertFalse(try store.catalog.keywordInfo(forPhoto: ids[0]).keywords.contains { $0.pathKey == "mer" })

        _ = try store.catalog.createAndAssociateKeyword(rawName: "Ciel", photoIDs: [ids[0]], libraryID: library.id)
        _ = try store.catalog.removeKeywordAssociations(pathKey: "ciel", photoIDs: [ids[0]], libraryID: library.id)
        XCTAssertFalse(try store.catalog.keywords(inLibrary: library.id).contains { $0.pathKey == "ciel" },
                       "la liste au-dessus de la grille ne montre que les mots-clés portés")
        let assignable = try store.catalog.assignableKeywords(inLibrary: library.id)
        XCTAssertEqual(assignable.first { $0.pathKey == "ciel" }?.photoCount, 0, "le mot-clé reste dans la bibliothèque")
        XCTAssertEqual(assignable.first { $0.pathKey == "ciel" }?.components, ["Ciel"])
        let again = try store.catalog.createAndAssociateKeyword(rawName: "ciel", photoIDs: [ids[1]], libraryID: library.id)
        XCTAssertFalse(again.created)
        XCTAssertEqual(again.displayPath, "Ciel", "l'orthographe enregistrée est reprise")

        let other = try store.addLibrary(path: "/autre", name: "autre")
        XCTAssertThrowsError(try store.catalog.removeKeywordAssociations(pathKey: "mer", photoIDs: [ids[2]], libraryID: other.id))
        XCTAssertEqual(try store.catalog.keywordAssociations(forPhoto: ids[2]).map(\.pathKey), ["mer"])
    }

    func testRestorationPutsBackTheExactRowsOnce() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let ids = try store.insertPhotos(2, inLibrary: library.id).map(\.id)
        _ = try store.catalog.associateKeyword(
            pathKey: "lieux\u{1F}paris", displayPath: "Lieux\u{1F}Paris", photoIDs: ids, libraryID: library.id,
            at: Date(timeIntervalSince1970: 10)
        )
        try store.catalog.setKeywordRelation(pathKey: "lieux\u{1F}paris", photoID: ids[1], relation: .failed, failureReason: "access")
        let before = try store.rawQuery("SELECT asset_id, path_key, display_path, added_at, relation, failure_reason FROM cull_keyword ORDER BY asset_id")

        let removed = try store.catalog.removeKeywordAssociations(pathKey: "lieux\u{1F}paris", photoIDs: ids, libraryID: library.id).removed
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_keyword"), [["0"]])
        XCTAssertEqual(removed.map(\.relation), [.local, .failed])

        XCTAssertEqual(try store.catalog.restoreKeywordAssociations(removed).count, 2)
        XCTAssertEqual(try store.rawQuery("SELECT asset_id, path_key, display_path, added_at, relation, failure_reason FROM cull_keyword ORDER BY asset_id"), before)
        XCTAssertEqual(try store.catalog.restoreKeywordAssociations(removed), [], "déjà revenues : pas de doublon")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_keyword"), [["2"]])
    }

    func testAddingAgainCreatesNoDuplicateAndReportsOnlyNewRows() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let ids = try store.insertPhotos(3, inLibrary: library.id).map(\.id)
        let first = try store.catalog.associateKeyword(pathKey: "mer", displayPath: "Mer", photoIDs: [ids[0]], libraryID: library.id)
        XCTAssertEqual(first.inserted, [ids[0]])
        let partial = try store.catalog.associateKeyword(
            pathKey: "mer", displayPath: "Mer", photoIDs: [ids[0], ids[1], ids[1]], libraryID: library.id
        )
        XCTAssertEqual(partial.associated, [ids[0], ids[1]])
        XCTAssertEqual(partial.inserted, [ids[1]], "seule la photo qui ne l'avait pas")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_keyword WHERE path_key = 'mer'"), [["2"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_keyword_known"), [["1"]])
    }

    func testMigrationRemembersKeywordsAlreadyAddedInCulling() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let ids = try store.insertPhotos(1, inLibrary: library.id).map(\.id)
        _ = try store.catalog.associateKeyword(pathKey: "mer", displayPath: "Mer", photoIDs: ids, libraryID: library.id)
        try store.rawExecute("""
            DROP TABLE cull_keyword_known;
            DELETE FROM grdb_migrations WHERE identifier = 'v27-cull-keyword-known';
            """)
        let reopened = try store.reopen()
        XCTAssertEqual(try store.rawQuery("SELECT root_id, path_key, display_path FROM cull_keyword_known"),
                       [["\(library.id)", "mer", "Mer"]])
        _ = try reopened.removeKeywordAssociations(pathKey: "mer", photoIDs: ids, libraryID: library.id)
        XCTAssertEqual(try reopened.assignableKeywords(inLibrary: library.id).map(\.pathKey), ["mer"])
    }

    func testRemovableCountsNeedACullingAssociationAndNoFileKeyword() {
        let local = PhotoKeyword(pathKey: "mer", components: ["Mer"], sources: [], addedInCulling: true)
        let both = PhotoKeyword(pathKey: "mer", components: ["Mer"], sources: .image, addedInCulling: true)
        let fileOnly = PhotoKeyword(pathKey: "ciel", components: ["Ciel"], sources: .image)
        let counts = KeywordSelectionRules.removableCounts(keywordsByPhoto: [[local, fileOnly], [both], [local, local]])
        XCTAssertEqual(counts, ["mer": 2])
        XCTAssertTrue(KeywordSelectionRules.isRemovable(local))
        XCTAssertFalse(KeywordSelectionRules.isRemovable(both))
        XCTAssertFalse(KeywordSelectionRules.isRemovable(fileOnly))
    }

    private func read(_ keywords: [RawKeyword]) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, keywords: keywords, people: PeopleExtraction()
        )
    }
}
