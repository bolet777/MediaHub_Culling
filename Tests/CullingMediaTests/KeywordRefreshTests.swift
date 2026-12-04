import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Actualisation des mots-clés (slice 003, story 3, T034) : ce que la vraie
/// découverte et la vraie lecture font quand un autre outil modifie des images et
/// des sidecars, vu du catalogue. Petites bibliothèques temporaires, catalogue
/// temporaire ; aucune photo réelle. Le dossier n'est modifié que par le test
/// lui-même, sur ses propres fichiers, pour simuler cet autre outil.
final class KeywordRefreshTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!

    private let decidedAt = Date(timeIntervalSince1970: 1_700_000_500)

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-keyword-refresh")
        store = try TestCatalog()
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    // MARK: - Aides

    private func jpeg(_ keywords: [String] = [], tags: [String] = [], shade: Double = 0.5) throws -> Data {
        try KeywordFixtures.jpeg(xmp: keywords.isEmpty && tags.isEmpty ? nil : XMPFields(dcSubject: keywords, digiKamTagsList: tags), shade: shade)
    }

    /// Ce que fait l'application à « Actualiser » : découverte, puis lecture avec nouvelle tentative des fichiers illisibles.
    @discardableResult
    private func refresh(reader: KeywordMetadataReading = MetadataReader()) async -> (DiscoveryOutcome, KeywordIndexOutcome) {
        // Slice 008 : volume sans identifiant de fichier pris en charge ; le cas APFS est dans `RelocationDiscoveryTests`.
        let discovered = await LibraryDiscovery(catalog: store.catalog, observer: NoIdentifierFileObserver())
            .runCollectingSidecars(library: library, root: folder.root) { _ in }
        let indexed = await KeywordIndexer(catalog: store.catalog, reader: reader).run(
            library: library, root: folder.root, sidecarFiles: discovered.sidecars, retryUnreadable: true
        ) { _, _ in }
        return (discovered.outcome, indexed)
    }

    private func assertRefreshRereads(_ expected: Int, _ message: String = "", line: UInt = #line) async {
        let outcome = await refresh()
        XCTAssertEqual(reread(outcome, line: line), expected, message, line: line)
    }

    private func reread(_ outcome: (DiscoveryOutcome, KeywordIndexOutcome), file: StaticString = #filePath, line: UInt = #line) -> Int {
        guard case let .completed(read, _, _) = outcome.1 else {
            XCTFail("\(outcome.1)", file: file, line: line)
            return -1
        }
        return read
    }

    private func photo(_ path: String) throws -> Photo {
        try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path)
    }

    private func info(_ path: String) throws -> PhotoKeywordInfo {
        try store.catalog.keywordInfo(forPhoto: photo(path).id)
    }

    private func later(_ seconds: TimeInterval = 5) -> Date { Date(timeIntervalSinceNow: seconds) }

    /// Une photo décidée, avec une date de décision connue (pour la comparaison à l'octet près).
    private func decide(_ path: String, _ decision: PhotoDecision) throws {
        try store.catalog.setDecision(decision, forPhoto: photo(path).id, at: decidedAt)
    }

    private var decisionRows: [RawDecisionRow] { get throws { try store.rawDecisionRows() } }

    // MARK: - Ajout, retrait, remplacement sur place

    func testAKeywordAddedAndThenRemovedInAnImageKeepsThePhotoAndEveryDecisionByteForByte() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.write(jpeg(["Rome"], shade: 0.4), to: "b.jpg", in: folder)
        await assertRefreshRereads(2)
        try decide("a.jpg", .keep)
        try decide("b.jpg", .reject)
        let idA = try photo("a.jpg").id
        let decisions = try decisionRows
        XCTAssertEqual(decisions.count, 2)

        // Un autre outil ajoute « Architecture » à l'image de a.jpg.
        try KeywordFixtures.write(jpeg(["Paris", "Architecture"], shade: 0.25), to: "a.jpg", in: folder, modified: later())
        let added = await refresh()
        XCTAssertEqual(reread(added), 1, "seule l'image modifiée est relue")
        XCTAssertEqual(try info("a.jpg").summary, ["Architecture [image]", "Paris [image]"])
        XCTAssertEqual(try info("b.jpg").summary, ["Rome [image]"])
        XCTAssertEqual(try photo("a.jpg").id, idA, "même photo")
        XCTAssertEqual(try decisionRows, decisions, "décisions identiques à l'octet près, `updated_at` compris")
        XCTAssertEqual(
            try store.catalog.photoIDs(inLibrary: library.id, withKeyword: KeywordNormalization.key(of: ["Architecture"])), [idA]
        )

        // Il le retire : la photo sort du filtre, rien d'autre ne bouge.
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.3), to: "a.jpg", in: folder, modified: later(10))
        await assertRefreshRereads(1)
        XCTAssertEqual(try info("a.jpg").summary, ["Paris [image]"])
        XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withKeyword: KeywordNormalization.key(of: ["Architecture"])), [])
        XCTAssertEqual(try photo("a.jpg").id, idA)
        XCTAssertEqual(try decisionRows, decisions)
    }

    func testAnImageReplacedInPlaceIsTheSamePhotoWithItsDecision() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        await refresh()
        try decide("a.jpg", .maybe)
        let id = try photo("a.jpg").id
        let decisions = try decisionRows

        // Remplacée par une autre image (autre contenu, autres mots-clés), sans que la découverte l'ait vue absente.
        try FileManager.default.removeItem(at: folder.url("a.jpg"))
        try KeywordFixtures.write(jpeg(["Nice"], shade: 0.9), to: "a.jpg", in: folder, modified: later())
        await assertRefreshRereads(1)

        XCTAssertEqual(try photo("a.jpg").id, id)
        XCTAssertEqual(try info("a.jpg").summary, ["Nice [image]"])
        XCTAssertEqual(try decisionRows, decisions)
    }

    // MARK: - Sidecars : ajout, modification, suppression, corruption

    func testASidecarAddedChangedCorruptedAndDeletedIsFollowedWithoutTouchingTheDecision() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.write(jpeg(shade: 0.4), to: "vide.jpg", in: folder)
        await refresh()
        try decide("a.jpg", .keep)
        try decide("vide.jpg", .maybe)
        let decisions = try decisionRows
        XCTAssertEqual(try info("vide.jpg").state, .noKeyword)

        // Ajout : le sidecar apporte « Rome » avec sa provenance, l'image garde « Paris ».
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Rome"]), to: "a.jpg.xmp", in: folder, modified: later())
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Lyon"]), to: "vide.jpg.xmp", in: folder, modified: later())
        await assertRefreshRereads(2)
        XCTAssertEqual(try info("a.jpg").summary, ["Paris [image]", "Rome [sidecar]"])
        XCTAssertEqual(try info("vide.jpg").summary, ["Lyon [sidecar]"])

        // Modification : « Rome » devient « Nice » et « Paris » est aussi écrit dans le sidecar : provenance recalculée.
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Nice", "Paris"]), to: "a.jpg.xmp", in: folder, modified: later(20))
        await assertRefreshRereads(1)
        XCTAssertEqual(try info("a.jpg").summary, ["Nice [sidecar]", "Paris [image et sidecar]"])

        // Corruption : le sidecar tronqué n'est jamais lu à moitié ; l'image reste lue ; la photo sans image
        // porteuse n'est PAS « Aucun mot-clé » : elle est « non lue » avec sa cause.
        try KeywordFixtures.write(KeywordFixtures.truncatedSidecar(XMPFields(dcSubject: ["Nice", "Paris", "Lyon"])), to: "a.jpg.xmp", in: folder, modified: later(30))
        try KeywordFixtures.write(KeywordFixtures.truncatedSidecar(XMPFields(dcSubject: ["Lyon", "Rome", "Nice"])), to: "vide.jpg.xmp", in: folder, modified: later(30))
        let corrupted = await refresh()
        XCTAssertEqual(reread(corrupted), 2)
        guard case let .completed(_, failed, _) = corrupted.1 else { return XCTFail("\(corrupted.1)") }
        XCTAssertEqual(failed, 2, "les deux sidecars illisibles sont comptés, ils ne sont pas passés sous silence")
        XCTAssertEqual(try info("a.jpg").summary, ["Paris [image]"], "plus aucun mot-clé du sidecar illisible")
        XCTAssertEqual(try info("a.jpg").notices, [.sidecarUnreadable("a.jpg.xmp")])
        XCTAssertEqual(try info("vide.jpg").state, .unread, "jamais « Aucun mot-clé » : le sidecar peut contenir ce qu'on ne sait pas lire")
        XCTAssertNotEqual(try info("vide.jpg").state, .noKeyword)
        XCTAssertEqual(try info("vide.jpg").notices, [.sidecarUnreadable("vide.jpg.xmp")])

        // Réparé : relu, les mots-clés reviennent.
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Lyon"]), to: "vide.jpg.xmp", in: folder, modified: later(40))
        let repaired = reread(await refresh())
        XCTAssertGreaterThanOrEqual(repaired, 1)
        XCTAssertEqual(try info("vide.jpg").summary, ["Lyon [sidecar]"])

        // Suppression : la photo revient aux mots-clés de son image, ou à « Aucun mot-clé » s'il n'y en a pas.
        try FileManager.default.removeItem(at: folder.url("a.jpg.xmp"))
        try FileManager.default.removeItem(at: folder.url("vide.jpg.xmp"))
        _ = await refresh()
        XCTAssertEqual(try info("a.jpg").summary, ["Paris [image]"])
        XCTAssertEqual(try info("a.jpg").notices, [])
        XCTAssertEqual(try info("vide.jpg").state, .noKeyword, "le mot-clé de l'ancien sidecar a disparu avec lui")

        XCTAssertEqual(try decisionRows, decisions, "aucun de ces changements de mots-clés n'a touché une décision")
    }

    func testAnUnchangedSecondRefreshReadsNothing() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Rome"]), to: "a.jpg.xmp", in: folder)
        await refresh()
        let again = await refresh()
        XCTAssertEqual(again.1, .completed(read: 0, failedPhotos: 0, notReread: 0), "ni l'image ni le sidecar ne sont relus")
        XCTAssertEqual(try info("a.jpg").summary, ["Paris [image]", "Rome [sidecar]"])
    }

    // MARK: - Avertissements

    func testTheIPTCWarningIsRecalculatedByARefresh() async throws {
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"]), iptc: ["Rome"], shade: 0.2), to: "a.jpg", in: folder)
        await refresh()
        XCTAssertEqual(try info("a.jpg").notices, [.iptcNotRead])
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id).photosWithIPTCNotRead, 1)

        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.3), to: "a.jpg", in: folder, modified: later())
        await refresh()
        XCTAssertEqual(try info("a.jpg").notices, [], "l'avertissement suit l'image, il est levé avec elle")
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id).photosWithIPTCNotRead, 0)

        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"]), iptc: ["Nice"], shade: 0.4), to: "a.jpg", in: folder, modified: later(10))
        await refresh()
        XCTAssertEqual(try info("a.jpg").notices, [.iptcNotRead])
    }

    // MARK: - Une image momentanément illisible

    func testAMomentarilyUnreadableImageIsUnreadNeverNoKeywordAndReadAgainOnceBack() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        await refresh()
        try decide("a.jpg", .keep)
        let id = try photo("a.jpg").id
        let decisions = try decisionRows

        // Un autre outil est en train de réécrire l'image : le fichier est tronqué.
        try KeywordFixtures.write(KeywordFixtures.truncatedJPEG(), to: "a.jpg", in: folder, modified: later())
        let during = await refresh()
        guard case let .completed(_, failed, _) = during.1 else { return XCTFail("\(during.1)") }
        XCTAssertEqual(failed, 1)
        XCTAssertEqual(try photo("a.jpg").id, id, "photo inchangée")
        XCTAssertEqual(try info("a.jpg").state, .unread, "illisible n'est jamais « Aucun mot-clé »")
        XCTAssertEqual(try info("a.jpg").notices, [.imageUnreadable])

        // Même fichier, même taille, toujours illisible : une actualisation le retente, pas l'ouverture.
        let retried = await refresh()
        XCTAssertEqual(reread(retried), 1, "retenté par l'actualisation")

        // L'écriture est terminée : l'image revient, la photo est relue.
        try KeywordFixtures.write(jpeg(["Paris", "Nice"], shade: 0.3), to: "a.jpg", in: folder, modified: later(10))
        await assertRefreshRereads(1)
        XCTAssertEqual(try info("a.jpg").summary, ["Nice [image]", "Paris [image]"])
        XCTAssertEqual(try photo("a.jpg").id, id)
        XCTAssertEqual(try decisionRows, decisions)
    }

    // MARK: - Identité : ce que l'actualisation ne change pas, et sa limite

    /// Caractérisation de la **limite** d'identité documentée (`research.md`, section 3 ; slice 002) :
    /// un fichier qu'une découverte complète a **vu absent** puis recréé au même chemin (c'est ce que
    /// ferait un outil qui réécrit un fichier en le supprimant d'abord) est une NOUVELLE photo sans
    /// décision ; l'ancienne décision reste enregistrée mais inerte. Ce test décrit le comportement
    /// actuel, il ne le présente pas comme une fonction. L'actualisation ne l'aggrave ni ne l'améliore.
    func testCharacterization_AFileSeenAbsentThenRecreatedIsANewPhotoAndTheOldDecisionStaysInert() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.write(jpeg(["Rome"], shade: 0.4), to: "b.jpg", in: folder)
        await refresh()
        try decide("a.jpg", .keep)
        let oldID = try photo("a.jpg").id
        let before = try decisionRows

        try FileManager.default.removeItem(at: folder.url("a.jpg"))
        let gone = await refresh()
        XCTAssertEqual(gone.0, .completed(found: 1, removed: 1), "la découverte voit le fichier absent")
        XCTAssertNil(try store.catalog.photo(id: oldID))

        try KeywordFixtures.write(jpeg(["Paris", "Architecture"], shade: 0.25), to: "a.jpg", in: folder)
        _ = await refresh()
        let recreated = try photo("a.jpg")
        XCTAssertNotEqual(recreated.id, oldID, "nouvelle photo : l'identité est le chemin tant qu'une découverte ne l'a pas vu disparaître")
        XCTAssertNil(try store.catalog.decision(forPhoto: recreated.id), "sans décision")
        XCTAssertEqual(try info("a.jpg").summary, ["Architecture [image]", "Paris [image]"], "ses mots-clés sont lus à neuf")
        XCTAssertEqual(try decisionRows, before, "l'ancienne décision reste enregistrée, inerte, jamais réattribuée")
    }

    func testARenamedPhotoWithItsSidecarIsANewPhotoAndASidecarMovedAloneChangesOnlyTheKeywords() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Rome"]), to: "a.jpg.xmp", in: folder)
        try KeywordFixtures.write(jpeg(["Nice"], shade: 0.4), to: "b.jpg", in: folder)
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Lyon"]), to: "b.jpg.xmp", in: folder)
        await refresh()
        try decide("a.jpg", .keep)
        try decide("b.jpg", .reject)
        let idB = try photo("b.jpg").id
        let before = try decisionRows

        // a.jpg et son sidecar sont renommés : nouvelle photo, ses mots-clés suivent son sidecar, sans décision.
        try FileManager.default.moveItem(at: folder.url("a.jpg"), to: folder.url("a2.jpg"))
        try FileManager.default.moveItem(at: folder.url("a.jpg.xmp"), to: folder.url("a2.jpg.xmp"))
        // Le sidecar de b.jpg est déplacé seul, dans un autre dossier : il ne se rattache plus.
        try FileManager.default.createDirectory(at: folder.url("autre"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.url("b.jpg.xmp"), to: folder.url("autre/b.jpg.xmp"))
        _ = await refresh()

        XCTAssertEqual(try info("a2.jpg").summary, ["Paris [image]", "Rome [sidecar]"])
        XCTAssertNil(try store.catalog.decision(forPhoto: photo("a2.jpg").id))
        XCTAssertFalse(try store.catalog.photos(inLibrary: library.id).contains { $0.relativePath == "a.jpg" }, "l'ancien chemin n'est plus une photo")
        XCTAssertEqual(try photo("b.jpg").id, idB, "le sidecar déplacé seul ne change pas la photo")
        XCTAssertEqual(try info("b.jpg").summary, ["Nice [image]"], "ses mots-clés effectifs ont changé : plus de sidecar rattaché")
        XCTAssertEqual(try decisionRows, before, "les décisions enregistrées sont inchangées, celle de a.jpg est inerte")
    }

    // MARK: - Reconstruction de l'index (SC-009)

    func testRebuildingTheIndexGivesTheSameKeywordsAndTouchesNoDecision() async throws {
        try KeywordFixtures.populate(folder)
        await refresh()
        try decide("archi-racine.jpg", .keep)
        try decide("sidecar-seul.jpg", .reject)
        let decisions = try decisionRows
        let tables = ["src_tag", "src_keyword", "src_sidecar"]
        func dump() throws -> [String: [[String]]] {
            Dictionary(uniqueKeysWithValues: try tables.map { ($0, try store.rawQuery("SELECT * FROM \($0) ORDER BY 1, 2, 3, 4")) })
        }
        let metaColumns = "asset_id, image_size, image_mtime, image_status, source, anomalies, iptc_unread"
        let meta = try store.rawQuery("SELECT \(metaColumns) FROM src_meta ORDER BY asset_id")
        let before = try dump()

        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_tag"), [["0"]])
        XCTAssertEqual(try decisionRows, decisions)
        await refresh()

        XCTAssertEqual(try dump(), before, "mêmes lignes de mots-clés, de sidecars et de valeurs")
        XCTAssertEqual(try store.rawQuery("SELECT \(metaColumns) FROM src_meta ORDER BY asset_id"), meta)
        XCTAssertEqual(try decisionRows, decisions)
    }

    // MARK: - Fichier disparu entre la découverte et la lecture

    func testAPhotoGoneBetweenDiscoveryAndReadingIsCountedAsNotRereadAndKeepsItsOldKeywords() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.write(jpeg(["Rome"], shade: 0.4), to: "b.jpg", in: folder)
        await refresh()
        // a.jpg change, la découverte le voit, puis le fichier disparaît avant la lecture.
        try KeywordFixtures.write(jpeg(["Paris", "Nice"], shade: 0.25), to: "a.jpg", in: folder, modified: later())
        let discovered = await LibraryDiscovery(catalog: store.catalog)
            .runCollectingSidecars(library: library, root: folder.root) { _ in }
        try FileManager.default.removeItem(at: folder.url("a.jpg"))
        let outcome = await KeywordIndexer(catalog: store.catalog).run(
            library: library, root: folder.root, sidecarFiles: discovered.sidecars, retryUnreadable: true
        ) { _, _ in }

        XCTAssertEqual(outcome, .completed(read: 0, failedPhotos: 0, notReread: 1))
        XCTAssertEqual(try info("a.jpg").summary, ["Paris [image]"], "rien n'a été écrit : les mots-clés affichés datent de la lecture précédente, et le sont déclarés")
        XCTAssertNotEqual(try info("a.jpg").state, .noKeyword)
    }

    // MARK: - Une lecture ancienne n'écrase pas une plus récente

    /// Lecteur qui a déjà lu l'image (l'ancien contenu) mais ne rend la main que quand le test le décide :
    /// une lecture lente, devancée par une plus récente. L'attente est bornée : un oubli du signal ne bloque pas la suite.
    private final class SlowReader: KeywordMetadataReading, @unchecked Sendable {
        private let inner = MetadataReader()
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult {
            let result = inner.readImage(at: url, fileExtension: fileExtension)
            entered.signal()
            _ = release.wait(timeout: .now() + 10)
            return result
        }
        func readSidecar(at url: URL) -> SidecarKeywordResult { inner.readSidecar(at: url) }
    }

    func testASlowOlderReadFinishingAfterANewerOneDoesNotOverwriteIt() async throws {
        try KeywordFixtures.write(jpeg(["Paris"], shade: 0.2), to: "a.jpg", in: folder)
        let discovered = await LibraryDiscovery(catalog: store.catalog)
            .runCollectingSidecars(library: library, root: folder.root) { _ in }

        // Lecture 1 : lit l'image (« Paris »), puis reste suspendue avant de la ranger.
        // Elle tient le verrou partagé avec la découverte. Une seconde découverte attendrait
        // ce verrou, et ce test attendrait cette découverte avant de la relâcher.
        let slow = SlowReader()
        let catalog = store.catalog, library = library!, root = folder.root
        let first = Task.detached {
            await KeywordIndexer(catalog: catalog, reader: slow).run(
                library: library, root: root, sidecarFiles: discovered.sidecars, retryUnreadable: false
            ) { _, _ in }
        }
        defer { slow.release.signal() }
        XCTAssertEqual(slow.entered.wait(timeout: .now() + 10), .success)

        // Le fichier change. Le résultat plus récent est rangé par le catalogue, avec un
        // instant de lecture postérieur au début de la lecture suspendue.
        let modified = later()
        try KeywordFixtures.write(jpeg(["Nice"], shade: 0.9), to: "a.jpg", in: folder, modified: modified)
        let values = try folder.url("a.jpg").resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let newer = PhotoKeywordRead(
            imageSize: Int64(values.fileSize ?? 0),
            imageMTime: (values.contentModificationDate ?? modified).timeIntervalSince1970,
            imageStatus: .read, sidecars: [],
            keywords: [RawKeyword(container: .image, field: .dcSubject, ord: 0, value: "Nice")],
            people: PeopleExtraction(),
            readAt: Date().addingTimeInterval(120)
        )
        XCTAssertEqual(try store.catalog.writeKeywordRead(newer, forPhoto: photo("a.jpg").id), .written)
        XCTAssertEqual(try info("a.jpg").summary, ["Nice [image]"])
        let meta = try store.rawQuery("SELECT image_size, image_mtime, read_at FROM src_meta")

        // La lecture 1 se termine : elle est ancienne, elle ne range rien.
        slow.release.signal()
        let outcome = await first.value
        XCTAssertEqual(outcome, .completed(read: 0, failedPhotos: 0, notReread: 0), "refusée comme ancienne, ni lue ni échouée")
        XCTAssertEqual(try info("a.jpg").summary, ["Nice [image]"], "le résultat le plus récent reste")
        XCTAssertEqual(try store.rawQuery("SELECT image_size, image_mtime, read_at FROM src_meta"), meta)
    }

    // MARK: - Dossier intact (SC-006)

    func testRefreshingNeverWritesInTheFolder() async throws {
        try KeywordFixtures.populate(folder)
        await refresh()
        let before = try folder.snapshot()
        await refresh()
        await refresh()
        XCTAssertEqual(try folder.snapshot(), before, "aucun fichier créé, modifié ni supprimé, sidecars compris")
    }
}
