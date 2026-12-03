import CullingTestSupport
import XCTest
@testable import CullingCore

final class TechnicalCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photo: Photo!

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photo = try store.insertPhotos(1, inLibrary: library.id)[0]
    }

    override func tearDown() { store.remove() }

    func testAReadyReadingAndAFailedReadingStayBesideAnUnchangedDecision() throws {
        try store.catalog.setDecision(.keep, forPhoto: photo.id, at: Date(timeIntervalSince1970: 20))
        let decisionsBefore = try store.rawDecisionRows()
        let membersBefore = try store.rawQuery("SELECT * FROM cull_member")
        let ready = sample(state: .ready, variance: 144_500, mean: 0.5, shadow: 0.5, highlight: 0.5, error: nil)
        try store.catalog.upsertTechnical(ready)
        var failed = sample(state: .failed, variance: nil, mean: nil, shadow: nil, highlight: nil, error: "unsupported")
        let other = try XCTUnwrap(store.insertPhotos(1, inLibrary: library.id, folder: "q").first { $0.relativePath.hasPrefix("q/") })
        failed.assetID = other.id
        failed.relativePath = other.relativePath
        try store.catalog.upsertTechnical(failed)

        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(stored.laplacianVariance, 144_500)
        XCTAssertEqual(stored.meanLuminance, 0.5)
        XCTAssertEqual(stored.formulaID, ready.formulaID)
        XCTAssertEqual(stored.parameterID, ready.parameterID)
        XCTAssertEqual(stored.analyzedWidth, 1600)
        XCTAssertNil(stored.errorCode)
        let broken = try XCTUnwrap(store.catalog.technicalReading(forPhoto: other.id))
        XCTAssertNil(broken.meanLuminance)
        XCTAssertEqual(broken.errorCode, "unsupported")
        XCTAssertEqual(try store.rawDecisionRows(), decisionsBefore)
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_member"), membersBefore)

        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.technicalReading(forPhoto: photo.id), stored)
    }

    func testNumbersOutsideTheirRangeAreRefused() throws {
        var high = sample(state: .ready, variance: 1, mean: 1.2, shadow: 0, highlight: 0, error: nil)
        XCTAssertThrowsError(try store.catalog.upsertTechnical(high)) { error in
            XCTAssertEqual(error as? TechnicalStoreError, .outOfRange)
        }
        high.meanLuminance = 0.2
        high.laplacianVariance = -1
        XCTAssertThrowsError(try store.catalog.upsertTechnical(high)) { error in
            XCTAssertEqual(error as? TechnicalStoreError, .outOfRange)
        }
        var both = high
        both.laplacianVariance = 1
        both.errorCode = "unreadable"
        XCTAssertThrowsError(try store.catalog.upsertTechnical(both)) { error in
            XCTAssertEqual(error as? TechnicalStoreError, .inconsistent)
        }
        XCTAssertNil(try store.catalog.technicalReading(forPhoto: photo.id))
    }

    func testANewReadingReplacesThePreviousOne() throws {
        try store.catalog.upsertTechnical(sample(state: .failed, variance: nil, mean: nil, shadow: nil, highlight: nil, error: "unreadable"))
        try store.catalog.upsertTechnical(sample(state: .ready, variance: 12, mean: 0.25, shadow: 0, highlight: 1, error: nil))
        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(stored.state, .ready)
        XCTAssertEqual(stored.laplacianVariance, 12)
        XCTAssertNil(stored.errorCode)
        let rows = try store.rawQuery("SELECT asset_id FROM ai_technical")
        XCTAssertEqual(rows.count, 1)
    }

    private func sample(
        state: TechnicalRecord.State, variance: Double?, mean: Double?, shadow: Double?, highlight: Double?, error: String?
    ) -> TechnicalRecord {
        TechnicalRecord(
            assetID: photo.id, libraryID: library.id, state: state,
            laplacianVariance: variance, meanLuminance: mean, shadowProportion: shadow, highlightProportion: highlight,
            formulaID: "culling-swift/laplacian-interior-4/mean-shadow29-highlight225",
            parameterID: "srgb8-white-matte-exif-long-edge-1600-area",
            storedWidth: state == .ready ? 32 : nil, storedHeight: state == .ready ? 24 : nil,
            sourceWidth: state == .ready ? 32 : nil, sourceHeight: state == .ready ? 24 : nil,
            analyzedWidth: state == .ready ? 1600 : nil, analyzedHeight: state == .ready ? 1200 : nil,
            orientationTag: state == .ready ? 1 : nil, orientationApplied: false,
            computedAt: Date(timeIntervalSince1970: 30), jobID: "job-1",
            inputSize: photo.byteSize, inputMTime: photo.modifiedAt.timeIntervalSince1970,
            relativePath: photo.relativePath, errorCode: error, errorText: error == nil ? nil : "Ce format n'est pas pris en charge pour les indicateurs."
        )
    }
}
