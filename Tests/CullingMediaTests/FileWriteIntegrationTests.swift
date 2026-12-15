import CullingCore
import CullingMedia
import CryptoKit
import CullingTestSupport
import XCTest

final class FileWriteIntegrationTests: XCTestCase {
    /// Slice 073 : une écriture vérifiée ne laisse aucune sauvegarde et n'en nomme aucune.
    func testAVerifiedWriteKeepsTheSamePhotoDecisionsAndCollectionsAndLeavesNoBackup() async throws {
        let scene = try await SceneEcriture()
        defer { scene.remove() }
        let id = scene.photo.id
        try scene.catalog.setDecision(.keep, forPhoto: id)
        let collection = try scene.catalog.createManualCollection(libraryID: scene.library.id, name: "Retenues", addingPhotoID: id)
        try scene.catalog.setRating(PhotoRating(4), forPhoto: id)
        let avant = try scene.catalog.photo(id: id)
        try scene.catalog.upsertTechnical(lecture(scene.photo, libraryID: scene.library.id))

        let etat = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.catalog, assetID: id, url: scene.url,
            valeur: try XCTUnwrap(ValeurEcrite(etoiles: 4)),
            backups: scene.backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.folder.root
        )
        XCTAssertEqual(etat.kind, .verified)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scene.backups.root.path), [])
        XCTAssertNil(try scene.catalog.fileWrites(inLibrary: scene.library.id)[id]?.backupName)
        try await assertMemePhoto(scene, id: id, decision: .keep, collection: collection.id, stars: 4)
        let apres = try XCTUnwrap(scene.catalog.photo(id: id))
        XCTAssertNotEqual(apres.byteSize, avant?.byteSize)
        let technique = try XCTUnwrap(scene.catalog.technicalReading(forPhoto: id))
        XCTAssertEqual(technique.assetID, id)
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: technique, catalogSize: apres.byteSize,
                catalogMTime: apres.modifiedAt.timeIntervalSince1970,
                fileSize: apres.byteSize, fileMTime: apres.modifiedAt.timeIntervalSince1970,
                acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "jpg")
            ),
            .schedule
        )
        try assertPasDeDepart(scene)
        let noms = try FileManager.default.contentsOfDirectory(atPath: scene.folder.root.path)
        XCTAssertFalse(noms.contains { $0.hasSuffix(".xmp") })
    }

    /// Slice 073 : la restauration manuelle est retirée ; un journal de restauration laissé par une version
    /// antérieure reprend encore sur la même photo, puis sa sauvegarde est effacée.
    func testAnOldRestoreJournalResumesOnTheSamePhoto() async throws {
        let scene = try await SceneEcriture()
        defer { scene.remove() }
        let id = scene.photo.id
        try scene.catalog.setDecision(.maybe, forPhoto: id)
        let collection = try scene.catalog.createManualCollection(libraryID: scene.library.id, name: "Suite", addingPhotoID: id)
        let original = try Data(contentsOf: scene.url)
        _ = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.catalog, assetID: id, url: scene.url,
            valeur: try XCTUnwrap(ValeurEcrite(etoiles: 2)),
            backups: scene.backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.folder.root
        )
        let ecrits = try Data(contentsOf: scene.url)

        // Coupure après le remplacement : le fichier est déjà l'original.
        try journalDeRestauration(scene, id: id, original: original, ecrits: ecrits, nom: "a.octets")
        try original.write(to: scene.url)
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.catalog, libraryID: scene.library.id, root: scene.folder.root,
            backups: scene.backups.root, observer: SystemFileObserver()
        )
        try await assertMemePhoto(scene, id: id, decision: .maybe, collection: collection.id, stars: nil)
        XCTAssertEqual(try scene.catalog.fileWrites(inLibrary: scene.library.id)[id]?.kind, .local)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scene.backups.root.path), [])
        try assertPasDeDepart(scene)

        // Coupure après le journal : le fichier est encore l'écriture précédente.
        try ecrits.write(to: scene.url)
        try journalDeRestauration(scene, id: id, original: original, ecrits: ecrits, nom: "b.octets")
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.catalog, libraryID: scene.library.id, root: scene.folder.root,
            backups: scene.backups.root, observer: SystemFileObserver()
        )
        XCTAssertEqual(try Data(contentsOf: scene.url), ecrits)
        XCTAssertEqual(try scene.catalog.fileWrites(inLibrary: scene.library.id)[id]?.kind, .verified)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scene.backups.root.path), [])
        XCTAssertEqual(try scene.catalog.photos(inLibrary: scene.library.id).map(\.id), [id])
    }

    /// Slice 073 : une coupure avant la conclusion garde la sauvegarde ; la reprise s'en sert puis l'efface.
    func testAnInterruptedWriteKeepsItsBackupUntilTheResume() async throws {
        let scene = try await SceneEcriture()
        defer { scene.remove() }
        let id = scene.photo.id
        let original = try Data(contentsOf: scene.url)
        let valeur = try XCTUnwrap(ValeurEcrite(etoiles: 3))
        let bilan = RatingFileWrite.ecrire(
            au: scene.url, valeur: valeur, sauvegardeDans: scene.backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            relecture: RatingFileWrite.relectureApplication,
            journal: { url, nouveau in
                try scene.catalog.recordFileWrite(
                    assetID: id, kind: .pending, failure: nil, stars: 3, requestedClear: false,
                    backupName: url.lastPathComponent, writtenSHA256: sha(nouveau), contentSHA256: nil,
                    adoption: nil, imageToken: nil
                )
            },
            injection: .avantRemplacement
        )
        XCTAssertEqual(bilan.etat.failureReason, .interrupted)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scene.backups.root.path).count, 1)
        XCTAssertEqual(try Data(contentsOf: scene.url), original)
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.catalog, libraryID: scene.library.id, root: scene.folder.root,
            backups: scene.backups.root, observer: SystemFileObserver()
        )
        XCTAssertEqual(try scene.catalog.fileWrites(inLibrary: scene.library.id)[id]?.failureReason, .interrupted)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scene.backups.root.path), [])
    }

    /// Slice 073 : un fichier remplacé ailleurs juste après l'écriture n'est pas écrasé ; l'original n'est pas
    /// remis, sa copie est gardée et l'échec la nomme.
    func testAnOriginalThatCannotBePutBackKeepsItsCopyAndNamesIt() async throws {
        let scene = try await SceneEcriture()
        defer { scene.remove() }
        let id = scene.photo.id
        let original = try Data(contentsOf: scene.url)
        let intrus = try KeywordFixtures.jpeg(shade: 0.9)
        let etat = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.catalog, assetID: id, url: scene.url,
            valeur: try XCTUnwrap(ValeurEcrite(etoiles: 4)),
            backups: scene.backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.folder.root,
            injection: .remplacementExterne(intrus)
        )
        XCTAssertEqual(etat.kind, .failed)
        XCTAssertEqual(etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: scene.url), intrus, "le fichier arrivé d'ailleurs reste")
        let copie = try XCTUnwrap(etat.sauvegardeGardee)
        XCTAssertEqual(copie.deletingLastPathComponent().standardizedFileURL, scene.backups.root.standardizedFileURL)
        XCTAssertEqual(try Data(contentsOf: copie), original)
        XCTAssertEqual(
            try scene.catalog.fileWrites(inLibrary: scene.library.id)[id]?.backupName, copie.lastPathComponent
        )
    }

    /// Slice 073 : un original remis ne nomme aucune copie et n'en garde aucune.
    func testAnOriginalPutBackNamesNoCopy() async throws {
        let scene = try await SceneEcriture()
        defer { scene.remove() }
        let id = scene.photo.id
        let original = try Data(contentsOf: scene.url)
        let etat = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.catalog, assetID: id, url: scene.url,
            valeur: try XCTUnwrap(ValeurEcrite(etoiles: 4)),
            backups: scene.backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.folder.root,
            injection: .apresRemplacement
        )
        XCTAssertEqual(etat.kind, .failed)
        XCTAssertEqual(try Data(contentsOf: scene.url), original)
        XCTAssertNil(etat.sauvegardeGardee)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scene.backups.root.path), [])
    }

    func testActivitiesDoNotOverlap() async {
        let gate = FileActivitySerializer()
        let compteur = Compteur()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<4 {
                group.addTask {
                    await gate.run {
                        compteur.entrer()
                        try? await Task.sleep(nanoseconds: 20_000_000)
                        compteur.sortir()
                    }
                }
            }
        }
        XCTAssertEqual(compteur.peak, 1)
        XCTAssertEqual(compteur.running, 0)
    }
}

private final class SceneEcriture {
    let folder: TemporaryLibrary
    let backups: TemporaryLibrary
    let store: TestCatalog
    let library: Bibliotheque
    let photo: Photo
    var catalog: Catalog { store.catalog }
    var url: URL { folder.root.appendingPathComponent(photo.relativePath) }

    init() async throws {
        folder = try TemporaryLibrary(prefix: "culling-identite")
        backups = try TemporaryLibrary(prefix: "culling-identite-backup")
        store = try TestCatalog()
        do {
            try KeywordFixtures.jpeg(shade: 0.42).write(to: folder.url("photo.jpg"))
            library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
            let outcome = await LibraryDiscovery(
                catalog: store.catalog, backupDirectory: backups.root
            ).run(library: library, root: folder.root) { _ in }
            guard case .completed = outcome, let photo = try store.catalog.photos(inLibrary: library.id).first else {
                throw EchecScene.decouverte
            }
            self.photo = photo
        } catch {
            folder.remove(); backups.remove(); store.remove()
            throw error
        }
    }

    func remove() {
        folder.remove(); backups.remove(); store.remove()
    }
}

private enum EchecScene: Error { case decouverte }

private func lecture(_ photo: Photo, libraryID: Int64) -> TechnicalRecord {
    TechnicalRecord(
        assetID: photo.id, libraryID: libraryID, state: .ready,
        laplacianVariance: 1, meanLuminance: 0.4, shadowProportion: 0.1, highlightProportion: 0.1,
        formulaID: TechnicalReading.formulaID, parameterID: TechnicalReading.parameterID,
        storedWidth: 4, storedHeight: 4, sourceWidth: 4, sourceHeight: 4,
        analyzedWidth: 4, analyzedHeight: 4, orientationTag: 1, orientationApplied: false,
        computedAt: Date(), jobID: "essai", inputSize: photo.byteSize,
        inputMTime: photo.modifiedAt.timeIntervalSince1970, relativePath: photo.relativePath,
        errorCode: nil, errorText: nil
    )
}

private func assertMemePhoto(
    _ scene: SceneEcriture, id: Int64, decision: PhotoDecision, collection: Int64, stars: Int?
) async throws {
    let outcome = await LibraryDiscovery(
        catalog: scene.catalog, backupDirectory: scene.backups.root
    ).run(library: scene.library, root: scene.folder.root) { _ in }
    guard case .completed = outcome else { return XCTFail("\(outcome)") }
    let photos = try scene.catalog.photos(inLibrary: scene.library.id)
    XCTAssertEqual(photos.map(\.id), [id])
    XCTAssertEqual(try scene.catalog.decision(forPhoto: id), decision)
    XCTAssertEqual(try scene.catalog.photoIDs(inCollection: collection), [id])
    XCTAssertEqual(try scene.catalog.ratings(inLibrary: scene.library.id)[id]?.value, stars)
    let observer = SystemFileObserver()
    let identity = observer.rootIdentity(of: scene.folder.root)
    let vu = try XCTUnwrap(observer.observe(fileAt: scene.url, root: identity, at: Date()))
    let stocke = try XCTUnwrap(scene.catalog.observation(forPhoto: id))
    XCTAssertEqual(stocke.fileNo, vu.fileNo)
    XCTAssertEqual(stocke.size, vu.size)
}

private func assertPasDeDepart(_ scene: SceneEcriture) throws {
    XCTAssertEqual(try scene.store.rawQuery("SELECT COUNT(*) FROM cull_relocation"), [["0"]])
    XCTAssertEqual(try scene.catalog.photos(inLibrary: scene.library.id).count, 1)
}

private final class Compteur: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var running = 0
    private(set) var peak = 0

    func entrer() {
        lock.lock()
        running += 1
        peak = max(peak, running)
        lock.unlock()
    }

    func sortir() {
        lock.lock()
        running -= 1
        lock.unlock()
    }
}

private func sha(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

/// Journal `restore` tel qu'une version antérieure à 073 le posait : sauvegarde de l'original, octets écrits.
private func journalDeRestauration(
    _ scene: SceneEcriture, id: Int64, original: Data, ecrits: Data, nom: String
) throws {
    try original.write(to: scene.backups.root.appendingPathComponent(nom))
    try scene.catalog.recordFileWrite(
        assetID: id, kind: .pending, failure: nil, stars: 2, requestedClear: false,
        backupName: nom, writtenSHA256: sha(ecrits), contentSHA256: sha(original),
        adoption: nil, imageToken: nil, intent: .restore
    )
}
