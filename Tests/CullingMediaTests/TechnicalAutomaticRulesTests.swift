import CullingCore
import CullingTestSupport
import XCTest
@testable import CullingMedia

final class TechnicalAutomaticRulesTests: XCTestCase {
    func testThePreferenceIsOnUntilItIsStored() {
        XCTAssertTrue(TechnicalAutomaticRules.preference(stored: nil, boolValue: false))
        XCTAssertFalse(TechnicalAutomaticRules.preference(stored: false, boolValue: false))
        XCTAssertTrue(TechnicalAutomaticRules.preference(stored: true, boolValue: true))
        XCTAssertEqual(TechnicalAutomaticRules.stabilizationNanoseconds, 400_000_000)
        XCTAssertEqual(TechnicalAutomaticRules.preferenceKey, "automaticTechnicalReading")
    }

    func testAValidReadingIsShownAndAStaleOrMissingOneIsScheduled() {
        let jpeg = TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "jpg")
        XCTAssertEqual(jpeg, Set([TechnicalReading.parameterID, TechnicalReading.reducedParameterID]))
        let heic = TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "HEIC")
        var expectedHEIC: Set<String> = [TechnicalReading.heifParameterID]
        if AnalysisRenderPolicy.allowsCurrent {
            expectedHEIC.insert(AnalysisRenderPolicy.parameterID)
        }
        XCTAssertEqual(heic, expectedHEIC)

        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: nil, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                acceptableParameterIDs: jpeg
            ),
            .schedule
        )
        let ready = sample(state: .ready, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1)
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: ready, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                acceptableParameterIDs: jpeg
            ),
            .show
        )
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: ready, catalogSize: 10, catalogMTime: 1, fileSize: 11, fileMTime: 1,
                acceptableParameterIDs: jpeg
            ),
            .schedule
        )
        let foreign = sample(state: .ready, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1)
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: foreign, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                acceptableParameterIDs: heic
            ),
            .schedule,
            "un JPEG sRGB sur un HEIC n'est pas une lecture actuelle"
        )
        let admitted = sample(state: .ready, parameterID: TechnicalReading.heifParameterID, size: 10, mtime: 1)
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: admitted, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                acceptableParameterIDs: heic
            ),
            .show
        )
    }

    func testAFailureForTheSameSnapshotIsNotScheduledAgain() {
        let jpeg = TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "jpeg")
        let failed = sample(state: .failed, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1, error: "unsupported")
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: failed, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                acceptableParameterIDs: jpeg
            ),
            .hold
        )
        let changed = sample(state: .failed, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1, error: "changed")
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: changed, catalogSize: 10, catalogMTime: 1, fileSize: 18, fileMTime: 2,
                acceptableParameterIDs: jpeg
            ),
            .hold,
            "l'instantané déjà tenté ne repart pas tant que le catalogue n'a pas bougé"
        )
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: changed, catalogSize: 18, catalogMTime: 2, fileSize: 18, fileMTime: 2,
                acceptableParameterIDs: jpeg
            ),
            .schedule
        )
        let deep = sample(state: .failed, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1, error: "deepColor")
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: deep, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "heic")
            ),
            .schedule,
            "un ancien refus deepColor peut être retenté une fois, sur le même instantané"
        )
        for code in ["analysisBitmap", "systemBranch", "multipleImages", "unsupported", "undetermined"] {
            let replacement = sample(state: .failed, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1, error: code)
            XCTAssertEqual(
                TechnicalAutomaticRules.disposition(
                    record: replacement, catalogSize: 10, catalogMTime: 1, fileSize: 10, fileMTime: 1,
                    acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "heic")
                ),
                .hold,
                code
            )
        }
    }

    func testAnOutdatedParameterHidesTheNumbers() {
        let record = sample(state: .ready, parameterID: TechnicalReading.parameterID, size: 10, mtime: 1)
        let hidden = TechnicalPresentationBuilder.make(
            record: record, waiting: false, fileSize: 10, fileMTime: 1,
            acceptableParameterIDs: [TechnicalReading.heifParameterID]
        )
        XCTAssertFalse(hidden.showsNumbers)
        XCTAssertTrue(hidden.rows.isEmpty)
        XCTAssertEqual(hidden.lines, [TechnicalCopy.stale])
        let shown = TechnicalPresentationBuilder.make(
            record: record, waiting: false, fileSize: 10, fileMTime: 1,
            acceptableParameterIDs: [TechnicalReading.parameterID]
        )
        XCTAssertTrue(shown.showsNumbers)
    }

    private func sample(
        state: TechnicalRecord.State, parameterID: String, size: Int64, mtime: TimeInterval, error: String? = nil
    ) -> TechnicalRecord {
        TechnicalRecord(
            assetID: 1, libraryID: 1, state: state,
            laplacianVariance: state == .ready ? 3 : nil,
            meanLuminance: state == .ready ? 0.4 : nil,
            shadowProportion: state == .ready ? 0 : nil,
            highlightProportion: state == .ready ? 0 : nil,
            formulaID: TechnicalReading.formulaID, parameterID: parameterID,
            storedWidth: 8, storedHeight: 8, sourceWidth: 8, sourceHeight: 8,
            analyzedWidth: state == .ready ? 8 : nil, analyzedHeight: state == .ready ? 8 : nil,
            orientationTag: 1, orientationApplied: false,
            computedAt: Date(timeIntervalSince1970: 1), jobID: "j", inputSize: size, inputMTime: mtime,
            relativePath: "a.jpg", errorCode: error, errorText: error
        )
    }
}
