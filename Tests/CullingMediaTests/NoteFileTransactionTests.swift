import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 069 : la transaction appelée directement, sur des octets qui ne sont pas une image.
/// Elle ne connaît aucun format : le constat est fourni par le test.
final class NoteFileTransactionTests: XCTestCase {
    private let original = Data("octets d'origine".utf8)
    private let nouveau = Data("octets préparés, plus longs".utf8)

    func testASuccessfulTransactionKeepsARestorableBackupAndCallsTheCheckOnce() throws {
        let banc = try Banc(original)
        defer { banc.remove() }
        var vus: [Data] = []
        let bilan = banc.executer(nouveau) { ecrit in
            vus.append(ecrit)
            return .toutIdentique
        }
        XCTAssertEqual(bilan.etat.kind, .verified)
        XCTAssertEqual(vus, [nouveau])
        XCTAssertEqual(try Data(contentsOf: banc.url), nouveau)
        let sauvegarde = try XCTUnwrap(bilan.sauvegarde)
        XCTAssertTrue(sauvegarde.restaurable)
        XCTAssertEqual(try Data(contentsOf: sauvegarde.emplacement), original)
        try banc.assertAucunTemporaire()
    }

    func testANegativeCheckRestoresTheOriginal() throws {
        let banc = try Banc(original)
        defer { banc.remove() }
        let bilan = banc.executer(nouveau) { _ in .pixelsModifies }
        XCTAssertEqual(bilan.etat.failureReason, .preservation)
        XCTAssertEqual(bilan.constats, .pixelsModifies)
        XCTAssertEqual(bilan.sauvegarde?.restaurable, false)
        XCTAssertEqual(try Data(contentsOf: banc.url), original)
        try banc.assertAucunTemporaire()
    }

    func testAChangeBeforeReplacementSkipsTheCheck() throws {
        let banc = try Banc(original)
        defer { banc.remove() }
        let intrus = Data("modifié ailleurs".utf8)
        var appels = 0
        let bilan = banc.executer(nouveau, injection: .pendantPreparation(intrus)) { _ in
            appels += 1
            return .toutIdentique
        }
        XCTAssertEqual(bilan.etat.failureReason, .externalChange)
        XCTAssertEqual(appels, 0)
        XCTAssertEqual(try Data(contentsOf: banc.url), intrus)
    }

    func testAnUnusableBackupFolderRefusesBeforeAnyWrite() throws {
        let banc = try Banc(original)
        defer { banc.remove() }
        let fichier = banc.sauvegardes.root.appendingPathComponent("pas-un-dossier")
        try Data("x".utf8).write(to: fichier)
        let bilan = banc.executer(nouveau, dossier: fichier.appendingPathComponent("sous")) { _ in .toutIdentique }
        XCTAssertEqual(bilan.etat.failureReason, .access)
        XCTAssertNil(bilan.sauvegarde)
        XCTAssertEqual(try Data(contentsOf: banc.url), original)
    }

    func testAFailedReplacementKeepsTheFileAndLeavesNoTemporary() throws {
        struct Refus: Error {}
        let banc = try Banc(original)
        defer { banc.remove() }
        var temporaire: URL?
        let bilan = banc.executer(nouveau, noterTemporaire: { url in
            temporaire = url
            throw Refus()
        }) { _ in .toutIdentique }
        XCTAssertEqual(bilan.etat.kind, .failed)
        XCTAssertNotNil(bilan.diagnostic)
        XCTAssertEqual(temporaire?.deletingLastPathComponent().standardizedFileURL, banc.url.deletingLastPathComponent().standardizedFileURL)
        XCTAssertEqual(try Data(contentsOf: banc.url), original)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(bilan.sauvegarde).emplacement), original)
        try banc.assertAucunTemporaire()
    }

    func testTheJournalReceivesTheBackupAndThePreparedBytesBeforeReplacement() throws {
        let banc = try Banc(original)
        defer { banc.remove() }
        var journalise: (URL, Data, Data)?
        let bilan = banc.executer(nouveau, journal: { sauvegarde, octets in
            journalise = (sauvegarde, octets, try Data(contentsOf: banc.url))
        }) { _ in .toutIdentique }
        XCTAssertEqual(bilan.etat.kind, .verified)
        let entree = try XCTUnwrap(journalise)
        XCTAssertEqual(entree.0, bilan.sauvegarde?.emplacement)
        XCTAssertEqual(entree.1, nouveau)
        XCTAssertEqual(entree.2, original, "le journal est écrit avant le remplacement")
    }

    func testRestoreOnlyPutsBackWhileTheWrittenBytesArePresent() throws {
        let banc = try Banc(original)
        defer { banc.remove() }
        let bilan = banc.executer(nouveau) { _ in .toutIdentique }
        let sauvegarde = try XCTUnwrap(bilan.sauvegarde)
        try Data("autre".utf8).write(to: banc.url)
        XCTAssertEqual(
            NoteFileTransaction.restaurer(au: banc.url, sauvegarde: sauvegarde, octetsAttendus: nouveau, noterTemporaire: nil)
                .failureReason,
            .externalChange
        )
        XCTAssertEqual(try Data(contentsOf: banc.url), Data("autre".utf8))
        try nouveau.write(to: banc.url)
        XCTAssertEqual(
            NoteFileTransaction.restaurer(au: banc.url, sauvegarde: sauvegarde, octetsAttendus: nouveau, noterTemporaire: nil).kind,
            .local
        )
        XCTAssertEqual(try Data(contentsOf: banc.url), original)
    }

    func testABackupFolderInsideThePhotoFolderIsRejected() {
        let photo = URL(fileURLWithPath: "/tmp/bibliotheque/2026/photo.jpg")
        XCTAssertFalse(NoteFileTransaction.sauvegardeHorsPhoto(URL(fileURLWithPath: "/tmp/bibliotheque/2026"), photo: photo))
        XCTAssertFalse(NoteFileTransaction.sauvegardeHorsPhoto(URL(fileURLWithPath: "/tmp/bibliotheque/2026/b"), photo: photo))
        XCTAssertTrue(NoteFileTransaction.sauvegardeHorsPhoto(URL(fileURLWithPath: "/tmp/sauvegardes"), photo: photo))
        XCTAssertTrue(NoteFileTransaction.sauvegardeHorsPhoto(URL(fileURLWithPath: "/tmp/bibliotheque/2026-b"), photo: photo))
    }
}

private extension ConstatPreservation {
    static let toutIdentique = ConstatPreservation(
        note: .identique, pixels: .identique, contenuCompresse: .identique,
        imagesAuxiliaires: .identique, metadonneesEtrangeres: .identique
    )
    static let pixelsModifies = ConstatPreservation(
        note: .identique, pixels: .modifie, contenuCompresse: .identique,
        imagesAuxiliaires: .identique, metadonneesEtrangeres: .identique
    )
}

private struct Banc {
    let photos: TemporaryLibrary
    let sauvegardes: TemporaryLibrary
    let url: URL
    let original: Data

    init(_ original: Data) throws {
        photos = try TemporaryLibrary(prefix: "culling-transaction-photo")
        sauvegardes = try TemporaryLibrary(prefix: "culling-transaction-backup")
        url = photos.url("fichier.bin")
        self.original = original
        try original.write(to: url)
    }

    func remove() {
        photos.remove()
        sauvegardes.remove()
    }

    func executer(
        _ nouveau: Data, dossier: URL? = nil,
        journal: ((URL, Data) throws -> Void)? = nil,
        noterTemporaire: ((URL) throws -> Void)? = nil,
        injection: InjectionEcriture = .aucune,
        constater: (Data) -> ConstatPreservation
    ) -> BilanEcriture {
        NoteFileTransaction.executer(
            au: url, original: original, nouveau: nouveau, format: .jpeg,
            sauvegardeDans: dossier ?? sauvegardes.root,
            journal: journal, noterTemporaire: noterTemporaire, injection: injection,
            constater: constater
        )
    }

    func assertAucunTemporaire(file: StaticString = #filePath, line: UInt = #line) throws {
        let noms = try FileManager.default.contentsOfDirectory(atPath: photos.root.path)
        XCTAssertTrue(noms.allSatisfy { !$0.contains("culling-tmp") }, "\(noms)", file: file, line: line)
    }
}
