import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, W1 : comportements du sélecteur de mots-clés gardés pendant l'extraction de son type.
/// Écriture dans les fichiers jamais accordée : l'association reste dans Culling.
@MainActor
final class KeywordPickerCharacterizationTests: XCTestCase {
    func testTheTargetsAreFrozenWhenThePickerOpens() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let a = try host.id("2024/03/a.jpg")
        let b = try host.id("2024/03/b.jpg")
        let e = try host.id("vrac/e.jpg")
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.toggleKeywordPicker()
        XCTAssertTrue(host.model.keywordPicker.isOpen)
        XCTAssertEqual(host.model.sectionPresences().map(\.targetedCount), [], "aucun mot-clé encore")
        host.model.createKeyword(from: "Mer")
        let catalog = try XCTUnwrap(host.model.catalog)
        XCTAssertEqual(try catalog.keywordAssociations(forPhoto: a).map(\.pathKey), ["mer"])
        XCTAssertEqual(try catalog.keywordAssociations(forPhoto: b).map(\.pathKey), ["mer"])
        XCTAssertNil(host.model.keywordPicker.notice)
        XCTAssertEqual(host.model.writeAccess.notice?.kind, .keywords)
        XCTAssertEqual(host.model.sectionPresences().map(\.targetedCount), [2], "les présences suivent les cibles figées")
        // Lecture des mots-clés du fichier encore en attente dans ce montage : jamais « commun ».
        XCTAssertEqual(host.model.sectionPresences().map(\.coverage), [.partial])
        XCTAssertEqual(host.model.keywordPickerChoices().map(\.pathKey), ["mer"])
        XCTAssertEqual(host.model.keywordTargetCoverages()["mer"], .partial)

        // Une autre sélection ferme le menu : il ne montre plus les coches de a et b, et rien ne part vers e.
        try host.select(["vrac/e.jpg"])
        XCTAssertFalse(host.model.keywordPicker.isOpen, "changer de sélection ferme le menu")
        XCTAssertEqual(host.model.keywordPickerChoices(), [], "fermé : plus de cible")
        XCTAssertEqual(host.model.sectionPresences().map(\.targetedCount), [], "fermé : la sélection reprend la main")
        XCTAssertNil(host.model.keywordTargetCoverages()["mer"], "e n'a pas « mer »")
        host.model.createKeyword(from: "Ciel")
        XCTAssertEqual(try catalog.keywordAssociations(forPhoto: e).map(\.pathKey), [], "menu fermé : aucun ajout")

        // Rouvert sur e : la cible est e seule.
        host.model.toggleKeywordPicker()
        XCTAssertEqual(host.model.keywordTargetCoverages()["mer"], nil)
        host.model.addKnownKeyword(pathKey: "mer", displayPath: "Mer", components: ["Mer"])
        XCTAssertEqual(try catalog.keywordAssociations(forPhoto: e).map(\.pathKey), ["mer"])
        XCTAssertEqual(try catalog.keywordAssociations(forPhoto: a).map(\.pathKey), ["mer"])
    }

    func testReopeningStartsWithAnEmptyQueryAndTogglingCloses() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        host.model.createKeyword(from: "Mer")
        host.model.createKeyword(from: "Montagne")
        host.model.keywordPicker.query = "mon"
        XCTAssertEqual(host.model.keywordPickerChoices().map(\.pathKey), ["montagne"])
        var changes = 0
        let sink = host.model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        host.model.toggleKeywordPicker()
        XCTAssertFalse(host.model.keywordPicker.isOpen)
        XCTAssertGreaterThan(changes, 0)
        XCTAssertEqual(host.model.keywordPicker.query, "")
        host.model.createKeyword(from: "Ciel")
        XCTAssertEqual(try XCTUnwrap(host.model.catalog).keywordAssociations(forPhoto: try host.id("2024/03/a.jpg")).count, 2,
                       "fermé : rien n'est associé")
        host.model.applySelection(SelectionState.empty)
        host.model.toggleKeywordPicker()
        XCTAssertFalse(host.model.keywordPicker.isOpen, "sans cible, le sélecteur ne s'ouvre pas")
        try host.select(["2024/03/a.jpg"])
        host.model.toggleKeywordPicker()
        XCTAssertTrue(host.model.keywordPicker.isOpen)
        XCTAssertEqual(host.model.keywordPicker.query, "")
        XCTAssertEqual(host.model.keywordPickerChoices().map(\.pathKey), ["mer", "montagne"])
        host.model.createKeyword(from: "   ")
        XCTAssertNil(host.model.keywordPicker.notice, "un nom vide ne pose aucun avis")
    }
}
