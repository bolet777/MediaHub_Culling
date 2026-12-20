import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 098 : ajout, retrait par la croix, sélection multiple, absence de doublon, annuler et rétablir.
/// Catalogue et bibliothèque temporaires ; écriture dans les fichiers jamais accordée.
@MainActor
final class KeywordEditModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    private var catalog: Catalog { host.model.catalog! }

    private func keys(_ path: String) throws -> [String] {
        try catalog.keywordAssociations(forPhoto: try host.id(path)).map(\.pathKey)
    }

    private func addedAt(_ path: String, key: String) throws -> Double? {
        try catalog.storedKeywordAssociations(pathKey: key, photoIDs: [try host.id(path)]).first?.addedAt
    }

    func testRemovingAChipTakesItOnlyFromTheSelectedPhotosThatHaveIt() throws {
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        host.model.closeKeywordPicker()
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])

        let section = host.model.keywordSection()
        XCTAssertEqual(section.targetCount, 2)
        XCTAssertEqual(section.keywords.map(\.pathKey), ["mer"])
        XCTAssertTrue(section.isPartial("mer"), "sur une partie de la sélection")
        XCTAssertEqual(section.removableCount("mer"), 1)

        host.model.removeKeywordFromTargets(pathKey: "mer", displayText: "Mer")

        XCTAssertEqual(try keys("2024/03/a.jpg"), [])
        XCTAssertEqual(try keys("2024/03/b.jpg"), [])
        XCTAssertEqual(host.model.keywordSection().keywords, [], "pastilles relues aussitôt")
        XCTAssertNil(host.model.keywordEdit.notice, "rien n'est resté dans un fichier")
        let library = try XCTUnwrap(host.model.selectedLibraryID)
        XCTAssertEqual(try catalog.assignableKeywords(inLibrary: library).map(\.pathKey), ["mer"],
                       "le mot-clé reste dans la bibliothèque")
        host.model.toggleKeywordPicker()
        XCTAssertEqual(host.model.keywordPickerChoices().map(\.pathKey), ["mer"], "toujours proposé à l'ajout")
    }

    func testAddingToAPartialSelectionFillsOnlyTheMissingPhotosWithoutDuplicates() throws {
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        host.model.closeKeywordPicker()
        let firstAddedAt = try addedAt("2024/03/a.jpg", key: "mer")

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.toggleKeywordPicker()
        host.model.keywordPicker.query = "me"
        let list = KeywordPickerList(
            choices: host.model.keywordPickerChoices(), coverages: host.model.keywordSection().coverages,
            query: host.model.keywordPicker.query
        )
        let row = try XCTUnwrap(list.rows.first)
        XCTAssertEqual(row.mark, .partial)
        host.model.chooseKeywordPickerRow(row)
        host.model.chooseKeywordPickerRow(row)

        XCTAssertEqual(try keys("2024/03/a.jpg"), ["mer"])
        XCTAssertEqual(try keys("2024/03/b.jpg"), ["mer"])
        XCTAssertEqual(try keys("2024/03/c.jpg"), ["mer"])
        XCTAssertEqual(try addedAt("2024/03/a.jpg", key: "mer"), firstAddedAt, "la photo qui l'avait n'est pas touchée")
        XCTAssertEqual(host.model.keywordSection().keywords.map(\.pathKey), ["mer"], "une seule pastille")
        XCTAssertTrue(host.model.keywordPicker.isOpen, "le menu reste ouvert")
        XCTAssertEqual(host.model.keywordPicker.query, "me", "la recherche est gardée")
    }

    func testUndoAndRedoAnAdditionTouchOnlyWhatItAdded() throws {
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        host.model.closeKeywordPicker()
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "mer")
        XCTAssertEqual(try keys("2024/03/b.jpg"), ["mer"])

        let manager = host.model.activeUndoManager
        XCTAssertTrue(manager === host.model.keywordEdit.undoManager, "⌘Z va aux mots-clés")
        XCTAssertEqual(manager.undoActionName, "Ajout du mot-clé « Mer »")
        manager.undo()
        XCTAssertEqual(try keys("2024/03/a.jpg"), ["mer"], "« Annuler » laisse ce qui était déjà là")
        XCTAssertEqual(try keys("2024/03/b.jpg"), [])
        XCTAssertTrue(manager.canUndo, "l'ajout précédent reste annulable")
        XCTAssertEqual(manager.redoActionName, "Ajout du mot-clé « Mer »")

        manager.redo()
        XCTAssertEqual(try keys("2024/03/b.jpg"), ["mer"])
        manager.undo()
        manager.undo()
        XCTAssertEqual(try keys("2024/03/a.jpg"), [])
        XCTAssertEqual(try keys("2024/03/b.jpg"), [])
        XCTAssertFalse(manager.canUndo)
        manager.redo()
        manager.redo()
        XCTAssertEqual(try keys("2024/03/a.jpg"), ["mer"])
        XCTAssertEqual(try keys("2024/03/b.jpg"), ["mer"])
        XCTAssertEqual(try catalog.keywordAssociations(forPhoto: try host.id("2024/03/a.jpg")).count, 1, "aucun doublon")
    }

    func testUndoAndRedoARemovalRestoreTheSameAssociations() throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        host.model.closeKeywordPicker()
        let before = try addedAt("2024/03/a.jpg", key: "mer")

        host.model.removeKeywordFromTargets(pathKey: "mer", displayText: "Mer")
        XCTAssertEqual(try keys("2024/03/a.jpg"), [])
        XCTAssertEqual(host.model.activeUndoManager.undoActionName, "Retrait du mot-clé « Mer »")

        XCTAssertTrue(host.model.undoKeywordEdit())
        XCTAssertEqual(try keys("2024/03/a.jpg"), ["mer"])
        XCTAssertEqual(try keys("2024/03/b.jpg"), ["mer"])
        XCTAssertEqual(try addedAt("2024/03/a.jpg", key: "mer"), before, "remise à l'identique")
        XCTAssertEqual(host.model.keywordSection().keywords.map(\.pathKey), ["mer"])

        XCTAssertTrue(host.model.redoKeywordEdit())
        XCTAssertEqual(try keys("2024/03/a.jpg"), [])
        XCTAssertEqual(try keys("2024/03/b.jpg"), [])
        XCTAssertFalse(host.model.redoKeywordEdit(), "plus rien à rétablir : le champ garde ⇧⌘Z")
    }

    func testCommandZFollowsTheLatestKindOfGesture() async throws {
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        host.model.closeKeywordPicker()
        XCTAssertTrue(host.model.activeUndoManager === host.model.keywordEdit.undoManager)

        let paths = ["vrac/e.jpg", "vrac/f.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select(paths)
        host.model.decide(.reject)
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        XCTAssertFalse(host.model.keywordEdit.hasHistory, "une action groupée prend ⌘Z")
        XCTAssertTrue(host.model.activeUndoManager === host.model.groupActions.undoManager)

        host.model.removeKeywordFromTargets(pathKey: "mer", displayText: "Mer")
        try host.select(["2024/03/a.jpg"])
        host.model.removeKeywordFromTargets(pathKey: "mer", displayText: "Mer")
        XCTAssertFalse(host.model.groupActions.undoManager.canUndo, "un geste sur les mots-clés fait expirer l'annulation groupée")
        XCTAssertTrue(host.model.activeUndoManager === host.model.keywordEdit.undoManager)
        XCTAssertEqual(host.model.decisionState.decisions[ids[0]], .reject)
    }

    func testLibraryChangeForgetsTheHistory() async throws {
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        XCTAssertTrue(host.model.keywordEdit.hasHistory)
        host.model.keywordEdit.reset()
        XCTAssertFalse(host.model.keywordEdit.hasHistory)
        XCTAssertFalse(host.model.undoKeywordEdit())
        XCTAssertEqual(try keys("2024/03/a.jpg"), ["mer"])
    }
}

/// Slice 098 : lignes du menu d'ajout, marques et navigation clavier, sans vue.
final class KeywordPickerListTests: XCTestCase {
    private let admin = LibraryKeyword(pathKey: "admin", components: ["Admin"], photoCount: 1)
    private let sarah = LibraryKeyword(pathKey: "people\u{1F}sarah", components: ["People", "Sarah"], photoCount: 2)
    private let avion = LibraryKeyword(pathKey: "auto\u{1F}fr-fr\u{1F}avion", components: ["auto", "fr-FR", "Avion"], photoCount: 3)

    func testRowsShowTheNameAndItsParentPathWithTheRightMark() {
        let list = KeywordPickerList(
            choices: [admin, sarah, avion], coverages: ["people\u{1F}sarah": .common, "admin": .partial], query: ""
        )
        XCTAssertEqual(list.rows.map(\.name), ["Admin", "Sarah", "Avion"])
        XCTAssertEqual(list.rows.map(\.parent), [nil, "People", "auto › fr-FR"])
        XCTAssertEqual(list.rows.map(\.mark), [.partial, .common, .add])
        XCTAssertEqual(list.rows.map(\.isActionable), [true, false, true])
        XCTAssertNil(list.defaultHighlight(query: ""), "à l'ouverture, rien n'est surligné")
    }

    func testCreateIsOfferedOnlyWithoutResults() {
        let none = KeywordPickerList(choices: [], coverages: [:], query: "  Mer   du Nord ")
        XCTAssertEqual(none.rows.map(\.kind), [.create("Mer du Nord")])
        XCTAssertEqual(none.defaultHighlight(query: "Mer"), KeywordPickerList.createID)
        XCTAssertEqual(KeywordPickerList(choices: [], coverages: [:], query: "   ").rows, [])
        XCTAssertFalse(KeywordPickerList(choices: [admin], coverages: [:], query: "ad").rows.contains { $0.id == KeywordPickerList.createID })
    }

    func testArrowKeysMoveWithoutWrappingAndReturnSkipsChecks() {
        let list = KeywordPickerList(choices: [admin, sarah, avion], coverages: ["people\u{1F}sarah": .common], query: "a")
        XCTAssertEqual(list.moved(from: nil, by: 1), "admin")
        XCTAssertEqual(list.moved(from: nil, by: -1), avion.pathKey)
        XCTAssertEqual(list.moved(from: "admin", by: 1), sarah.pathKey)
        XCTAssertEqual(list.moved(from: avion.pathKey, by: 1), avion.pathKey)
        XCTAssertEqual(list.moved(from: "admin", by: -1), "admin")
        XCTAssertEqual(list.moved(from: "disparu", by: 1), "admin")
        XCTAssertEqual(list.submitted(highlighted: "admin")?.id, "admin")
        XCTAssertNil(list.submitted(highlighted: sarah.pathKey), "une coche indique l'état ; rien n'est ajouté")
        XCTAssertNil(list.submitted(highlighted: nil))
        XCTAssertNil(KeywordPickerList(choices: [], coverages: [:], query: "").moved(from: nil, by: 1))
    }
}
