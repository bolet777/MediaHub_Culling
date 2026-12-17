import CullingCore
@testable import CullingMedia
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
