import CullingCore
@testable import CullingMedia
import CullingTestSupport
import CryptoKit
import XCTest

/// Tranche 023 : le HEIC passe par les protections de la 022 (empreinte, sauvegarde hors dossier, journal,
/// remplacement atomique, relectures, restauration automatique, reprise, restauration demandée).
/// Spécimens : HEIC décodables de l'encodeur du système avec carte de gain, et conteneurs fabriqués pour les refus.
/// Aucun fichier réel. Aucun original. Tout est dans des dossiers temporaires.
final class HEICFileWriteProtectionTests: XCTestCase {
    private func gainHEIC(_ shade: Double = 0.4, xmp: Bool = false) throws -> Data {
        do { return try HEICWriteFixtures.heic(shade: shade, xmp: xmp, gainMap: true) }
        catch { throw XCTSkip("encodeur HEIC avec carte de gain indisponible") }
    }

    // MARK: Préservation

    func testWriteReplaceAndEraseKeepEverythingButTheNote() throws {
        for xmp in [false, true] {
            let banc = try Banc()
            defer { banc.remove() }
            let original = try gainHEIC(xmp: xmp)
            let url = try banc.poser(original)
            let pixels = try XCTUnwrap(HEICWriteFixtures.pixels(original))
            let gain = try XCTUnwrap(HEICWriteFixtures.gainMapBytes(original))
            XCTAssertFalse(gain.isEmpty)
            var courant = original
            for etoiles: Int? in [4, 2, nil, 5] {
                let bilan = try banc.ecrire(url, etoiles: etoiles)
                XCTAssertEqual(bilan.etat.kind, .verified, "xmp \(xmp) \(String(describing: etoiles))")
                XCTAssertEqual(bilan.preuve, PreuveFormat(format: .heic, acceptee: true))
                XCTAssertEqual(bilan.constats, ConstatPreservation(note: .identique, pixels: .identique, contenuCompresse: .identique, imagesAuxiliaires: .identique, metadonneesEtrangeres: .identique))
                let apres = try Data(contentsOf: url)
                XCTAssertEqual(HEICWriteFixtures.pixels(apres), pixels)
                XCTAssertEqual(HEICWriteFixtures.gainMapBytes(apres), gain)
                XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "heic").rating, etoiles.map { .stars($0) } ?? .absent)
                XCTAssertEqual(try XCTUnwrap(bilan.sauvegarde).restaurable, true)
                XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), courant)
                courant = apres
            }
            // L'effacement final puis la restauration depuis la sauvegarde rendent les octets d'avant la dernière écriture.
        }
    }

    func testTheBackupIsOutsideThePhotoFolderAndNothingIsLeftBeside() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let url = try banc.poser(try gainHEIC())
        let etranger = try banc.temporaireEtranger("garder")
        let bilan = try banc.ecrire(url, etoiles: 3)
        XCTAssertEqual(bilan.etat.kind, .verified)
        XCTAssertFalse(try XCTUnwrap(bilan.sauvegarde).emplacement.path.hasPrefix(banc.photos.root.path))
        try banc.assertSeulTemporaires([etranger])
        let noms = try FileManager.default.contentsOfDirectory(atPath: banc.photos.root.path)
        XCTAssertEqual(Set(noms.filter { !$0.contains("culling-tmp") }), ["photo.heic"])
    }

    // MARK: Refus explicites

    func testAnUnderstoodlessStructureIsRefusedBeforeAnyWrite() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let bon = try gainHEIC()
        let refuses: [(String, Data)] = [
            ("sans iref (HEIC simple)", try HEICWriteFixtures.heic(gainMap: false)),
            ("tronqué", bon.prefix(bon.count / 2)),
            ("marque inconnue", { var d = bon; d.replaceSubrange(8..<12, with: Data("avif".utf8)); return d }()),
            ("pas un conteneur", Data(repeating: 0x41, count: 400)),
        ]
        for (nom, data) in refuses {
            let url = try banc.poser(data)
            let bilan = try banc.ecrire(url, etoiles: 3)
            let attendu: EcritureFailure = nom == "pas un conteneur" ? .formatRefused : .structure
            XCTAssertEqual(bilan.etat.failureReason, attendu, nom)
            XCTAssertEqual(try Data(contentsOf: url), data, nom)
            XCTAssertNil(bilan.sauvegarde, nom)
        }
    }

    func testAnExifValueThatIsNotInlineIsRefusedBeforeAnyWrite() throws {
        let banc = try Banc()
        defer { banc.remove() }
        var data = HEICGainMapFamilyTests.build(HEICGainMapFamilyTests.Spec(exif: .rating(3)))
        let inline = Data([0x47, 0x46, 0x00, 0x03])
        let typeAt = try XCTUnwrap(data.range(of: inline))
        data.replaceSubrange(typeAt, with: Data([0x47, 0x46, 0x00, 0x02]))
        let url = try banc.poser(data)
        let bilan = try banc.ecrire(url, etoiles: 4)
        XCTAssertEqual(bilan.etat.failureReason, .structure)
        XCTAssertEqual(bilan.diagnostic, HEICNoteRefusal.Code.exifNote.localizationKey)
        XCTAssertEqual(
            HEICNoteRefusalFrench.message(forLocalizationKey: bilan.diagnostic ?? ""),
            "La note Exif n'est pas une valeur modifiable sur place. Rien n'a été écrit."
        )
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertNil(bilan.sauvegarde)
    }

    func testTwoPrimaryXMPPacketsStaySeparateAndAnUndecodableFileIsRestored() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let data = HEICGainMapFamilyTests.build(HEICGainMapFamilyTests.Spec(secondMainXMP: true))
        let output = try HEICNoteWriter.apply(data, stars: 2)
        XCTAssertEqual(HEICNoteWriter.verify(before: data, output: output, stars: 2), [])
        let before = try HEICContainer.parse(data)
        let after = try HEICContainer.parse(Data(output.data))
        XCTAssertEqual(before.items.count, after.items.count)
        XCTAssertEqual(before.references.count, after.references.count)
        let url = try banc.poser(data)
        XCTAssertEqual(try banc.ecrire(url, etoiles: 2).etat.failureReason, .preservation)
        XCTAssertEqual(try Data(contentsOf: url), data)
    }

    func testAnUnreadableAfterImageIsNotVerified() throws {
        // Un conteneur admis dont les images ne se décodent pas : la préservation ne peut pas être vérifiée,
        // le fichier est remis dans son état d'avant et l'échec dit « vérification ».
        let banc = try Banc()
        defer { banc.remove() }
        let data = HEICGainMapFamilyTests.build(HEICGainMapFamilyTests.Spec())
        let url = try banc.poser(data)
        let bilan = try banc.ecrire(url, etoiles: 3)
        XCTAssertEqual(bilan.etat.failureReason, .preservation)
        XCTAssertEqual(try Data(contentsOf: url), data, "remis dans l'état d'avant")
    }

    // MARK: Conflit

    func testChangeDuringPreparationDoesNotReplace() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try gainHEIC(0.3)
        let url = try banc.poser(avant)
        let etranger = try banc.temporaireEtranger("garder")
        let intrus = try gainHEIC(0.9, xmp: true)
        let bilan = try banc.ecrire(url, etoiles: 5, injection: .pendantPreparation(intrus))
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), intrus)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
        XCTAssertEqual(try Data(contentsOf: etranger), Data("garder".utf8))
        try banc.assertSeulTemporaires([etranger])
    }

    func testChangeDuringReadbackIsNotRestored() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try gainHEIC(0.35)
        let url = try banc.poser(avant)
        let intrus = try gainHEIC(0.15, xmp: true)
        let bilan = try banc.ecrire(url, etoiles: 4, injection: .pendantRelecture(intrus))
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), intrus)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
    }

    func testAnExternalReplacementAfterTheWriteIsKept() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try gainHEIC(0.2)
        let url = try banc.poser(avant)
        let intrus = try gainHEIC(0.8)
        let bilan = try banc.ecrire(url, etoiles: 2, injection: .remplacementExterne(intrus))
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), intrus)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
    }

    func testUnreadableAfterWriteDoesNotRewriteTheBackup() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try gainHEIC()
        let url = try banc.poser(avant)
        let bilan = try banc.ecrire(url, etoiles: 3, injection: .lectureImpossible)
        XCTAssertEqual(bilan.etat.failureReason, .unreadable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
    }

    func testAFileChangedSinceTheFingerprintIsRefused() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let url = try banc.poser(try gainHEIC(0.4))
        let empreinte = try XCTUnwrap(RatingFileWrite.observer(url))
        let autre = try gainHEIC(0.6, xmp: true)
        try autre.write(to: url)
        let bilan = RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)), sauvegardeDans: banc.sauvegardes.root,
            empreinte: empreinte, relecture: RatingFileWrite.relectureApplication
        )
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), autre)
    }

    // MARK: Interruption

    func testInterruptedBeforeReplacementLeavesTheFileAndKeepsTheBackup() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try gainHEIC()
        let url = try banc.poser(avant)
        let bilan = try banc.ecrire(url, etoiles: 3, injection: .avantRemplacement)
        XCTAssertEqual(bilan.etat.failureReason, .interrupted)
        XCTAssertEqual(try Data(contentsOf: url), avant)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant)
    }

    func testInterruptedAfterReplacementRestoresOnlyIfTheBytesAreOurs() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try gainHEIC()
        let url = try banc.poser(avant)
        let bilan = try banc.ecrire(url, etoiles: 3, injection: .apresRemplacement)
        XCTAssertEqual(bilan.etat.failureReason, .interrupted)
        XCTAssertEqual(try Data(contentsOf: url), avant, "octets d'avant remis")
    }

    // MARK: Reprise

    func testResumeVerifiesAnInterruptedHEICWriteFromTheFileBytes() async throws {
        let scene = try await Scene(octets: try gainHEIC())
        defer { scene.remove() }
        let ecrit = RatingFileWrite.ecrire(
            au: scene.url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 4)), sauvegardeDans: scene.sauvegardes.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)), relecture: RatingFileWrite.relectureApplication
        )
        XCTAssertEqual(ecrit.etat.kind, .verified)
        let octets = try Data(contentsOf: scene.url)
        let sauvegarde = try XCTUnwrap(ecrit.sauvegarde)
        try scene.store.catalog.recordFileWrite(
            assetID: scene.photo.id, kind: .pending, failure: nil, stars: 4, requestedClear: false,
            backupName: sauvegarde.emplacement.lastPathComponent, writtenSHA256: sha256(octets),
            contentSHA256: nil, adoption: nil, imageToken: nil
        )
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.store.catalog, libraryID: scene.library.id, root: scene.dossier.root,
            backups: scene.sauvegardes.root, observer: SystemFileObserver()
        )
        XCTAssertEqual(try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[scene.photo.id]?.kind, .verified)
        XCTAssertEqual(try Data(contentsOf: scene.url), octets)
        XCTAssertEqual(MetadataReader().readImage(at: scene.url, fileExtension: "heic").rating, .stars(4))
        XCTAssertEqual(try scene.store.rawQuery("SELECT image_token FROM src_file_rating"), [["stars:4"]])
    }

    func testResumeDoesNotVerifyTheNoteOnTheMereDigestOfAnotherFile() async throws {
        let original = try gainHEIC(0.2)
        let scene = try await Scene(octets: original)
        defer { scene.remove() }
        let autre = try gainHEIC(0.85, xmp: true)
        try autre.write(to: scene.url)
        try original.write(to: scene.sauvegardes.url("origine.octets"))
        try scene.store.catalog.recordFileWrite(
            assetID: scene.photo.id, kind: .pending, failure: nil, stars: 4, requestedClear: false,
            backupName: "origine.octets", writtenSHA256: sha256(autre), contentSHA256: nil, adoption: nil, imageToken: nil
        )
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.store.catalog, libraryID: scene.library.id, root: scene.dossier.root,
            backups: scene.sauvegardes.root, observer: SystemFileObserver()
        )
        let record = try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[scene.photo.id]
        XCTAssertEqual(record?.kind, .failed)
        XCTAssertEqual(record?.failureReason, .preservation)
        XCTAssertEqual(try Data(contentsOf: scene.url), original, "comme pour un JPEG : les octets journalisés sont les nôtres, la sauvegarde est remise")
        XCTAssertFalse(try scene.store.rawQuery("SELECT image_token FROM src_file_rating").flatMap { $0 }.contains("stars:4"))
    }

    // MARK: Restauration

    func testRestoreGivesBackTheExactOriginalBytes() async throws {
        let original = try gainHEIC()
        let scene = try await Scene(octets: original)
        defer { scene.remove() }
        let id = scene.photo.id
        try scene.store.catalog.setDecision(.keep, forPhoto: id)
        let etat = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.store.catalog, assetID: id, url: scene.url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)),
            backups: scene.sauvegardes.root, empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.dossier.root
        )
        XCTAssertEqual(etat.kind, .verified)
        XCTAssertNotEqual(try Data(contentsOf: scene.url), original)
        let rendu = try FileWriteCoordination.restaurerUnePhoto(
            catalog: scene.store.catalog, assetID: id, url: scene.url, backups: scene.sauvegardes.root,
            observer: SystemFileObserver(), root: scene.dossier.root
        )
        XCTAssertEqual(rendu.kind, .local)
        XCTAssertEqual(try Data(contentsOf: scene.url), original)
        XCTAssertEqual(try scene.store.catalog.decision(forPhoto: id), .keep)
    }

    func testRestoreKeepsAnExternalChange() async throws {
        let scene = try await Scene(octets: try gainHEIC())
        defer { scene.remove() }
        let id = scene.photo.id
        _ = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.store.catalog, assetID: id, url: scene.url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)),
            backups: scene.sauvegardes.root, empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.dossier.root
        )
        let autre = try gainHEIC(0.9, xmp: true)
        try autre.write(to: scene.url)
        let rendu = try FileWriteCoordination.restaurerUnePhoto(
            catalog: scene.store.catalog, assetID: id, url: scene.url, backups: scene.sauvegardes.root,
            observer: SystemFileObserver(), root: scene.dossier.root
        )
        XCTAssertEqual(rendu.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: scene.url), autre)
    }

    func testInterruptedRestoreResumesOnTheSameHEIC() async throws {
        let original = try gainHEIC()
        let scene = try await Scene(octets: original)
        defer { scene.remove() }
        let id = scene.photo.id
        _ = try FileWriteCoordination.ecrireUnePhoto(
            catalog: scene.store.catalog, assetID: id, url: scene.url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 2)),
            backups: scene.sauvegardes.root, empreinte: try XCTUnwrap(RatingFileWrite.observer(scene.url)),
            observer: SystemFileObserver(), root: scene.dossier.root
        )
        let ecrits = try Data(contentsOf: scene.url)
        let coupe = try FileWriteCoordination.restaurerUnePhoto(
            catalog: scene.store.catalog, assetID: id, url: scene.url, backups: scene.sauvegardes.root,
            observer: SystemFileObserver(), root: scene.dossier.root, injection: .apresRemplacement
        )
        XCTAssertEqual(coupe.failureReason, .interrupted)
        XCTAssertNotEqual(try Data(contentsOf: scene.url), ecrits)
        XCTAssertEqual(try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[id]?.intent, .restore)
        _ = try FileWriteCoordination.reprendre(
            catalog: scene.store.catalog, libraryID: scene.library.id, root: scene.dossier.root,
            backups: scene.sauvegardes.root, observer: SystemFileObserver()
        )
        XCTAssertEqual(try Data(contentsOf: scene.url), original)
        XCTAssertEqual(try scene.store.catalog.fileWrites(inLibrary: scene.library.id)[id]?.kind, .local)
    }

    // MARK: Filtre d'extension

    func testTheExtensionFilterAcceptsJPEGHEICPNGandTIFF() {
        for ext in ["jpg", "JPEG", "heic", "HEIC", "heif", "png", "tif", "tiff"] {
            XCTAssertTrue(RatingFileWrite.extensionEcrivable(ext), ext)
        }
        for ext in ["gif", "webp", "dng", "cr2", "nef", ""] { XCTAssertFalse(RatingFileWrite.extensionEcrivable(ext), ext) }
    }

    func testAHEICNamedAsJPEGIsStillWrittenAsAHEICOrRefused() throws {
        let banc = try Banc(nom: "photo.jpg")
        defer { banc.remove() }
        let url = try banc.poser(try gainHEIC())
        let bilan = try banc.ecrire(url, etoiles: 3)
        XCTAssertEqual(bilan.preuve?.format, .heic)
        XCTAssertEqual(bilan.etat.kind, .verified)
    }
}

private struct Banc {
    let photos: TemporaryLibrary
    let sauvegardes: TemporaryLibrary
    let nom: String

    init(nom: String = "photo.heic") throws {
        photos = try TemporaryLibrary(prefix: "culling-heic-photo")
        sauvegardes = try TemporaryLibrary(prefix: "culling-heic-backup")
        self.nom = nom
    }

    func remove() { photos.remove(); sauvegardes.remove() }

    func poser(_ data: Data) throws -> URL {
        let url = photos.url(nom)
        try data.write(to: url)
        return url
    }

    func ecrire(_ url: URL, etoiles: Int?, injection: InjectionEcriture = .aucune) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: etoiles)), sauvegardeDans: sauvegardes.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(url)), relecture: RatingFileWrite.relectureApplication,
            injection: injection
        )
    }

    func temporaireEtranger(_ contenu: String) throws -> URL {
        let url = photos.root.appendingPathComponent(".pas-a-nous.culling-tmp")
        try Data(contenu.utf8).write(to: url)
        return url
    }

    func assertSeulTemporaires(_ attendus: [URL], file: StaticString = #filePath, line: UInt = #line) throws {
        let noms = try FileManager.default.contentsOfDirectory(atPath: photos.root.path)
        XCTAssertEqual(Set(noms.filter { $0.contains("culling-tmp") }), Set(attendus.map(\.lastPathComponent)), "\(noms)", file: file, line: line)
    }
}

private struct Scene {
    let dossier: TemporaryLibrary
    let sauvegardes: TemporaryLibrary
    let store: TestCatalog
    let library: Bibliotheque
    let photo: Photo
    var url: URL { dossier.root.appendingPathComponent(photo.relativePath) }

    init(octets: Data) async throws {
        let dossier = try TemporaryLibrary(prefix: "culling-heic-reprise")
        let sauvegardes = try TemporaryLibrary(prefix: "culling-heic-reprise-backup")
        let store = try TestCatalog()
        do {
            try octets.write(to: dossier.url("photo.heic"))
            let library = try LibraryAccess(catalog: store.catalog).add(folder: dossier.root)
            let outcome = await LibraryDiscovery(catalog: store.catalog, backupDirectory: sauvegardes.root)
                .run(library: library, root: dossier.root) { _ in }
            guard case .completed = outcome, let photo = try store.catalog.photos(inLibrary: library.id).first else { throw Echec.decouverte }
            self.dossier = dossier; self.sauvegardes = sauvegardes; self.store = store; self.library = library; self.photo = photo
        } catch {
            dossier.remove(); sauvegardes.remove(); store.remove()
            throw error
        }
    }

    func remove() { dossier.remove(); sauvegardes.remove(); store.remove() }
    private enum Echec: Error { case decouverte }
}

private func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
