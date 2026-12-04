import CullingCore
import CullingMedia
import CullingTestSupport
import CryptoKit
import XCTest

final class FileWriteProtectionTests: XCTestCase {
    func testChangementPendantPreparationNeRemplacePas() throws {
        let banc = try BancFichier()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg(shade: 0.3)
        let url = try banc.poser(avant)
        let etranger = try banc.temporaireEtranger("garder")
        let homonyme = try banc.temporaireHomonyme("aussi")
        let intrus = try KeywordFixtures.jpeg(
            xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.9
        )
        let bilan = try banc.ecrire(url, etoiles: 5, injection: .pendantPreparation(intrus))
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), intrus)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
        XCTAssertEqual(try Data(contentsOf: homonyme), Data("aussi".utf8))
        try banc.assertSeulTemporaires([etranger, homonyme])
    }

    func testChangementPendantRelectureNeRestaurePas() throws {
        let banc = try BancFichier()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg(shade: 0.35)
        let url = try banc.poser(avant)
        let etranger = try banc.temporaireEtranger("garder")
        let intrus = try KeywordFixtures.jpeg(
            xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.15
        )
        let bilan = try banc.ecrire(url, etoiles: 4, injection: .pendantRelecture(intrus))
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), intrus)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
    }

    func testLectureImpossibleNeRestaurePas() throws {
        let banc = try BancFichier()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg(shade: 0.4)
        let url = try banc.poser(avant)
        let bilan = try banc.ecrire(url, etoiles: 3, injection: .lectureImpossible)
        XCTAssertEqual(bilan.etat.failureReason, .unreadable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
    }

    func testEcritureReussieConserveLesTemporairesEtrangers() throws {
        let banc = try BancFichier()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg(shade: 0.45)
        let url = try banc.poser(avant)
        let etranger = try banc.temporaireEtranger("garder")
        let homonyme = try banc.temporaireHomonyme("aussi")
        let bilan = try banc.ecrire(url, etoiles: 4)
        XCTAssertEqual(bilan.etat.kind, .verified)
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
        XCTAssertEqual(try Data(contentsOf: homonyme), Data("aussi".utf8))
        try banc.assertSeulTemporaires([etranger, homonyme])
    }

    func testCoordinationNeBalayePasLeDossier() async throws {
        let original = try KeywordFixtures.jpeg(shade: 0.5)
        let scene = try await SceneReprise(octets: original)
        defer { scene.remove() }
        let etranger = try scene.temporaireEtranger("garder")
        let homonyme = try scene.temporaireHomonyme("aussi")
        let etat = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.store.catalog, assetID: scene.photo.id, url: scene.url,
            valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)),
            backups: scene.sauvegardes.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.dossier.root
        )
        XCTAssertEqual(etat.kind, .verified)
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
        XCTAssertEqual(try Data(contentsOf: homonyme), Data("aussi".utf8))
    }

    func testRepriseNeVerifiePasSurLeSeulCondensat() async throws {
        let original = try KeywordFixtures.jpeg(shade: 0.2)
        let scene = try await SceneReprise(octets: original)
        defer { scene.remove() }
        let autre = try KeywordFixtures.jpeg(
            xmp: XMPFields(extra: "<xmp:Rating>4</xmp:Rating>"), shade: 0.85
        )
        try autre.write(to: scene.url)
        try original.write(to: scene.sauvegardes.url("origine.octets"))
        let journalise = try scene.temporaireJournalise("nous")
        let etranger = try scene.temporaireEtranger("garder")
        let homonyme = try scene.temporaireHomonyme("aussi")
        try scene.store.catalog.recordFileWrite(
            assetID: scene.photo.id, kind: .pending, failure: nil,
            stars: 4, requestedClear: false,
            backupName: "origine.octets", writtenSHA256: sha256(autre),
            contentSHA256: nil, adoption: nil, imageToken: nil
        )
        try scene.store.catalog.noteFileWriteTemporary(
            assetID: scene.photo.id, name: journalise.lastPathComponent
        )
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.store.catalog, libraryID: scene.library.id,
            root: scene.dossier.root, backups: scene.sauvegardes.root,
            observer: SystemFileObserver()
        )
        let record = try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[scene.photo.id]
        XCTAssertEqual(record?.kind, .failed)
        XCTAssertEqual(record?.failureReason, .preservation)
        XCTAssertEqual(try Data(contentsOf: scene.url), original)
        let tokens = try scene.store.rawQuery("SELECT image_token FROM src_file_rating")
        XCTAssertFalse(tokens.flatMap { $0 }.contains("stars:4"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: journalise.path))
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
        XCTAssertEqual(try Data(contentsOf: homonyme), Data("aussi".utf8))
    }

    func testRepriseVerifieeRelitLaNote() async throws {
        let original = try KeywordFixtures.jpeg(shade: 0.55)
        let scene = try await SceneReprise(octets: original)
        defer { scene.remove() }
        let ecrit = RatingFileWrite.ecrire(
            au: scene.url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 4)),
            sauvegardeDans: scene.sauvegardes.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            relecture: RatingFileWrite.relectureApplication
        )
        XCTAssertEqual(ecrit.etat.kind, .verified)
        let octets = try Data(contentsOf: scene.url)
        let sauvegarde = try XCTUnwrap(ecrit.sauvegarde)
        let etranger = try scene.temporaireEtranger("garder")
        try scene.store.catalog.recordFileWrite(
            assetID: scene.photo.id, kind: .pending, failure: nil,
            stars: 4, requestedClear: false,
            backupName: sauvegarde.emplacement.lastPathComponent,
            writtenSHA256: sha256(octets), contentSHA256: nil,
            adoption: nil, imageToken: nil
        )
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.store.catalog, libraryID: scene.library.id,
            root: scene.dossier.root, backups: scene.sauvegardes.root,
            observer: SystemFileObserver()
        )
        let record = try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[scene.photo.id]
        XCTAssertEqual(record?.kind, .verified)
        XCTAssertEqual(try Data(contentsOf: scene.url), octets)
        XCTAssertEqual(
            MetadataReader().readImage(at: scene.url, fileExtension: "jpg").rating, .stars(4)
        )
        XCTAssertEqual(
            try scene.store.rawQuery("SELECT image_token FROM src_file_rating"), [["stars:4"]]
        )
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
    }

    func testRepriseIllisibleNeReecritPasLaSauvegarde() async throws {
        let original = try KeywordFixtures.jpeg(shade: 0.25)
        let scene = try await SceneReprise(octets: original)
        defer { scene.remove() }
        try original.write(to: scene.sauvegardes.url("origine.octets"))
        let journalise = try scene.temporaireJournalise("nous")
        let etranger = try scene.temporaireEtranger("garder")
        try scene.store.catalog.recordFileWrite(
            assetID: scene.photo.id, kind: .pending, failure: nil,
            stars: 4, requestedClear: false,
            backupName: "origine.octets", writtenSHA256: sha256(original),
            contentSHA256: nil, adoption: nil, imageToken: nil
        )
        try scene.store.catalog.noteFileWriteTemporary(
            assetID: scene.photo.id, name: journalise.lastPathComponent
        )
        try FileManager.default.removeItem(at: scene.url)
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.store.catalog, libraryID: scene.library.id,
            root: scene.dossier.root, backups: scene.sauvegardes.root,
            observer: SystemFileObserver()
        )
        let record = try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[scene.photo.id]
        XCTAssertEqual(record?.kind, .failed)
        XCTAssertEqual(record?.failureReason, .unreadable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scene.url.path))
        XCTAssertEqual(try Data(contentsOf: scene.sauvegardes.url("origine.octets")), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: journalise.path))
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
    }
}

private struct BancFichier {
    let photos: TemporaryLibrary
    let sauvegardes: TemporaryLibrary

    init() throws {
        photos = try TemporaryLibrary(prefix: "culling-guard-photo")
        sauvegardes = try TemporaryLibrary(prefix: "culling-guard-backup")
    }

    func remove() {
        photos.remove()
        sauvegardes.remove()
    }

    func poser(_ data: Data) throws -> URL {
        let url = photos.url("photo.jpg")
        try data.write(to: url)
        return url
    }

    func ecrire(_ url: URL, etoiles: Int, injection: InjectionEcriture = .aucune) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: etoiles)),
            sauvegardeDans: sauvegardes.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(url)),
            relecture: RatingFileWrite.relectureApplication, injection: injection
        )
    }

    func temporaireEtranger(_ contenu: String) throws -> URL {
        let url = photos.root.appendingPathComponent(".pas-a-nous.culling-tmp")
        try Data(contenu.utf8).write(to: url)
        return url
    }

    func temporaireHomonyme(_ contenu: String) throws -> URL {
        let url = photos.root.appendingPathComponent(".\(UUID().uuidString).culling-tmp")
        try Data(contenu.utf8).write(to: url)
        return url
    }

    func assertSeulTemporaires(_ attendus: [URL], file: StaticString = #filePath, line: UInt = #line) throws {
        let noms = try FileManager.default.contentsOfDirectory(atPath: photos.root.path)
        let restes = Set(noms.filter { $0.contains("culling-tmp") })
        XCTAssertEqual(restes, Set(attendus.map(\.lastPathComponent)), "\(noms)", file: file, line: line)
    }
}

private struct SceneReprise {
    let dossier: TemporaryLibrary
    let sauvegardes: TemporaryLibrary
    let store: TestCatalog
    let library: Bibliotheque
    let photo: Photo

    var url: URL { dossier.root.appendingPathComponent(photo.relativePath) }

    init(octets: Data) async throws {
        let dossier = try TemporaryLibrary(prefix: "culling-reprise")
        let sauvegardes = try TemporaryLibrary(prefix: "culling-reprise-backup")
        let store = try TestCatalog()
        do {
            try octets.write(to: dossier.url("photo.jpg"))
            let library = try LibraryAccess(catalog: store.catalog).add(folder: dossier.root)
            let outcome = await LibraryDiscovery(
                catalog: store.catalog, backupDirectory: sauvegardes.root
            ).run(library: library, root: dossier.root) { _ in }
            guard case .completed = outcome else { throw EchecPreparation.decouverte }
            guard let photo = try store.catalog.photos(inLibrary: library.id).first else {
                throw EchecPreparation.decouverte
            }
            self.dossier = dossier
            self.sauvegardes = sauvegardes
            self.store = store
            self.library = library
            self.photo = photo
        } catch {
            dossier.remove()
            sauvegardes.remove()
            store.remove()
            throw error
        }
    }

    func remove() {
        dossier.remove()
        sauvegardes.remove()
        store.remove()
    }

    func temporaireEtranger(_ contenu: String) throws -> URL {
        let url = dossier.root.appendingPathComponent(".pas-a-nous.culling-tmp")
        try Data(contenu.utf8).write(to: url)
        return url
    }

    func temporaireHomonyme(_ contenu: String) throws -> URL {
        let url = dossier.root.appendingPathComponent(".\(UUID().uuidString).culling-tmp")
        try Data(contenu.utf8).write(to: url)
        return url
    }

    func temporaireJournalise(_ contenu: String) throws -> URL {
        let nom = ".\(UUID().uuidString).culling-tmp"
        XCTAssertTrue(FileWriteTemporary.isJournalName(nom))
        XCTAssertFalse(FileWriteTemporary.isJournalName(".pas-a-nous.culling-tmp"))
        let url = dossier.root.appendingPathComponent(nom)
        try Data(contenu.utf8).write(to: url)
        return url
    }
}

private enum EchecPreparation: Error {
    case decouverte
}

private func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
