@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 073 : constat sans décodage des pixels. Les pixels sont identiques seulement si tout ce qui
/// les porte est identique octet par octet ; un écart dans le scan ou les segments hors note refuse.
final class NotePreservationCheckTests: XCTestCase {
    private let trois = ValeurEcrite(etoiles: 3)!

    private func written() throws -> (avant: Data, apres: Data) {
        let avant = try KeywordFixtures.jpeg(shade: 0.4)
        return (avant, try JPEGNoteCodec.preparer(avant, valeur: trois))
    }

    func testANoteOnlyWriteIsIdenticalEverywhere() throws {
        let (avant, apres) = try written()
        let constat = NotePreservationCheck.constater(avant: avant, apres: apres, attendu: trois, relecture: .stars(3))
        XCTAssertEqual(constat, ConstatPreservation(
            note: .identique, pixels: .identique, contenuCompresse: .identique,
            imagesAuxiliaires: .identique, metadonneesEtrangeres: .identique
        ))
        XCTAssertTrue(constat.autorisentVerification)
    }

    func testAChangedScanByteIsRefusedAndPixelsFollow() throws {
        let (avant, apres) = try written()
        var abime = apres
        let scan = try XCTUnwrap(segmentsJPEG(apres).lastIndex { $0.brut.count > 1 && $0.brut[1] == 0xDA })
        let debut = try segmentsJPEG(apres)[..<scan].reduce(0) { $0 + $1.brut.count }
        let cible = try debut + segmentsJPEG(apres)[scan].brut.count - 4
        abime[cible] = abime[cible] == 0x11 ? 0x12 : 0x11
        let constat = NotePreservationCheck.constater(avant: avant, apres: abime, attendu: trois, relecture: .stars(3))
        XCTAssertEqual(constat.contenuCompresse, .modifie)
        XCTAssertEqual(constat.pixels, .modifie)
        XCTAssertFalse(constat.autorisentVerification)
    }

    func testAChangedQuantizationTableIsRefusedAndPixelsFollow() throws {
        let (avant, apres) = try written()
        var abime = apres
        let segments = try segmentsJPEG(apres)
        let dqt = try XCTUnwrap(segments.firstIndex { $0.brut.count > 6 && $0.brut[1] == 0xDB })
        let debut = segments[..<dqt].reduce(0) { $0 + $1.brut.count }
        abime[debut + 6] = abime[debut + 6] &+ 1
        let constat = NotePreservationCheck.constater(avant: avant, apres: abime, attendu: trois, relecture: .stars(3))
        XCTAssertEqual(constat.contenuCompresse, .identique)
        XCTAssertEqual(constat.metadonneesEtrangeres, .modifie)
        XCTAssertEqual(constat.pixels, .modifie)
        XCTAssertFalse(constat.autorisentVerification)
    }

    func testUnreadableOutputIsNotVerified() throws {
        let (avant, apres) = try written()
        let tronque = apres.prefix(apres.count / 2)
        let constat = NotePreservationCheck.constater(avant: avant, apres: Data(tronque), attendu: trois, relecture: .stars(3))
        XCTAssertEqual(constat.pixels, .nonVerifie)
        XCTAssertEqual(constat.contenuCompresse, .nonVerifie)
        XCTAssertFalse(constat.autorisentVerification)
    }

    /// La recherche de fin de scan par `memchr` découpe le fichier sans perdre un octet,
    /// y compris des marqueurs de reprise et des octets de bourrage `FF 00`.
    func testSegmentsCoverEveryByte() throws {
        let simple = try KeywordFixtures.jpeg(shade: 0.7)
        XCTAssertEqual(try segmentsJPEG(simple).reduce(Data()) { $0 + $1.brut }, simple)

        var fabrique = Data([0xFF, 0xD8])
        let sos = Data([0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F, 0x00])
        fabrique += sos + Data([0x12, 0xFF, 0x00, 0x34, 0xFF, 0xD0, 0x56, 0xFF, 0xD7, 0x78])
        fabrique += Data([0xFF, 0xD9])
        let segments = try segmentsJPEG(fabrique)
        XCTAssertEqual(segments.reduce(Data()) { $0 + $1.brut }, fabrique)
        XCTAssertEqual(segments.count, 3, "début, un scan entier, fin")
        XCTAssertEqual(segments[1].brut.count, sos.count + 10)
    }
}
