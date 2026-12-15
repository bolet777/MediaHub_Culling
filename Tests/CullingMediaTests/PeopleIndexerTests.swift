import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Lecture des personnes d'une bibliothèque de fixtures P01 à P29 (`research.md`, section 8), avec la vraie
/// découverte, la vraie lecture et un catalogue temporaire. **Prouve** ce que ces fixtures contiennent ; ne prouve
/// rien sur les fichiers réels de digiKam ou d'un autre outil. Aucune photo réelle ; le dossier n'est jamais écrit.
final class PeopleIndexerTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var fixtures: [PeopleFixture] = []

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-people-indexing")
        store = try TestCatalog()
        fixtures = try PeopleLibraryFixtures.populate(folder)
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    /// Compte les ouvertures de fichiers demandées au lecteur.
    private final class SpyReader: KeywordMetadataReading, @unchecked Sendable {
        private let inner = MetadataReader()
        private let lock = NSLock()
        private var calls: [String] = []
        var all: [String] { lock.lock(); defer { lock.unlock() }; return calls }
        private func record(_ kind: String, _ url: URL) { lock.lock(); calls.append("\(kind):\(url.lastPathComponent)"); lock.unlock() }

        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult {
            record("readImage", url)
            return inner.readImage(at: url, fileExtension: fileExtension)
        }
        func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            record("image", url)
            return inner.readImageWithPeople(at: url, fileExtension: fileExtension)
        }
    }

    private func discover() async {
        _ = await LibraryDiscovery(catalog: store.catalog).run(library: library, root: folder.root) { _ in }
    }

    @discardableResult
    private func index(retry: Bool = false, reader: KeywordMetadataReading = MetadataReader()) async -> KeywordIndexOutcome {
        await KeywordIndexer(catalog: store.catalog, reader: reader)
            .run(library: library, root: folder.root, retryUnreadable: retry, progress: { _, _ in })
    }

    private func photo(_ path: String) throws -> Photo {
        try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path)
    }

    private func info(_ path: String) throws -> PhotoPeopleInfo {
        try store.catalog.peopleInfo(forPhoto: photo(path).id)
    }

    // MARK: - La matrice

    func testEveryFixtureIsReadAsExpected() async throws {
        XCTAssertEqual(fixtures.count, PeopleLibraryFixtures.photoCount)
        await discover()
        XCTAssertEqual(try store.catalog.photos(inLibrary: library.id).count, PeopleLibraryFixtures.photoCount)
        let outcome = await index()
        guard case let .completed(read, _, _) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, PeopleLibraryFixtures.photoCount)

        for fixture in fixtures {
            let info = try info(fixture.path)
            XCTAssertEqual(info.state, fixture.state, "\(fixture.id) \(fixture.path)")
            XCTAssertEqual(info.summary, fixture.people.sorted { $0.lowercased() < $1.lowercased() }, "\(fixture.id) \(fixture.path)")
            XCTAssertEqual(info.unnamedFaces, fixture.unnamedFaces, "\(fixture.id) visages sans nom")
            XCTAssertEqual(info.invalidRegions, fixture.invalidRegions, "\(fixture.id) zones invalides")
            XCTAssertEqual(info.notices, fixture.notices, "\(fixture.id) avertissements")
        }
    }

    func testTheSectionHasExactlyTheExpectedPeopleAndNothingMore() async throws {
        await discover()
        await index()
        let people = try store.catalog.people(inLibrary: library.id)
        XCTAssertEqual(people.map { "\($0.displayName) \($0.photoCount)" }, PeopleLibraryFixtures.expectedPeople.map { "\($0.name) \($0.count)" })
        let keys = Set(people.map(\.nameKey))
        XCTAssertFalse(keys.contains("rex"), "une région d'animal n'est pas une personne")
        XCTAssertFalse(keys.contains("people/thomas"), "un mot-clé n'est pas une personne")
        XCTAssertFalse(keys.contains(""), "un nom vide n'est pas une personne")
        // « camille », « Camille » et « Camille » (deux visages) : une seule ligne ; « Camille Durand » : une autre.
        XCTAssertEqual(people.filter { $0.nameKey.hasPrefix("camille") }.count, 2)
    }

    func testEveryPersonCountEqualsTheNumberOfPhotosOfItsView() async throws {
        await discover()
        await index()
        for person in try store.catalog.people(inLibrary: library.id) {
            let ids = try store.catalog.photoIDs(inLibrary: library.id, withPerson: person.nameKey)
            XCTAssertEqual(ids.count, person.photoCount, person.displayName)
            XCTAssertEqual(Set(ids).count, ids.count, "chaque photo une fois : \(person.displayName)")
        }
    }

    func testAKeywordRemainsAKeywordAndIsNotAPerson() async throws {
        await discover()
        await index()
        let keywordInfo = try store.catalog.keywordInfo(forPhoto: photo("mot-cle-prenom.jpg").id)
        XCTAssertEqual(keywordInfo.keywords.map(\.displayText).sorted(), ["Camille", "People/Thomas"], "mots-clés intacts (dc:subject est à plat : « / » ne fait pas de hiérarchie)")
        XCTAssertEqual(try info("mot-cle-prenom.jpg").state, .noPerson)
        XCTAssertEqual(try info("mot-cle-prenom.jpg").people, [])
    }

    func testLibraryLimitsCountUnreadAndPotentiallyIncompletePhotos() async throws {
        await discover()
        await index()
        // Non lues, sans aucun nom : JPEG tronqué (P19), les deux GIF (P20, P29 : leur `.xmp` n'est pas lu).
        // Incomplètes : régions non interprétées (P17), HEIC/HEIF avec régions MWG (P26, P27, P28).
        XCTAssertEqual(
            try store.catalog.peopleReadLimits(inLibrary: library.id),
            PeopleReadLimits(photosUnread: 3, photosPotentiallyIncomplete: 4)
        )
    }

    func testHEICAndHEIFNeverConcludeNoPersonNorUnnamedFacesWhenTheMWGNamesAreUnsupported() async throws {
        await discover()
        await index()
        let heic = try info("heic-mwg.heic")
        XCTAssertEqual(heic.state, .noPerson)
        XCTAssertTrue(heic.isPotentiallyIncomplete, "« Aucune personne lue », jamais « Aucune personne inscrite »")
        XCTAssertEqual(heic.unnamedFaces, 0, "ne conclut pas « visages sans nom »")
        // Les noms correctement lus dans une autre structure sont conservés.
        XCTAssertEqual(try info("heic-mwg-et-microsoft.heic").summary, ["Thomas [image · zone de visage]"])
        XCTAssertEqual(try info("heif-adapte.heif").summary, ["Camille [image · zone de visage]"])
        XCTAssertTrue(try info("heif-adapte.heif").isPotentiallyIncomplete)
    }

    func testAGIFStaysUnreadEvenWithANeighbouringXMP() async throws {
        await discover()
        await index()
        XCTAssertEqual(try info("animation-sidecar.gif").state, .unread, "slice 074 : le `.xmp` n'est pas lu")
        XCTAssertEqual(try info("animation.gif").state, .unread)
    }

    // MARK: - Une ouverture par fichier

    func testEachFileIsOpenedOnceForKeywordsAndPeopleTogether() async throws {
        let spy = SpyReader()
        await discover()
        await index(reader: spy)
        let calls = spy.all
        XCTAssertFalse(calls.contains { $0.hasPrefix("readImage:") }, "la voie unique rend mots-clés et personnes")
        XCTAssertEqual(calls.count, Set(calls).count, "aucun fichier n'est ouvert deux fois")
        XCTAssertEqual(calls.filter { $0.hasPrefix("image:") }.count, PeopleLibraryFixtures.photoCount)
    }

    func testSecondRunReadsNothingAndAChangedXMPReadsNothing() async throws {
        await discover()
        await index()
        let before = try folder.snapshot()

        let spy = SpyReader()
        let second = await index(reader: spy)
        XCTAssertEqual(second, .completed(read: 0, failedPhotos: 0))
        XCTAssertEqual(spy.all, [], "0 fichier relu")

        try KeywordFixtures.write(
            PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: "Camille"), PeopleRegion(name: "Thomas", x: 0.8), PeopleRegion(name: "Lucas", x: 0.2)])]),
            to: "image-et-sidecar.jpg.xmp", in: folder, modified: Date(timeIntervalSinceNow: 120)
        )
        await discover()
        let spy2 = SpyReader()
        let third = await index(reader: spy2)
        XCTAssertEqual(third, .completed(read: 0, failedPhotos: 0), "slice 074 : un `.xmp` changé ne fait rien relire")
        XCTAssertEqual(spy2.all, [])
        XCTAssertEqual(try info("image-et-sidecar.jpg").summary, ["Camille [image · zone de visage]", "Thomas [image · zone de visage]"])
        XCTAssertNil(try store.catalog.people(inLibrary: library.id).first { $0.nameKey == "lucas" })

        // Hors le seul fichier que le test a écrit lui-même, le dossier est inchangé.
        var after = try folder.snapshot()
        after["image-et-sidecar.jpg.xmp"] = before["image-et-sidecar.jpg.xmp"]
        XCTAssertEqual(after, before, "la lecture n'écrit rien dans le dossier de photos")
    }

    func testAPhotoReadByThe003WithoutPeopleIsReadOnceMore() async throws {
        await discover()
        await index()
        // On remet le catalogue dans l'état d'un catalogue de la 005 : mots-clés lus, aucune personne.
        try store.rawExecute("DELETE FROM src_person; DELETE FROM src_person_read;")
        let keywordTables = try store.rawQuery("SELECT (SELECT COUNT(*) FROM src_meta), (SELECT COUNT(*) FROM src_tag)")

        let first = await index()
        XCTAssertEqual(first, .completed(read: PeopleLibraryFixtures.photoCount, failedPhotos: first.failedPhotos))
        let second = await index()
        XCTAssertEqual(second, .completed(read: 0, failedPhotos: 0), "relues une fois, pas deux")
        XCTAssertEqual(try store.rawQuery("SELECT (SELECT COUNT(*) FROM src_meta), (SELECT COUNT(*) FROM src_tag)"), keywordTables)
        XCTAssertEqual(try store.catalog.people(inLibrary: library.id).count, 5)
    }

    func testDecisionsAreUntouchedByReadingPeople() async throws {
        await discover()
        let photoOne = try photo("portrait-camille.jpg")
        try store.catalog.setDecision(.keep, forPhoto: photoOne.id)
        let decisions = try store.rawDecisionRows()
        await index()
        await index(retry: true)
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
    }
}

private extension KeywordIndexOutcome {
    var failedPhotos: Int {
        if case let .completed(_, failed, _) = self { return failed }
        return 0
    }
}
