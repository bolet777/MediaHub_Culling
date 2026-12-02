import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// La découverte de la slice 001 face aux décisions de la slice 002 : ce que devient une décision quand
/// la photo disparaît, est renommée, déplacée ou remplacée (`research.md`, section 4). Dossier et
/// catalogue temporaires seulement.
///
/// Slice 008 : ces tests décrivent le comportement **sur un volume sans identifiant de fichier pris en
/// charge** (HFS+, exFAT, réseau…, ici `NoIdentifierFileObserver`) : aucun rapprochement, l'identité
/// reste le chemin. Le comportement sur APFS (rapprochement, remplacement au même chemin) est dans
/// `RelocationDiscoveryTests`.
final class DecisionDiscoveryTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-decision-discovery")
        store = try TestCatalog()
        try folder.addImage("a/one.jpg", shade: 0.2)
        try folder.addImage("a/two.jpg", shade: 0.4)
        try folder.addImage("b/three.png", format: .png, shade: 0.6)
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    @discardableResult
    private func discover() async -> DiscoveryOutcome {
        await LibraryDiscovery(catalog: store.catalog, observer: NoIdentifierFileObserver())
            .run(library: library, root: folder.root) { _ in }
    }

    private func photo(_ path: String) throws -> Photo? {
        try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == path }
    }

    func testDecisionSurvivesFullRediscoveryOfTheSameFolder() async throws {
        await discover()
        let one = try XCTUnwrap(photo("a/one.jpg"))
        try store.catalog.setDecision(.keep, forPhoto: one.id)
        let before = try store.rawDecisionRows()

        let outcome = await discover()

        XCTAssertEqual(outcome, .completed(found: 3, removed: 0))
        XCTAssertEqual(try photo("a/one.jpg")?.id, one.id)
        XCTAssertEqual(try store.catalog.decision(forPhoto: one.id), .keep)
        XCTAssertEqual(try store.rawDecisionRows(), before, "la découverte ne modifie aucune ligne de décision")
    }

    func testFileModifiedInPlaceKeepsItsDecision() async throws {
        await discover()
        let two = try XCTUnwrap(photo("a/two.jpg"))
        try store.catalog.setDecision(.maybe, forPhoto: two.id)

        try folder.addImage("a/two.jpg", width: 200, height: 150, shade: 0.9) // même chemin, autre contenu
        await discover()

        let after = try XCTUnwrap(photo("a/two.jpg"))
        XCTAssertEqual(after.id, two.id, "même chemin : même photo, y compris si le fichier change")
        XCTAssertNotEqual(after.byteSize, two.byteSize)
        XCTAssertEqual(try store.catalog.decision(forPhoto: after.id), .maybe)
    }

    func testDecidedPhotoThatDisappearsKeepsItsDecisionAndAFileCreatedAtTheSamePathDoesNotInheritIt() async throws {
        await discover()
        let one = try XCTUnwrap(photo("a/one.jpg"))
        let two = try XCTUnwrap(photo("a/two.jpg"))
        try store.catalog.setDecision(.reject, forPhoto: one.id)
        try store.catalog.setDecision(.keep, forPhoto: two.id)

        // 1. Le fichier disparaît d'un dossier lisible.
        try FileManager.default.removeItem(at: folder.url("a/one.jpg"))
        let gone = await discover()
        XCTAssertEqual(gone, .completed(found: 2, removed: 1))
        XCTAssertNil(try photo("a/one.jpg"), "la photo quitte la liste (règle de la slice 001)")
        XCTAssertNil(try store.catalog.decision(forPhoto: one.id), "décision orpheline : ni lue ni affichée")
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id), [two.id: .keep])
        let orphan = try XCTUnwrap(store.rawDecisionRows().first { $0.photoId == one.id })
        XCTAssertEqual(orphan.flag, "reject", "la décision reste enregistrée")
        XCTAssertEqual(orphan.libraryId, library.id)
        XCTAssertEqual(orphan.relativePath, "a/one.jpg", "contexte conservé pour une récupération future")

        // 2. Un NOUVEAU fichier apparaît au même chemin.
        try folder.addImage("a/one.jpg", width: 100, height: 100, shade: 0.95)
        let back = await discover()
        XCTAssertEqual(back, .completed(found: 3, removed: 0))
        let reborn = try XCTUnwrap(photo("a/one.jpg"))
        XCTAssertNotEqual(reborn.id, one.id, "nouvelle photo, nouvel identifiant")
        XCTAssertGreaterThan(reborn.id, one.id)
        XCTAssertNil(try store.catalog.decision(forPhoto: reborn.id), "aucune réattribution automatique")
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id), [two.id: .keep])

        // 3. Plusieurs relectures de plus ne rapprochent rien non plus.
        await discover()
        await discover()
        XCTAssertNil(try store.catalog.decision(forPhoto: reborn.id))
        let rows = try store.rawDecisionRows()
        XCTAssertEqual(Set(rows.map(\.photoId)), [one.id, two.id], "la ligne orpheline est restée intacte, rien n'a été ajouté")
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first { $0.photoId == one.id }, orphan)
    }

    /// Deux cas à ne pas confondre (`research.md`, section 4). L'identité est un
    /// chemin vu par la découverte : ce qui compte est qu'une découverte ait
    /// observé l'ABSENCE du fichier, pas ce que le fichier contient.
    func testReplacedInPlaceKeepsTheDecisionButDisappearedThenRecreatedDoesNotWhenAbsenceWasObserved() async throws {
        await discover()
        let one = try XCTUnwrap(photo("a/one.jpg"))
        let two = try XCTUnwrap(photo("a/two.jpg"))
        try store.catalog.setDecision(.keep, forPhoto: one.id)
        try store.catalog.setDecision(.reject, forPhoto: two.id)

        // A. Remplacé sur place : supprimé et recréé avec un AUTRE contenu, sans
        //    qu'aucune découverte n'ait vu le fichier absent. Même photo, même décision.
        try FileManager.default.removeItem(at: folder.url("a/one.jpg"))
        try folder.addImage("a/one.jpg", width: 300, height: 200, shade: 0.99)
        await discover()
        let replaced = try XCTUnwrap(photo("a/one.jpg"))
        XCTAssertEqual(replaced.id, one.id, "limite connue : un autre contenu au même chemin est la même photo")
        XCTAssertEqual(try store.catalog.decision(forPhoto: replaced.id), .keep, "elle garde actuellement sa décision")

        // B. Disparu puis recréé : une découverte a vu le fichier absent, puis il revient.
        try FileManager.default.removeItem(at: folder.url("a/two.jpg"))
        await discover()
        XCTAssertNil(try photo("a/two.jpg"))
        try folder.addImage("a/two.jpg", shade: 0.4)    // même contenu qu'avant, même chemin
        await discover()
        let recreated = try XCTUnwrap(photo("a/two.jpg"))
        XCTAssertNotEqual(recreated.id, two.id, "nouvelle photo, même avec un contenu identique")
        XCTAssertNil(try store.catalog.decision(forPhoto: recreated.id), "sans décision : rien n'est rapproché automatiquement")
        XCTAssertEqual(
            try store.rawDecisionRows().first { $0.photoId == two.id }?.flag, "reject",
            "l'ancienne décision reste enregistrée, inerte"
        )
    }

    func testRenamedAndMovedFilesBecomeNewPhotosWithoutDecisionAndOldDecisionStaysInert() async throws {
        // Limite connue et documentée : pas de rapprochement dans cette slice.
        await discover()
        let one = try XCTUnwrap(photo("a/one.jpg"))
        let three = try XCTUnwrap(photo("b/three.png"))
        try store.catalog.setDecision(.keep, forPhoto: one.id)
        try store.catalog.setDecision(.maybe, forPhoto: three.id)

        try FileManager.default.moveItem(at: folder.url("a/one.jpg"), to: folder.url("a/one-renamed.jpg"))
        try FileManager.default.createDirectory(at: folder.url("c"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.url("b/three.png"), to: folder.url("c/three.png"))
        await discover()

        let renamed = try XCTUnwrap(photo("a/one-renamed.jpg"))
        let moved = try XCTUnwrap(photo("c/three.png"))
        XCTAssertNotEqual(renamed.id, one.id)
        XCTAssertNotEqual(moved.id, three.id)
        XCTAssertNil(try store.catalog.decision(forPhoto: renamed.id))
        XCTAssertNil(try store.catalog.decision(forPhoto: moved.id))
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id), [:])
        let stored = Dictionary(uniqueKeysWithValues: try store.rawDecisionRows().map { ($0.photoId, $0.flag) })
        XCTAssertEqual(stored, [one.id: "keep", three.id: "maybe"], "les deux décisions restent enregistrées, inertes")
    }

    func testDecisionsAreNeverWrittenNextToThePhotos() async throws {
        await discover()
        let before = try folder.snapshot()
        for photo in try store.catalog.photos(inLibrary: library.id) {
            try store.catalog.setDecision(.reject, forPhoto: photo.id)
        }
        await discover()
        XCTAssertEqual(try folder.snapshot(), before, "« Rejeter » ne supprime, ne déplace et n'écrit rien")
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id).count, 3)
    }
}
