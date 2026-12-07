import CullingCore
@testable import CullingMedia
import XCTest

/// Le refus d'écriture DNG est décidé avant d'ouvrir le fichier.
/// Les octets synthétiques ne prouvent pas un décodage d'appareil.
final class CapturePairWriteTests: XCTestCase {
    func testDNGWriteIsRefusedBeforeTheFileIsReplaced() throws {
        XCTAssertFalse(RatingFileWrite.extensionEcrivable("dng"))
        XCTAssertFalse(PickFormats.isWritable("dng"))
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-dng-write-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("IMG_1001.dng")
        let original = Data("pas un DNG d'appareil".utf8)
        try original.write(to: url)
        XCTAssertThrowsError(try KeywordFileWrite.prepare(original, fileExtension: "dng", additions: []))
        XCTAssertEqual(try Data(contentsOf: url), original)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertFalse(names.contains { $0.lowercased().hasSuffix(".xmp") })
    }
}
