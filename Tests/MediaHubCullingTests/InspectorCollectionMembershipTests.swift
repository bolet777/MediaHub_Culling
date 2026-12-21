import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Section « Collections » de l'inspecteur : elle montre les collections manuelles de la photo sélectionnée, et suit
/// le changement de sélection, l'ajout et le retrait (specs/005, specs/040 C-52/C-53, specs/039 FR-014).
/// Un couple groupé JPEG/DNG garde la section d'une photo seule (E04) ; seule la sélection multiple passe en mode
/// groupe (E09). Bibliothèque et catalogue temporaires ; hors écran, clics synthétiques.
@MainActor
final class InspectorCollectionMembershipTests: XCTestCase {
    private var host: InspectorTestHost!

    override func setUp() async throws {
        host = try await InspectorTestHost.make()
    }

    override func tearDown() async throws {
        host?.close()
        host = nil
    }

    // MARK: - Défaut observé

    /// Défaut observé (R0008810) : un couple JPEG/DNG rangé dans « coiffeur » laissait la section vide (ni compteur,
    /// ni ligne), parce que ses deux fichiers cibles le faisaient passer pour une sélection multiple.
    func testCoupleShowsTheCollectionThatAlreadyHoldsIt() async throws {
        let coiffeur = try await makeCollection("coiffeur", holding: ["IMG_2001.jpg", "IMG_2001.dng"])
        try await host.select(["IMG_2001.jpg"])
        XCTAssertEqual(host.model.actionTargetPhotoIDs().count, 2, "précondition : l'entrée est un couple groupé")
        XCTAssertEqual(host.model.selectionCount, 1)

        try await openSection()
        XCTAssertEqual(host.value("inspector-count-collections"), "1")
        XCTAssertEqual(rows(), ["coiffeur"])
        XCTAssertNotEqual(host.label("inspector-open-collections"), GroupActionText.removeNeedsOnePhoto)
        XCTAssertEqual(host.label("inspector-add"), L10n.text("CollectionMembershipPanel.ajouterCollection"))
        XCTAssertTrue(try members(of: coiffeur).isSuperset(of: [id("IMG_2001.jpg"), id("IMG_2001.dng")]))
    }

    // MARK: - Photo seule

    func testSwitchingFromAPhotoWithACollectionToOneWithoutAndBackLeavesNoStaleState() async throws {
        _ = try await makeCollection("coiffeur", holding: ["portrait.jpg"])
        try await host.select(["portrait.jpg"])
        try await openSection()
        XCTAssertEqual(rows(), ["coiffeur"])
        XCTAssertEqual(host.value("inspector-count-collections"), "1")

        try await host.select(["paysage.jpg"])
        XCTAssertEqual(rows(), [], "aucune collection de la photo précédente")
        XCTAssertEqual(host.value("inspector-count-collections"), "0")
        XCTAssertEqual(host.label("inspector-open-collections"), ManualCollectionText.inNoCollection)

        try await host.select(["portrait.jpg"])
        XCTAssertEqual(rows(), ["coiffeur"])
        XCTAssertEqual(host.value("inspector-count-collections"), "1")
        XCTAssertNil(host.marker("inspector-open-collections"), "la phrase « aucune collection » a disparu")
    }

    func testAPhotoInSeveralCollectionsShowsEachOfThem() async throws {
        _ = try await makeCollection("coiffeur", holding: ["portrait.jpg"])
        _ = try await makeCollection("à imprimer", holding: ["portrait.jpg", "paysage.jpg"])
        _ = try await makeCollection("vacances", holding: ["paysage.jpg"])
        try await host.select(["portrait.jpg"])
        try await openSection()
        XCTAssertEqual(Set(rows()), ["coiffeur", "à imprimer"])
        XCTAssertEqual(rows().count, 2)
        XCTAssertEqual(host.value("inspector-count-collections"), "2")
    }

    /// Ajout, ajout par une autre voie (observation du catalogue), retrait : la photo reste sélectionnée.
    func testAddingAndRemovingRefreshesTheSectionWhileThePhotoStaysSelected() async throws {
        let coiffeur = try await makeCollection("coiffeur", holding: [])
        let imprimer = try await makeCollection("à imprimer", holding: [])
        try await host.select(["portrait.jpg"])
        let portrait = try id("portrait.jpg")
        try await openSection()
        XCTAssertEqual(rows(), [])

        host.model.addSelectedPhoto(toCollection: coiffeur)
        try await settleUntil("ajout affiché") { self.rows() == ["coiffeur"] }
        XCTAssertEqual(host.value("inspector-count-collections"), "1")

        // Écriture hors de l'inspecteur (glisser-déposer, autre fenêtre) : l'observation suffit.
        try XCTUnwrap(host.model.catalog).addPhoto(portrait, toCollection: imprimer)
        try await settleUntil("ajout extérieur affiché") { Set(self.rows()) == ["coiffeur", "à imprimer"] }
        XCTAssertEqual(host.value("inspector-count-collections"), "2")

        host.model.removeSelectedPhoto(fromCollection: coiffeur)
        try await settleUntil("retrait affiché") { self.rows() == ["à imprimer"] }
        XCTAssertEqual(host.value("inspector-count-collections"), "1")
        XCTAssertEqual(host.model.selectedPhotoID, portrait, "la sélection ne change pas hors de la collection affichée")
        XCTAssertEqual(try members(of: coiffeur), [])
        XCTAssertEqual(try members(of: imprimer), [portrait])
    }

    // MARK: - Couple JPEG/DNG

    /// Règles livrées (specs/039 FR-014, 040 FR-026) : l'ajout et le retrait visent les deux fichiers du couple.
    func testCoupleAddAndRemoveTargetBothFilesAndRefreshTheSection() async throws {
        let coiffeur = try await makeCollection("coiffeur", holding: [])
        try await host.select(["IMG_2001.jpg"])
        let couple: Set<Int64> = [try id("IMG_2001.jpg"), try id("IMG_2001.dng")]
        try await openSection()
        XCTAssertEqual(host.label("inspector-open-collections"), ManualCollectionText.inNoCollection)

        host.model.addSelectedPhoto(toCollection: coiffeur)
        try await settleUntil("ajout du couple affiché") { self.rows() == ["coiffeur"] }
        XCTAssertEqual(host.value("inspector-count-collections"), "1")
        XCTAssertEqual(try members(of: coiffeur), couple, "les deux fichiers, une fois chacun")

        host.model.removeSelectedPhoto(fromCollection: coiffeur)
        try await settleUntil("retrait du couple affiché") { self.rows().isEmpty }
        XCTAssertEqual(host.label("inspector-open-collections"), ManualCollectionText.inNoCollection)
        XCTAssertEqual(try members(of: coiffeur), [])
    }

    // MARK: - Sélection multiple

    /// La sélection multiple garde le mode groupe (C-53) ; revenir à une photo montre ses collections, sans reste.
    func testMultipleSelectionKeepsTheGroupRowThenASinglePhotoShowsItsCollections() async throws {
        _ = try await makeCollection("coiffeur", holding: ["portrait.jpg", "IMG_2001.jpg", "IMG_2001.dng"])
        try await host.select(["paysage.jpg", "portrait.jpg"])
        try await openSection()
        XCTAssertNil(host.marker("inspector-count-collections"), "pas de compteur pour un groupe")
        XCTAssertEqual(host.label("inspector-open-collections"), GroupActionText.removeNeedsOnePhoto)
        XCTAssertEqual(rows(), [])

        try await host.select(["portrait.jpg", "IMG_2001.jpg"])
        XCTAssertNil(host.marker("inspector-count-collections"), "un couple dans une sélection multiple reste un groupe")
        XCTAssertEqual(rows(), [])

        try await host.select(["portrait.jpg"])
        XCTAssertEqual(rows(), ["coiffeur"])
        XCTAssertEqual(host.value("inspector-count-collections"), "1")
    }

    // MARK: - Aides

    private func id(_ path: String) throws -> Int64 { try host.bench.id(path) }

    private func rows() -> [String] {
        host.markers("inspector-collection-row").compactMap { $0.accessibilityLabel() }
    }

    private func members(of collectionID: Int64) throws -> Set<Int64> {
        Set(try XCTUnwrap(host.model.catalog).photoIDs(inCollection: collectionID))
    }

    private func openSection() async throws {
        if host.value("inspector-row-collections") != "ouvert" { try await host.click("inspector-toggle-collections") }
        XCTAssertEqual(host.value("inspector-row-collections"), "ouvert")
    }

    /// Collection manuelle créée dans le catalogue temporaire, puis attendue dans la liste de la bibliothèque.
    private func makeCollection(_ name: String, holding paths: [String]) async throws -> Int64 {
        let catalog = try XCTUnwrap(host.model.catalog)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let collection = try catalog.createManualCollection(libraryID: libraryID, name: name)
        if !paths.isEmpty { try catalog.addPhotos(try paths.map(id), toCollection: collection.id) }
        try await InspectorComparisonBench.wait("collection « \(name) » publiée") {
            self.host.model.collectionLists.manualCollections.contains { $0.id == collection.id && $0.presentCount == paths.count }
        }
        return collection.id
    }

    private func settleUntil(_ what: String, _ condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            try await host.settle()
            if condition() { return }
        }
        XCTAssertTrue(condition(), "condition non atteinte : \(what) — lignes \(rows())")
    }
}
