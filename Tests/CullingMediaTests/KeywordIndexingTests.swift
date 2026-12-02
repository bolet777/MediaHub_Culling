import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Lecture des mots-clés d'une bibliothèque de fixtures (29 photos, `plan.md`),
/// avec la vraie découverte, la vraie lecture et un catalogue temporaire.
/// Aucune photo réelle ; le dossier n'est jamais écrit.
final class KeywordIndexingTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var fixtures: [KeywordFixture] = []

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-keyword-indexing")
        store = try TestCatalog()
        fixtures = try KeywordFixtures.populate(folder)
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Int] = []
        func append(_ value: Int) { lock.lock(); values.append(value); lock.unlock() }
        var all: [Int] { lock.lock(); defer { lock.unlock() }; return values }
    }

    private func discover() async -> [SidecarFile] {
        await LibraryDiscovery(catalog: store.catalog)
            .runCollectingSidecars(library: library, root: folder.root) { _ in }.sidecars
    }

    @discardableResult
    private func index(
        sidecars: [SidecarFile], retry: Bool = false, reader: KeywordMetadataReading = MetadataReader(),
        policy: IndexerBatchPolicy = .standard,
        progress: @escaping @Sendable (Int, Int) -> Void = { _, _ in }
    ) async -> KeywordIndexOutcome {
        await KeywordIndexer(catalog: store.catalog, reader: reader, policy: policy)
            .run(library: library, root: folder.root, sidecarFiles: sidecars, retryUnreadable: retry, progress: progress)
    }

    private func photo(_ path: String) throws -> Photo {
        try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path)
    }

    private func info(_ path: String) throws -> PhotoKeywordInfo {
        try store.catalog.keywordInfo(forPhoto: photo(path).id)
    }

    // MARK: - La matrice de fixtures

    func testEveryFixtureIsReadAsExpected() async throws {
        let sidecars = await discover()
        XCTAssertEqual(try store.catalog.photos(inLibrary: library.id).count, KeywordFixtures.photoCount)
        XCTAssertEqual(sidecars.count, 12, "les `.xmp` ne sont pas des photos mais sont relevés")

        let outcome = await index(sidecars: sidecars)
        guard case let .completed(read, failed, _) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, KeywordFixtures.photoCount)
        XCTAssertGreaterThan(failed, 0)

        for fixture in fixtures {
            let info = try info(fixture.path)
            XCTAssertEqual(info.state, fixture.state, "\(fixture.id) \(fixture.path)")
            XCTAssertEqual(info.summary, fixture.keywords.sorted(), "\(fixture.id) \(fixture.path)")
            XCTAssertEqual(info.notices.map { "\($0)" }.sorted(), fixture.notices.map { "\($0)" }.sorted(), "\(fixture.id) \(fixture.path)")
        }
    }

    /// F22 : caractérisation. Un XMP abîmé n'est jamais « Aucun mot-clé » par erreur silencieuse :
    /// on enregistre ce que le système rend, sans en faire une garantie.
    func testCharacterization_BrokenXMPInsideAnImage() async throws {
        await index(sidecars: await discover())
        let info = try info("xmp-abime.jpg")
        XCTAssertNotEqual(info.state, .pending)
        print("F22 xmp-abime.jpg →", info.state, info.summary, info.notices)
    }

    func testFilterFindsTheExpectedPhotos() async throws {
        await index(sidecars: await discover())
        let byID = Dictionary(uniqueKeysWithValues: try store.catalog.photos(inLibrary: library.id).map { ($0.id, $0.relativePath) })
        for expectation in KeywordFixtures.filterExpectations {
            let ids = try store.catalog.photoIDs(inLibrary: library.id, withKeyword: KeywordNormalization.key(of: expectation.keyword))
            XCTAssertEqual(Set(ids.compactMap { byID[$0] }), expectation.photos, expectation.keyword.joined(separator: " › "))
        }
        let counts = Dictionary(uniqueKeysWithValues: try store.catalog.keywords(inLibrary: library.id).map { ($0.displayText, $0.photoCount) })
        XCTAssertEqual(counts["Lieux › Architecture"], 8)
        XCTAssertEqual(counts["Architecture"], 6)
        XCTAssertEqual(counts["Styles › Architecture"], 2)
    }

    // MARK: - IPTC non lu

    func testOnlyTheXMPAndIPTCFixtureIsFlaggedAndItsKeywordsAreKept() async throws {
        await index(sidecars: await discover())
        let flagged = try store.catalog.photos(inLibrary: library.id).filter { try store.catalog.keywordInfo(forPhoto: $0.id).isPotentiallyIncomplete }
        XCTAssertEqual(flagged.map(\.relativePath), ["xmp-et-iptc.jpg"])
        XCTAssertEqual(try info("xmp-et-iptc.jpg").summary, ["Architecture [image]"], "les mots-clés effectivement lus sont conservés")
        XCTAssertEqual(try info("xmp-et-iptc.jpg").notices, [.iptcNotRead])
        XCTAssertEqual(try info("iptc-seul.jpg").notices, [], "IPTC seul : lu en entier, rien à signaler")
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id), KeywordReadLimits(photosWithIPTCNotRead: 1))
        // Le filtre et la liste ne sont pas modifiés par l'avertissement.
        XCTAssertEqual(try store.catalog.photoIDs(inLibrary: library.id, withKeyword: KeywordNormalization.key(of: ["Architecture"])).count, 6)
    }

    func testIPTCWarningFollowsTheImageAcrossRereads() async throws {
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"]), iptc: ["Rome"], shade: 0.2), to: "double.jpg", in: folder)
        var sidecars = await discover()
        await index(sidecars: sidecars)
        XCTAssertEqual(try info("double.jpg").notices, [.iptcNotRead])
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id).photosWithIPTCNotRead, 2)

        // Image inchangée : rien n'est relu, l'avertissement reste.
        let again = await index(sidecars: sidecars)
        XCTAssertEqual(again, .completed(read: 0, failedPhotos: 0))
        XCTAssertEqual(try info("double.jpg").notices, [.iptcNotRead])

        // L'image est remplacée par une version sans bloc IPTC : relue seule, avertissement levé.
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris", "Rome"]), shade: 0.3), to: "double.jpg", in: folder)
        sidecars = await discover()
        let reread = await index(sidecars: sidecars)
        XCTAssertEqual(reread, .completed(read: 1, failedPhotos: 0))
        XCTAssertEqual(try info("double.jpg").notices, [])
        XCTAssertEqual(try info("double.jpg").summary, ["Paris [image]", "Rome [image]"])
        XCTAssertEqual(try store.catalog.keywordReadLimits(inLibrary: library.id).photosWithIPTCNotRead, 1)
    }

    func testIPTCWarningIsIndependentOfTheSidecar() async throws {
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"]), iptc: ["Rome"], shade: 0.2), to: "double.jpg", in: folder)
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Lyon"]), to: "double.jpg.xmp", in: folder)
        await index(sidecars: await discover())
        XCTAssertEqual(try info("double.jpg").summary, ["Lyon [sidecar]", "Paris [image]"])
        XCTAssertEqual(try info("double.jpg").notices, [.iptcNotRead])
    }

    func testUnreadIsNeverDisplayedAsNoKeyword() async throws {
        await index(sidecars: await discover())
        XCTAssertEqual(try info("sans-mot-cle.jpg").state, .noKeyword)
        XCTAssertEqual(try info("illisible.jpg").state, .unread)
        XCTAssertEqual(try info("image.webp").state, .unread)
    }

    // MARK: - Lecture seule, décisions

    func testNothingIsWrittenInTheFolderAndDecisionsAreUntouched() async throws {
        let sidecars = await discover()
        let photoOne = try photo("archi-racine.jpg"), photoTwo = try photo("casse.jpg")
        try store.catalog.setDecision(.keep, forPhoto: photoOne.id)
        try store.catalog.setDecision(.reject, forPhoto: photoTwo.id)
        let before = try folder.snapshot()
        let decisions = try store.rawDecisionRows()
        let assets = try store.rawQuery("SELECT * FROM src_asset ORDER BY id")

        await index(sidecars: sidecars)
        await index(sidecars: sidecars, retry: true)

        XCTAssertEqual(try folder.snapshot(), before, "aucun fichier créé, modifié ni supprimé, `.xmp` compris")
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try store.rawQuery("SELECT * FROM src_asset ORDER BY id"), assets)
    }

    // MARK: - Lecture incrémentale

    func testSecondRunReadsNothingAndAChangedFileReadsOnlyItsPhoto() async throws {
        var sidecars = await discover()
        await index(sidecars: sidecars)

        let counter = Counter()
        let second = await index(sidecars: sidecars) { done, total in if done == 0 { counter.append(total) } }
        XCTAssertEqual(second, .completed(read: 0, failedPhotos: 0))
        XCTAssertEqual(counter.all, [0], "rien à lire")

        // Un sidecar est modifié.
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Rome"]), to: "sidecar-seul.jpg.xmp", in: folder,
                                         modified: Date(timeIntervalSinceNow: 120))
        sidecars = await discover()
        var outcome = await index(sidecars: sidecars)
        XCTAssertEqual(outcome, .completed(read: 1, failedPhotos: 0))
        XCTAssertEqual(try info("sidecar-seul.jpg").summary, ["Rome [sidecar]"])
        XCTAssertEqual(try info("archi-racine.jpg").summary, ["Architecture [image]"])

        // Un sidecar est ajouté, puis supprimé.
        try KeywordFixtures.writeSidecar(XMPFields(dcSubject: ["Lyon"]), to: "sans-mot-cle.jpg.xmp", in: folder)
        sidecars = await discover()
        outcome = await index(sidecars: sidecars)
        XCTAssertEqual(outcome, .completed(read: 1, failedPhotos: 0))
        XCTAssertEqual(try info("sans-mot-cle.jpg").summary, ["Lyon [sidecar]"])
        try FileManager.default.removeItem(at: folder.url("sans-mot-cle.jpg.xmp"))
        sidecars = await discover()
        outcome = await index(sidecars: sidecars)
        XCTAssertEqual(outcome, .completed(read: 1, failedPhotos: 0))
        XCTAssertEqual(try info("sans-mot-cle.jpg").state, .noKeyword, "le mot-clé de l'ancien sidecar a disparu avec lui")

        // Une image est remplacée par une autre qui porte d'autres mots-clés.
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Nice"]), shade: 0.9), to: "archi-racine.jpg", in: folder)
        sidecars = await discover()
        outcome = await index(sidecars: sidecars)
        XCTAssertEqual(outcome, .completed(read: 1, failedPhotos: 0))
        XCTAssertEqual(try info("archi-racine.jpg").summary, ["Nice [image]"])
    }

    func testUnreadableFilesAreRetriedOnlyOnExplicitRefresh() async throws {
        let sidecars = await discover()
        await index(sidecars: sidecars)
        XCTAssertEqual(try info("illisible.jpg").state, .unread)

        let again = await index(sidecars: sidecars)
        XCTAssertEqual(again, .completed(read: 0, failedPhotos: 0), "ouverture, relance : pas de relecture")
        let retried = await index(sidecars: sidecars, retry: true)
        guard case let .completed(read, failed, _) = retried else { return XCTFail("\(retried)") }
        XCTAssertEqual(read, 3, "l'image tronquée (F16 et F17) et le sidecar tronqué (F15) sont retentés : trois photos")
        XCTAssertEqual(failed, 3, "toujours illisibles : toujours signalés")
    }

    // MARK: - Interruption

    private struct CancellingReader: KeywordMetadataReading {
        let inner = MetadataReader()
        let after: Int
        let calls = Counter()
        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult {
            calls.append(1)
            if calls.all.count == after { withUnsafeCurrentTask { $0?.cancel() } }
            return inner.readImage(at: url, fileExtension: fileExtension)
        }
        func readSidecar(at url: URL) -> SidecarKeywordResult { inner.readSidecar(at: url) }
        // Slice 006 : la voie réelle de l'indexeur lit aussi les personnes ; le double doit la transmettre (et compter
        // l'appel comme `readImage`), sinon ses photos resteraient « à lire » pour leurs personnes.
        func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            calls.append(1)
            if calls.all.count == after { withUnsafeCurrentTask { $0?.cancel() } }
            return inner.readImageWithPeople(at: url, fileExtension: fileExtension)
        }
        func readSidecarWithPeople(at url: URL) -> (keywords: SidecarKeywordResult, people: PeopleExtraction?) {
            inner.readSidecarWithPeople(at: url)
        }
    }

    func testCancellationLeavesWholePhotosOnlyAndTheNextRunFinishes() async throws {
        let sidecars = await discover()
        let reader = CancellingReader(after: 5)
        // Slice 012 : avec la politique standard, les photos lues et non rangées sont abandonnées à l'annulation
        // (`KeywordBatchIndexingTests`). Ici, un lot d'une photo garde la règle d'origine, assertions inchangées.
        let perPhoto = IndexerBatchPolicy(batchSize: 1, maximumWriteDelay: 0)
        let outcome = await Task { await index(sidecars: sidecars, reader: reader, policy: perPhoto) }.value
        guard case let .cancelled(read) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, 4, "la photo en cours de lecture au moment de l'arrêt n'est pas écrite")
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["4"]])
        let pending = try store.catalog.photos(inLibrary: library.id).filter { try store.catalog.keywordInfo(forPhoto: $0.id) == .pending }
        XCTAssertEqual(pending.count, KeywordFixtures.photoCount - 4, "les autres restent « à venir », jamais à moitié lues")

        let rest = await index(sidecars: sidecars)
        guard case let .completed(readAfter, _, _) = rest else { return XCTFail("\(rest)") }
        XCTAssertEqual(readAfter, KeywordFixtures.photoCount - 4)
        XCTAssertEqual(try info("archi-champs-multiples.jpg").state != .pending, true)
    }

    func testCatalogFailureStopsReadingAndReportsIt() async throws {
        let sidecars = await discover()
        try store.rawExecute("CREATE TRIGGER stop BEFORE INSERT ON src_meta WHEN (SELECT COUNT(*) FROM src_meta) >= 3 BEGIN SELECT RAISE(ABORT, 'disque plein'); END;")
        let outcome = await index(sidecars: sidecars)
        guard case let .catalogFailed(read, message) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, 3)
        XCTAssertTrue(message.contains("disque plein"))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["3"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_asset"), [["\(KeywordFixtures.photoCount)"]], "la liste des photos reste intacte")
    }

    // MARK: - Progression

    func testProgressCountsPhotosToReadAndEndsAtTheTotal() async throws {
        let sidecars = await discover()
        let steps = Counter(), totals = Counter()
        await index(sidecars: sidecars) { done, total in steps.append(done); totals.append(total) }
        XCTAssertEqual(Set(totals.all), [KeywordFixtures.photoCount])
        XCTAssertEqual(steps.all.first, 0)
        XCTAssertEqual(steps.all.last, KeywordFixtures.photoCount)
        XCTAssertEqual(steps.all, steps.all.sorted())
    }

    func testPhotoRemovedAfterDiscoveryIsSkippedWithoutError() async throws {
        let sidecars = await discover()
        try FileManager.default.removeItem(at: folder.url("casse.jpg"))
        let outcome = await index(sidecars: sidecars)
        guard case let .completed(read, _, _) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, KeywordFixtures.photoCount - 1)
        XCTAssertEqual(try info("casse.jpg"), .pending, "la découverte suivante s'en chargera")
    }
}
