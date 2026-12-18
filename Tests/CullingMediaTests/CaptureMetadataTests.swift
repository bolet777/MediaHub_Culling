import CullingCore
@testable import CullingMedia
import CullingTestSupport
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Lecture EXIF sur un JPEG fabriqué par ImageIO.
/// Ce n'est pas une preuve qu'un DNG d'appareil se décode.
final class CaptureMetadataTests: XCTestCase {
    func testASyntheticJPEGDateIsReadWithoutClaimingADNGDecode() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-meta-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let jpeg = folder.appendingPathComponent("IMG_1001.jpg")
        try writeJPEG(jpeg, exif: [
            kCGImagePropertyExifDateTimeOriginal: "2020:01:02 03:04:05",
            kCGImagePropertyExifBodySerialNumber: "ABC",
            kCGImagePropertyExifImageUniqueID: "0123456789ABCDEF0123456789ABCDEF",
        ])
        let facts = ImageCaptureFacts().facts(at: jpeg)
        XCTAssertEqual(facts.instant, CaptureInstantParser.parse("2020:01:02 03:04:05"))
        XCTAssertEqual(facts.serial, "ABC")
        XCTAssertEqual(facts.uniqueID, "0123456789ABCDEF0123456789ABCDEF")

        let namedDNG = folder.appendingPathComponent("IMG_1001.dng")
        try Data("pas un DNG d'appareil".utf8).write(to: namedDNG)
        XCTAssertEqual(ImageCaptureFacts().facts(at: namedDNG), .absent)
    }

    // MARK: - Slice 080, CT-1 : ce que la lecture actuelle rend, avant d'écrire le parseur du jour

    func testCT1_DigitizedIsUsedWhenOriginalIsAbsent() throws {
        let url = try place("digitized.jpg")
        try writeJPEG(url, exif: [kCGImagePropertyExifDateTimeDigitized: "2019:08:02 10:00:00"])
        XCTAssertEqual(CaptureMetadata.facts(at: url).instant, CaptureInstantParser.parse("2019:08:02 10:00:00"))
    }

    func testCT1_OriginalWinsOverDigitized() throws {
        let url = try place("both.jpg")
        try writeJPEG(url, exif: [
            kCGImagePropertyExifDateTimeOriginal: "2024:03:17 23:41:05",
            kCGImagePropertyExifDateTimeDigitized: "2024:03:18 08:00:00",
        ])
        XCTAssertEqual(CaptureMetadata.facts(at: url).instant, CaptureInstantParser.parse("2024:03:17 23:41:05"))
    }

    func testCT1_NoEXIFGivesNoInstant() throws {
        let url = try place("plain.jpg")
        try writeImage(url, type: UTType.jpeg, properties: [:])
        XCTAssertNil(CaptureMetadata.facts(at: url).instant)
    }

    func testCT1_TIFFDateTimeAloneIsNotACaptureDate() throws {
        let url = try place("software-date.jpg")
        try writeImage(url, type: UTType.jpeg, properties: [
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: "2021:05:06 07:08:09"],
        ])
        XCTAssertNil(CaptureMetadata.facts(at: url).instant, "`TIFF DateTime` n'est pas lu comme date de prise de vue")
    }

    func testCT1_InvalidEXIFStringsGiveNoInstant() throws {
        for (index, raw) in ["0000:00:00 00:00:00", "2024-03-17 23:41:05", "2024:03:17", "    :  :     :  :  "].enumerated() {
            let url = try place("invalid-\(index).jpg")
            try writeJPEG(url, exif: [kCGImagePropertyExifDateTimeOriginal: raw])
            XCTAssertNil(CaptureMetadata.facts(at: url).instant, raw)
        }
    }

    /// Le parseur actuel vérifie déjà le calendrier et l'heure : le parseur du jour reprendra la même validité
    /// (spec 080, règle de la date).
    func testCT1_TheCurrentParserChecksTheCalendarAndTheTime() {
        XCTAssertNil(CaptureInstantParser.parse("2023:02:30 12:00:00"), "30 février")
        XCTAssertNil(CaptureInstantParser.parse("2023:02:29 12:00:00"), "2023 n'est pas bissextile")
        XCTAssertNotNil(CaptureInstantParser.parse("2024:02:29 12:00:00"))
        XCTAssertNil(CaptureInstantParser.parse("2024:03:17 25:00:00"), "jour valide, heure invalide : rien")
        XCTAssertNotNil(CaptureInstantParser.parse("0001:01:01 00:00:00"), "aucune borne d'année aujourd'hui")
    }

    /// Un décalage écrit dans la valeur donne un instant absolu ; sans décalage, un instant civil.
    func testCT1_AnOffsetInTheValueGivesAnAbsoluteInstant() {
        guard case .naive = CaptureInstantParser.parse("2024:03:17 23:41:05")?.kind else { return XCTFail() }
        guard case .absolute = CaptureInstantParser.parse("2024:03:17 23:41:05+09:00")?.kind else { return XCTFail() }
    }

    /// Ce que chaque format garde de l'EXIF quand ImageIO l'écrit. Une fixture synthétique ne prouve rien
    /// sur les fichiers d'un appareil ; WebP n'a pas d'encodeur ImageIO et n'est pas couvert ici. Constat du
    /// 2026-12-16 : ImageIO garde aussi la date EXIF d'un GIF qu'il écrit.
    func testCT1_EXIFDateSurvivesImageIOWritingPerFormat() throws {
        let raw = "2022:11:12 13:14:15"
        let expected = CaptureInstantParser.parse(raw)
        let cases: [(UTType, String, Bool)] = [
            (.jpeg, "jpg", true), (.png, "png", true), (.tiff, "tif", true), (.heic, "heic", true), (.gif, "gif", true),
        ]
        for (type, ext, keepsDate) in cases {
            let url = try place("format.\(ext)")
            do {
                try writeImage(url, type: type, properties: [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: raw]])
            } catch {
                if type == .heic { continue } // encodeur HEIC absent sur cette machine
                throw error
            }
            XCTAssertEqual(CaptureMetadata.facts(at: url).instant, keepsDate ? expected : nil, ext)
        }
    }

    // MARK: - Slice 085, CT-1 : ce qu'ImageIO écrit et rend du dictionnaire GPS, avant d'écrire le lecteur de position

    private static let tour: [CFString: Any] = [
        kCGImagePropertyGPSLatitude: 48.858374, kCGImagePropertyGPSLatitudeRef: "N",
        kCGImagePropertyGPSLongitude: 2.294481, kCGImagePropertyGPSLongitudeRef: "E",
    ]

    /// Le dictionnaire GPS que `CGImageSourceCopyPropertiesAtIndex` rend : la source que lira la 085.
    private func gps(at url: URL) -> [CFString: Any]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }
        return properties[kCGImagePropertyGPSDictionary] as? [CFString: Any]
    }

    private func writeGPS(_ url: URL, type: UTType = .jpeg, _ gps: [CFString: Any]) throws {
        try writeImage(url, type: type, properties: [kCGImagePropertyGPSDictionary: gps])
    }

    /// Constat du 2026-12-17 : chaque format garde le dictionnaire GPS qu'ImageIO écrit. Valeurs rendues comme
    /// `NSNumber` (lisibles en `Double`), références comme `String`. L'EXIF code degrés, minutes, secondes en
    /// rationnels : `48.858374` revient `48.858375` (JPEG, PNG, TIFF, HEIC) ou `48.8583733…` (GIF), écart sous
    /// 1e-5 degré (environ 1 m). WebP n'a pas d'encodeur ImageIO et n'est pas couvert ici.
    func testCT1_GPSSurvivesImageIOWritingPerFormat() throws {
        let cases: [(UTType, String)] = [(.jpeg, "jpg"), (.png, "png"), (.tiff, "tif"), (.heic, "heic"), (.gif, "gif")]
        for (type, ext) in cases {
            let url = try place("gps.\(ext)")
            do { try writeGPS(url, type: type, Self.tour) } catch {
                if type == .heic { continue } // encodeur HEIC absent sur cette machine
                throw error
            }
            let read = try XCTUnwrap(gps(at: url), ext)
            let latitude = try XCTUnwrap(read[kCGImagePropertyGPSLatitude] as? NSNumber, ext).doubleValue
            let longitude = try XCTUnwrap(read[kCGImagePropertyGPSLongitude] as? NSNumber, ext).doubleValue
            XCTAssertEqual(latitude, 48.858374, accuracy: 1e-5, ext)
            XCTAssertEqual(longitude, 2.294481, accuracy: 1e-5, ext)
            XCTAssertEqual(read[kCGImagePropertyGPSLatitudeRef] as? String, "N", ext)
            XCTAssertEqual(read[kCGImagePropertyGPSLongitudeRef] as? String, "E", ext)
        }
    }

    func testCT1_NoGPSGivesNoDictionary() throws {
        let url = try place("no-gps.jpg")
        try writeJPEG(url, exif: [kCGImagePropertyExifDateTimeOriginal: "2020:01:02 03:04:05"])
        XCTAssertNil(gps(at: url))
    }

    /// Le fichier porte des valeurs sans signe ; l'hémisphère est dans la référence. ImageIO ne garde pas une
    /// valeur négative qu'on lui donne (elle revient `0`) : une fixture du sud ou de l'ouest s'écrit en valeur
    /// absolue avec `S` ou `W`.
    func testCT1_ValuesAreUnsignedAndTheHemisphereIsInTheRef() throws {
        let south = try place("south-west.jpg")
        try writeGPS(south, [
            kCGImagePropertyGPSLatitude: 33.8688, kCGImagePropertyGPSLatitudeRef: "S",
            kCGImagePropertyGPSLongitude: 74.006, kCGImagePropertyGPSLongitudeRef: "W",
        ])
        let read = try XCTUnwrap(gps(at: south))
        XCTAssertEqual(try XCTUnwrap(read[kCGImagePropertyGPSLatitude] as? Double), 33.8688, accuracy: 1e-5)
        XCTAssertEqual(try XCTUnwrap(read[kCGImagePropertyGPSLongitude] as? Double), 74.006, accuracy: 1e-5)
        XCTAssertEqual(read[kCGImagePropertyGPSLatitudeRef] as? String, "S")
        XCTAssertEqual(read[kCGImagePropertyGPSLongitudeRef] as? String, "W")

        let negative = try place("negative.jpg")
        try writeGPS(negative, [
            kCGImagePropertyGPSLatitude: -33.8688, kCGImagePropertyGPSLatitudeRef: "S",
            kCGImagePropertyGPSLongitude: -74.006, kCGImagePropertyGPSLongitudeRef: "W",
        ])
        let clamped = try XCTUnwrap(gps(at: negative))
        XCTAssertEqual(clamped[kCGImagePropertyGPSLatitude] as? Double, 0, "ImageIO n'écrit pas une valeur signée")
        XCTAssertEqual(clamped[kCGImagePropertyGPSLongitude] as? Double, 0)
    }

    /// Ce que l'écrivain ImageIO corrige de lui-même : une fixture ImageIO ne peut donc pas porter une référence
    /// absente ou inconnue, ni une longitude au-delà de 180. Ces cas ne se testent que sur le parseur (T-Parse).
    /// Une latitude hors bornes, elle, est gardée telle quelle.
    func testCT1_TheImageIOWriterFillsAndNormalizesRefsAndClampsTheLongitude() throws {
        let noRefs = try place("no-refs.jpg")
        try writeGPS(noRefs, [kCGImagePropertyGPSLatitude: 48.85, kCGImagePropertyGPSLongitude: 2.29])
        let filled = try XCTUnwrap(gps(at: noRefs))
        XCTAssertEqual(filled[kCGImagePropertyGPSLatitudeRef] as? String, "N", "référence ajoutée à l'écriture")
        XCTAssertEqual(filled[kCGImagePropertyGPSLongitudeRef] as? String, "E")

        let odd = try place("odd.jpg")
        try writeGPS(odd, [
            kCGImagePropertyGPSLatitude: 123.0, kCGImagePropertyGPSLatitudeRef: "n",
            kCGImagePropertyGPSLongitude: 200.0, kCGImagePropertyGPSLongitudeRef: "X",
        ])
        let normalized = try XCTUnwrap(gps(at: odd))
        XCTAssertEqual(normalized[kCGImagePropertyGPSLatitude] as? Double, 123, "latitude hors bornes gardée")
        XCTAssertEqual(normalized[kCGImagePropertyGPSLatitudeRef] as? String, "N", "minuscule mise en majuscule")
        XCTAssertEqual(normalized[kCGImagePropertyGPSLongitude] as? Double, 180, "longitude ramenée à 180")
        XCTAssertEqual(normalized[kCGImagePropertyGPSLongitudeRef] as? String, "E", "référence inconnue remplacée")
    }

    /// `0,0` (GPS sans signal) et `GPSStatus = V` se lisent comme écrits : rien ne les écarte avant la règle de la 085.
    func testCT1_ZeroZeroAndAVoidStatusAreReadAsWritten() throws {
        let url = try place("zero.jpg")
        try writeGPS(url, [
            kCGImagePropertyGPSLatitude: 0.0, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 0.0, kCGImagePropertyGPSLongitudeRef: "E",
            kCGImagePropertyGPSStatus: "V",
        ])
        let read = try XCTUnwrap(gps(at: url))
        XCTAssertEqual(read[kCGImagePropertyGPSLatitude] as? Double, 0)
        XCTAssertEqual(read[kCGImagePropertyGPSLongitude] as? Double, 0)
        XCTAssertEqual(read[kCGImagePropertyGPSStatus] as? String, "V")
    }

    /// Constat du 2026-12-17 : sans GPS dans l'EXIF, ImageIO **fabrique** le dictionnaire GPS à partir d'un XMP
    /// intégré (`exif:GPSLatitude`). La propriété lue par la 085 contient donc aussi le XMP intégré du fichier
    /// (jamais un `.xmp` voisin).
    func testCT1_AnEmbeddedXMPPositionAloneYieldsAGPSDictionary() throws {
        let url = try place("xmp-only.jpg")
        try writeImage(url, type: .jpeg, properties: [:])
        try insertXMP(into: url, latitude: "48,51.5025N", longitude: "2,17.6688E")
        let read = try XCTUnwrap(gps(at: url), "dictionnaire fabriqué depuis le XMP")
        XCTAssertEqual(try XCTUnwrap(read[kCGImagePropertyGPSLatitude] as? Double), 48.858375, accuracy: 1e-5)
        XCTAssertEqual(read[kCGImagePropertyGPSLatitudeRef] as? String, "N")
        XCTAssertEqual(try XCTUnwrap(read[kCGImagePropertyGPSLongitude] as? Double), 2.29448, accuracy: 1e-5)
        XCTAssertEqual(read[kCGImagePropertyGPSLongitudeRef] as? String, "E")
    }

    /// Quand l'EXIF et le XMP intégré diffèrent, l'EXIF gagne, quel que soit l'ordre des segments.
    func testCT1_EXIFGPSWinsOverADifferentEmbeddedXMP() throws {
        let url = try place("both.jpg")
        try writeGPS(url, [
            kCGImagePropertyGPSLatitude: 10.0, kCGImagePropertyGPSLatitudeRef: "S",
            kCGImagePropertyGPSLongitude: 20.0, kCGImagePropertyGPSLongitudeRef: "W",
        ])
        try insertXMP(into: url, latitude: "48,51.5025N", longitude: "2,17.6688E")
        let read = try XCTUnwrap(gps(at: url))
        XCTAssertEqual(read[kCGImagePropertyGPSLatitude] as? Double, 10)
        XCTAssertEqual(read[kCGImagePropertyGPSLatitudeRef] as? String, "S")
        XCTAssertEqual(read[kCGImagePropertyGPSLongitude] as? Double, 20)
        XCTAssertEqual(read[kCGImagePropertyGPSLongitudeRef] as? String, "W")
    }

    private func insertXMP(into url: URL, latitude: String, longitude: String) throws {
        let data = GPSFixtures.insertingXMPPosition(into: try Data(contentsOf: url), latitude: latitude, longitude: longitude)
        try data.write(to: url)
    }

    // MARK: - Fixtures

    private var folders: [URL] = []

    override func tearDown() {
        folders.forEach { try? FileManager.default.removeItem(at: $0) }
        folders = []
    }

    private func place(_ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-meta-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        folders.append(folder)
        return folder.appendingPathComponent(name)
    }

    private func writeJPEG(_ url: URL, exif: [CFString: Any]) throws {
        try writeImage(url, type: .jpeg, properties: [kCGImagePropertyExifDictionary: exif])
    }

    private func writeImage(_ url: URL, type: UTType, properties: [CFString: Any]) throws {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL, type.identifier as CFString, 1, nil
        ) else {
            throw NSError(domain: "CaptureMetadataTests", code: 1)
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "CaptureMetadataTests", code: 2)
        }
    }
}
