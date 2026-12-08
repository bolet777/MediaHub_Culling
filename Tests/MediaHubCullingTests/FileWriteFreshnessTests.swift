import CullingCore
@testable import MediaHubCulling
import XCTest

/// `FileWriteCopy.freshness` et la phrase `verifiedLine` partagent la même partition : aucune lecture de fichier,
/// seulement la taille et la date déjà enregistrées comparées à celles de la photo publiée.
final class FileWriteFreshnessTests: XCTestCase {
    private let nanos: Int64 = 1_700_000_000_000_000_000
    private var seconds: TimeInterval { Double(nanos) / 1_000_000_000 }

    private func record(size: Int64?, mtime: Int64?) -> FileWriteRecord {
        FileWriteRecord(
            assetID: 1, kind: .verified, failureReason: nil, stars: 3, requestedClear: false,
            backupName: "b", writtenSHA256: "a", contentSHA256: "c",
            adoptedSize: size, adoptedMTimeNs: mtime, updatedAt: Date()
        )
    }

    func testPartitionMatchesTheSentence() {
        let sizes: [Int64?] = [nil, 100]
        let mtimes: [Int64?] = [nil, nanos]
        let photoSizes: [Int64?] = [nil, 100, 101]
        let photoTimes: [TimeInterval?] = [nil, seconds, seconds + 0.5, seconds + 1, seconds + 60]
        for size in sizes { for mtime in mtimes { for photoSize in photoSizes { for photoTime in photoTimes {
            let rec = record(size: size, mtime: mtime)
            let freshness = FileWriteCopy.freshness(rec, photoSize: photoSize, photoMTime: photoTime)
            let caption = FileWriteCopy.caption(rec, localStars: 3, photoSize: photoSize, photoMTime: photoTime)
            let context = "taille \(String(describing: size)) date \(String(describing: mtime)) photo \(String(describing: photoSize)) \(String(describing: photoTime))"
            switch freshness {
            case .fresh:
                XCTAssertFalse(caption.contains("n'est pas confirmé"), context)
                XCTAssertFalse(caption.contains("a changé"), context)
            case .changed:
                XCTAssertTrue(caption.contains("Le fichier a changé depuis cette écriture."), context)
            case .unconfirmed:
                XCTAssertTrue(caption.contains("L'état du fichier n'est pas confirmé."), context)
            }
        } } } }
    }

    func testFreshOnlyWhenSizeAndDateAgree() {
        let rec = record(size: 100, mtime: nanos)
        XCTAssertEqual(FileWriteCopy.freshness(rec, photoSize: 100, photoMTime: seconds), .fresh)
        XCTAssertEqual(FileWriteCopy.freshness(rec, photoSize: 100, photoMTime: seconds + 0.9), .fresh)
        XCTAssertEqual(FileWriteCopy.freshness(rec, photoSize: 101, photoMTime: seconds), .changed)
        XCTAssertEqual(FileWriteCopy.freshness(rec, photoSize: 100, photoMTime: seconds + 1), .changed)
        XCTAssertEqual(FileWriteCopy.freshness(rec, photoSize: nil, photoMTime: nil), .changed)
        XCTAssertEqual(FileWriteCopy.freshness(record(size: nil, mtime: nil), photoSize: 100, photoMTime: seconds), .unconfirmed)
    }
}
