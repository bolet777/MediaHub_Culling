import CullingCore
@testable import CullingMedia
@testable import CullingTestSupport
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Slice 085, CT-2 : les écritures autorisées dans un original (note, mots-clés, étiquette de choix) gardent le
/// dictionnaire GPS que lira la position. Même montage que `WritesKeepCaptureDateTests` (080, CT-6) : fixtures
/// synthétiques écrites par ImageIO, qui ne prouvent rien sur les fichiers d'un appareil. JPEG, PNG, TIFF et HEIC
/// (HEIC simple de l'encodeur du système, sans carte de gain) ; l'étiquette de choix ne s'écrit que dans un JPEG.
/// Position du sud-ouest, pour que les deux références comptent.
final class WritesKeepGPSPositionTests: XCTestCase {
    private struct Position: Equatable, CustomStringConvertible {
        var latitude: Double, latitudeRef: String, longitude: Double, longitudeRef: String
        var description: String { "\(latitude) \(latitudeRef), \(longitude) \(longitudeRef)" }
    }

    private var box: TemporaryLibrary!
    private var backups: TemporaryLibrary!

    override func setUpWithError() throws {
        box = try TemporaryLibrary(prefix: "culling-gps-write")
        backups = try TemporaryLibrary(prefix: "culling-gps-bak")
    }

    override func tearDown() {
        box.remove()
        backups.remove()
    }

    private func position(at url: URL) -> Position? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any],
              let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
              let latitudeRef = gps[kCGImagePropertyGPSLatitudeRef] as? String,
              let longitude = gps[kCGImagePropertyGPSLongitude] as? Double,
              let longitudeRef = gps[kCGImagePropertyGPSLongitudeRef] as? String
        else { return nil }
        return Position(latitude: latitude, latitudeRef: latitudeRef, longitude: longitude, longitudeRef: longitudeRef)
    }

    /// Fixture géolocalisée et datée, comme une photo d'appareil ; rend la position telle qu'ImageIO la relit avant
    /// toute écriture. Constat du 2026-12-17 : sans date EXIF, ImageIO n'écrit aucun XMP dans un HEIC, et l'écriture
    /// de mots-clés HEIC le refuse (`HEICNoteRefusal.xmpForm`, « pas de XMP d'image principale ») sans toucher au
    /// fichier (`testCT2_ARefusedHEICKeywordWriteLeavesTheFileUntouched`).
    private func located(_ type: UTType, name: String, dated: Bool = true) throws -> (URL, Position) {
        let image = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: 0.5)
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 33.8688, kCGImagePropertyGPSLatitudeRef: "S",
                kCGImagePropertyGPSLongitude: 74.006, kCGImagePropertyGPSLongitudeRef: "W",
            ],
        ]
        if dated { properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: "2022:11:12 13:14:15"] }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let url = try KeywordFixtures.write(data as Data, to: name, in: box)
        let before = try XCTUnwrap(position(at: url), "fixture \(name)")
        XCTAssertEqual(before.latitudeRef, "S", name)
        XCTAssertEqual(before.latitude, 33.8688, accuracy: 1e-5, name)
        return (url, before)
    }

    private func writeNote(_ url: URL, stars: Int) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: stars)),
            sauvegardeDans: backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(url)),
            relecture: { RatingFileWrite.relectureApplication($0) }
        )
    }

    func testCT2_ANoteWriteKeepsThePosition() throws {
        for (type, name) in [(UTType.jpeg, "note.jpg"), (.png, "note.png"), (.tiff, "note.tif"), (.heic, "note.heic")] {
            let (url, before) = try located(type, name: name)
            let bilan = try writeNote(url, stars: 4)
            XCTAssertEqual(bilan.etat.kind, .verified, "\(name) \(bilan.etat) \(bilan.constats)")
            XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: url.pathExtension).rating, .stars(4), name)
            XCTAssertEqual(position(at: url), before, name)
        }
    }

    func testCT2_AKeywordWriteKeepsThePosition() throws {
        for (type, name) in [(UTType.jpeg, "mots.jpg"), (.png, "mots.png"), (.tiff, "mots.tif"), (.heic, "mots.heic")] {
            let (url, before) = try located(type, name: name)
            let prepared = try KeywordFileWrite.prepare(
                Data(contentsOf: url), fileExtension: url.pathExtension,
                additions: [KeywordXMP.Addition(components: ["Plage"])]
            )
            try prepared.write(to: url)
            XCTAssertTrue(
                MetadataReader().readImage(at: url, fileExtension: url.pathExtension).keywords.contains { $0.value.contains("Plage") },
                name
            )
            XCTAssertEqual(position(at: url), before, name)
        }
    }

    func testCT2_APickLabelWriteKeepsThePosition() throws {
        let (url, before) = try located(.jpeg, name: "choix.jpg")
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fingerprint = PickLabelFile.Fingerprint(
            size: (attributes[.size] as? NSNumber)?.intValue ?? 0,
            mtime: (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        )
        let failure = PickLabelFile.write(at: url, label: .keep, backupDirectory: backups.root, fingerprint: fingerprint)
        XCTAssertNil(failure)
        XCTAssertEqual(position(at: url), before)
    }

    func testCT2_ARefusedHEICKeywordWriteLeavesTheFileUntouched() throws {
        let (url, before) = try located(.heic, name: "sans-xmp.heic", dated: false)
        let bytes = try Data(contentsOf: url)
        XCTAssertThrowsError(try KeywordFileWrite.prepare(
            bytes, fileExtension: "heic", additions: [KeywordXMP.Addition(components: ["Plage"])]
        ))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(position(at: url), before)
    }
}
