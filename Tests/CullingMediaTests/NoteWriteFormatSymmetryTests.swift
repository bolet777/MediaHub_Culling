import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 069 : chaque sortie de la transaction d'écriture de note, jouée à l'identique sur JPEG, PNG et TIFF.
/// HEIC a ses propres tests (`HEICFileWriteProtectionTests`). Copies temporaires seulement.
final class NoteWriteFormatSymmetryTests: XCTestCase {
    private struct Format {
        let nom: String
        let ext: String
        let fabriquer: (Double) throws -> Data
    }

    private let formats: [Format] = [
        Format(nom: "JPEG", ext: "jpg") { try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Atelier"]), shade: $0) },
        Format(nom: "PNG", ext: "png") {
            try KeywordFixtures.image(type: "public.png", xmp: XMPFields(dcSubject: ["Atelier"]), shade: $0)
        },
        Format(nom: "TIFF", ext: "tif") {
            try KeywordFixtures.image(type: "public.tiff", xmp: XMPFields(dcSubject: ["Atelier"]), shade: $0)
        },
    ]

    func testASuccessfulWriteIsVerifiedAndRestorable() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let bilan = try banc.ecrire(url, etoiles: 3)
                XCTAssertEqual(bilan.etat.kind, .verified, "\(format.nom) \(bilan.constats)")
                XCTAssertEqual(bilan.preuve?.acceptee, true, format.nom)
                let sauvegarde = try XCTUnwrap(bilan.sauvegarde, format.nom)
                XCTAssertTrue(sauvegarde.restaurable, format.nom)
                XCTAssertFalse(sauvegarde.emplacement.path.hasPrefix(banc.photos.root.path), format.nom)
                XCTAssertEqual(try Data(contentsOf: sauvegarde.emplacement), avant, format.nom)
                XCTAssertEqual(RatingFileWrite.relectureApplication(url), .stars(3), format.nom)
                try banc.assertAucunTemporaire(format.nom)
            }
        }
    }

    func testAStaleFingerprintIsRefusedWithoutBackup() throws {
        for format in formats {
            try scene(format) { banc, url, _ in
                let empreinte = try XCTUnwrap(RatingFileWrite.observer(url))
                let intrus = try format.fabriquer(0.9)
                try intrus.write(to: url)
                let bilan = try banc.ecrire(url, etoiles: 3, empreinte: empreinte)
                XCTAssertEqual(bilan.etat.failureReason, .externalChange, format.nom)
                XCTAssertNil(bilan.sauvegarde, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), intrus, format.nom)
                XCTAssertTrue(try banc.sauvegardesPosees().isEmpty, format.nom)
            }
        }
    }

    func testABackupFolderBesideThePhotoIsRefusedBeforeAnyWrite() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let voisin = banc.photos.root.appendingPathComponent("sauvegardes", isDirectory: true)
                let bilan = try banc.ecrire(url, etoiles: 3, dossier: voisin)
                XCTAssertEqual(bilan.etat.failureReason, .access, format.nom)
                XCTAssertNil(bilan.sauvegarde, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), avant, format.nom)
                XCTAssertFalse(FileManager.default.fileExists(atPath: voisin.path), format.nom)
            }
        }
    }

    func testAFailingJournalRemovesTheBackupAndLeavesTheFile() throws {
        struct JournalEchoue: Error {}
        for format in formats {
            try scene(format) { banc, url, avant in
                let bilan = try banc.ecrire(url, etoiles: 3, journal: { _, _ in throw JournalEchoue() })
                XCTAssertEqual(bilan.etat.failureReason, .access, format.nom)
                XCTAssertNil(bilan.sauvegarde, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), avant, format.nom)
                XCTAssertTrue(try banc.sauvegardesPosees().isEmpty, format.nom)
            }
        }
    }

    func testAChangeDuringPreparationIsNotOverwritten() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let intrus = try format.fabriquer(0.9)
                let bilan = try banc.ecrire(url, etoiles: 3, injection: .pendantPreparation(intrus))
                XCTAssertEqual(bilan.etat.failureReason, .externalChange, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), intrus, format.nom)
                XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant, format.nom)
                try banc.assertAucunTemporaire(format.nom)
            }
        }
    }

    func testAnInterruptionBeforeReplacementLeavesTheFile() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let bilan = try banc.ecrire(url, etoiles: 3, injection: .avantRemplacement)
                XCTAssertEqual(bilan.etat.failureReason, .interrupted, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), avant, format.nom)
                let sauvegarde = try XCTUnwrap(bilan.sauvegarde, format.nom)
                XCTAssertFalse(sauvegarde.restaurable, format.nom)
                XCTAssertEqual(try Data(contentsOf: sauvegarde.emplacement), avant, format.nom)
            }
        }
    }

    func testAnInterruptionAfterReplacementRestoresOurBytes() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let bilan = try banc.ecrire(url, etoiles: 3, injection: .apresRemplacement)
                XCTAssertEqual(bilan.etat.failureReason, .interrupted, format.nom)
                XCTAssertEqual(bilan.sauvegarde?.restaurable, false, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), avant, format.nom)
                try banc.assertAucunTemporaire(format.nom)
            }
        }
    }

    func testAnExternalReplacementAfterTheWriteIsKept() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let intrus = try format.fabriquer(0.9)
                let bilan = try banc.ecrire(url, etoiles: 3, injection: .remplacementExterne(intrus))
                XCTAssertEqual(bilan.etat.failureReason, .externalChange, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), intrus, format.nom)
                XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant, format.nom)
            }
        }
    }

    func testAChangeDuringReadbackIsNotRestored() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let intrus = try format.fabriquer(0.9)
                let bilan = try banc.ecrire(url, etoiles: 3, injection: .pendantRelecture(intrus))
                XCTAssertEqual(bilan.etat.failureReason, .externalChange, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), intrus, format.nom)
                XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant, format.nom)
            }
        }
    }

    func testAFileGoneBeforeReadbackIsNotRewritten() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let bilan = try banc.ecrire(url, etoiles: 3, injection: .lectureImpossible)
                XCTAssertEqual(bilan.etat.failureReason, .unreadable, format.nom)
                XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), format.nom)
                XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), avant, format.nom)
            }
        }
    }

    func testRestoreGivesBackTheOriginalOnlyWhileTheWrittenBytesArePresent() throws {
        for format in formats {
            try scene(format) { banc, url, avant in
                let bilan = try banc.ecrire(url, etoiles: 4)
                XCTAssertEqual(bilan.etat.kind, .verified, format.nom)
                let sauvegarde = try XCTUnwrap(bilan.sauvegarde, format.nom)
                let ecrit = try Data(contentsOf: url)

                let intrus = try format.fabriquer(0.9)
                try intrus.write(to: url)
                let refus = RatingFileWrite.restaurer(au: url, sauvegarde: sauvegarde, octetsAttendus: ecrit)
                XCTAssertEqual(refus.failureReason, .externalChange, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), intrus, format.nom)

                try ecrit.write(to: url)
                var nonRestaurable = sauvegarde
                nonRestaurable.restaurable = false
                let bloque = RatingFileWrite.restaurer(au: url, sauvegarde: nonRestaurable, octetsAttendus: ecrit)
                XCTAssertEqual(bloque.failureReason, .externalChange, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), ecrit, format.nom)

                let remis = RatingFileWrite.restaurer(au: url, sauvegarde: sauvegarde, octetsAttendus: ecrit)
                XCTAssertEqual(remis.kind, .local, format.nom)
                XCTAssertEqual(try Data(contentsOf: url), avant, format.nom)
                try banc.assertAucunTemporaire(format.nom)
            }
        }
    }

    private func scene(_ format: Format, _ corps: (Banc, URL, Data) throws -> Void) throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try format.fabriquer(0.4)
        let url = banc.photos.url("photo.\(format.ext)")
        try avant.write(to: url)
        try corps(banc, url, avant)
    }
}

private struct Banc {
    let photos: TemporaryLibrary
    let sauvegardes: TemporaryLibrary

    init() throws {
        photos = try TemporaryLibrary(prefix: "culling-symetrie-photo")
        sauvegardes = try TemporaryLibrary(prefix: "culling-symetrie-backup")
    }

    func remove() {
        photos.remove()
        sauvegardes.remove()
    }

    func ecrire(
        _ url: URL, etoiles: Int, empreinte: EmpreinteFichier? = nil, dossier: URL? = nil,
        journal: ((URL, Data) throws -> Void)? = nil, injection: InjectionEcriture = .aucune
    ) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: etoiles)),
            sauvegardeDans: dossier ?? sauvegardes.root,
            empreinte: try empreinte ?? XCTUnwrap(RatingFileWrite.observer(url)),
            relecture: RatingFileWrite.relectureApplication,
            journal: journal, injection: injection
        )
    }

    func sauvegardesPosees() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: sauvegardes.root.path).filter { $0.hasSuffix(".octets") }
    }

    func assertAucunTemporaire(_ contexte: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let noms = try FileManager.default.contentsOfDirectory(atPath: photos.root.path)
        XCTAssertTrue(noms.allSatisfy { !$0.contains("culling-tmp") }, "\(contexte) \(noms)", file: file, line: line)
    }
}
