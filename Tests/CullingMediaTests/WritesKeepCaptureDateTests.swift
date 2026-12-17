import CullingCore
@testable import CullingMedia
@testable import CullingTestSupport
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Slice 080, CT-6 : les écritures autorisées dans un original (note, mots-clés, étiquette de choix) ne changent
/// pas la date de prise de vue lue ensuite. Fixtures synthétiques écrites par ImageIO ; ne prouve rien sur les
/// fichiers d'un appareil. JPEG, PNG, TIFF et HEIC (HEIC simple de l'encodeur du système, sans carte de gain) ;
/// l'étiquette de choix ne s'écrit que dans un JPEG.
final class WritesKeepCaptureDateTests: XCTestCase {
    private static let raw = "2022:11:12 13:14:15"
    private var expected: CaptureInstant? { CaptureInstantParser.parse(Self.raw) }
    private var box: TemporaryLibrary!
    private var backups: TemporaryLibrary!

    override func setUpWithError() throws {
        box = try TemporaryLibrary(prefix: "culling-date-write")
        backups = try TemporaryLibrary(prefix: "culling-date-bak")
    }

    override func tearDown() {
        box.remove()
        backups.remove()
    }

    private func dated(_ type: UTType, name: String) throws -> URL {
        let image = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: 0.5)
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: Self.raw],
        ] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let url = try KeywordFixtures.write(data as Data, to: name, in: box)
        XCTAssertEqual(CaptureMetadata.facts(at: url).instant, expected, "fixture \(name)")
        return url
    }

    private func writeNote(_ url: URL, stars: Int) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: stars)),
            sauvegardeDans: backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(url)),
            relecture: { RatingFileWrite.relectureApplication($0) }
        )
    }

    func testCT6_ANoteWriteKeepsTheCaptureDate() throws {
        for (type, name) in [(UTType.jpeg, "note.jpg"), (.png, "note.png"), (.tiff, "note.tif"), (.heic, "note.heic")] {
            let url = try dated(type, name: name)
            let bilan = try writeNote(url, stars: 4)
            XCTAssertEqual(bilan.etat.kind, .verified, "\(name) \(bilan.etat) \(bilan.constats)")
            XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: url.pathExtension).rating, .stars(4), name)
            XCTAssertEqual(CaptureMetadata.facts(at: url).instant, expected, name)
        }
    }

    func testCT6_AKeywordWriteKeepsTheCaptureDate() throws {
        for (type, name) in [(UTType.jpeg, "mots.jpg"), (.png, "mots.png"), (.tiff, "mots.tif"), (.heic, "mots.heic")] {
            let url = try dated(type, name: name)
            let prepared = try KeywordFileWrite.prepare(
                Data(contentsOf: url), fileExtension: url.pathExtension,
                additions: [KeywordXMP.Addition(components: ["Plage"])]
            )
            try prepared.write(to: url)
            XCTAssertTrue(
                MetadataReader().readImage(at: url, fileExtension: url.pathExtension).keywords.contains { $0.value.contains("Plage") },
                name
            )
            XCTAssertEqual(CaptureMetadata.facts(at: url).instant, expected, name)
        }
    }

    func testCT6_APickLabelWriteKeepsTheCaptureDate() throws {
        let url = try dated(.jpeg, name: "choix.jpg")
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fingerprint = PickLabelFile.Fingerprint(
            size: (attributes[.size] as? NSNumber)?.intValue ?? 0,
            mtime: (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        )
        let failure = PickLabelFile.write(at: url, label: .keep, backupDirectory: backups.root, fingerprint: fingerprint)
        XCTAssertNil(failure)
        XCTAssertEqual(CaptureMetadata.facts(at: url).instant, expected)
    }
}
