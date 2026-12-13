import CullingCore
import CullingTestSupport
import XCTest
@testable import CullingMedia

final class TechnicalJobTests: XCTestCase {
    func testOnlyOneToTwelvePhotosCanStart() {
        XCTAssertEqual(TechnicalJobRules.validate(count: 0, busy: false, libraryReadable: true), .empty)
        XCTAssertNil(TechnicalJobRules.validate(count: 1, busy: false, libraryReadable: true))
        XCTAssertNil(TechnicalJobRules.validate(count: 12, busy: false, libraryReadable: true))
        XCTAssertEqual(TechnicalJobRules.validate(count: 13, busy: false, libraryReadable: true), .tooMany(13))
        XCTAssertEqual(TechnicalJobRules.validate(count: 2, busy: true, libraryReadable: true), .alreadyRunning)
        XCTAssertEqual(TechnicalJobRules.validate(count: 2, busy: false, libraryReadable: false), .libraryUnavailable)
    }

    func testAResultFromAnotherJobOrLibraryIsIgnored() {
        XCTAssertTrue(TechnicalJobRules.accepts(jobID: "a", libraryID: 1, activeJobID: "a", activeLibraryID: 1))
        XCTAssertFalse(TechnicalJobRules.accepts(jobID: "b", libraryID: 1, activeJobID: "a", activeLibraryID: 1))
        XCTAssertFalse(TechnicalJobRules.accepts(jobID: "a", libraryID: 2, activeJobID: "a", activeLibraryID: 1))
        XCTAssertFalse(TechnicalJobRules.accepts(jobID: "a", libraryID: 1, activeJobID: nil, activeLibraryID: 1))
    }

    func testCancellationKeepsTheFinishedPhotoAndDropsTheOneInFlight() async throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try TemporaryLibrary()
        defer { library.remove() }
        let first = try library.addImage("a.jpg", shade: 0.2)
        let second = try library.addImage("b.jpg", shade: 0.8)
        let gate = TechnicalRunGateBox()
        let started = expectation(description: "seconde photo")
        let measure: @Sendable (URL) throws -> TechnicalReading.Indicators = { url in
            if url.lastPathComponent == "b.jpg" {
                started.fulfill()
                while !gate.cancelled { Thread.sleep(forTimeInterval: 0.01) }
                throw TechnicalReading.Failure.unreadable
            }
            return try TechnicalReading.measure(file: url)
        }
        let items = [
            TechnicalWorkItem(assetID: 1, relativePath: "a.jpg", fileURL: first, byteSize: size(first), modifiedAt: mtime(first)),
            TechnicalWorkItem(assetID: 2, relativePath: "b.jpg", fileURL: second, byteSize: size(second), modifiedAt: mtime(second)),
        ]
        let task = Task {
            await TechnicalRunner.run(
                jobID: "job", libraryID: 1, items: items, catalog: store.catalog,
                measure: measure, isCancelled: { gate.cancelled }
            )
        }
        await fulfillment(of: [started], timeout: 5)
        gate.cancel()
        let end = await task.value
        XCTAssertEqual(end, .cancelled)
        let kept = try XCTUnwrap(store.catalog.technicalReading(forPhoto: 1))
        XCTAssertEqual(kept.state, .ready)
        XCTAssertNil(try store.catalog.technicalReading(forPhoto: 2))
        XCTAssertEqual(try store.rawDecisionRows(), [])
    }

    func testAChangedFileAndAnUnsupportedFileProduceNoNumbers() async throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try TemporaryLibrary()
        defer { library.remove() }
        let jpeg = try library.addImage("plat.jpg", shade: 0.4)
        let tiff = try library.addImage("plan.tif", format: .tiff, shade: 0.4)
        let changed = TechnicalWorkItem(
            assetID: 7, relativePath: "plat.jpg", fileURL: jpeg, byteSize: size(jpeg) + 10, modifiedAt: mtime(jpeg)
        )
        let unsupported = TechnicalWorkItem(
            assetID: 8, relativePath: "plan.tif", fileURL: tiff, byteSize: size(tiff), modifiedAt: mtime(tiff)
        )
        let end = await TechnicalRunner.run(
            jobID: "job", libraryID: 1, items: [changed, unsupported], catalog: store.catalog
        )
        XCTAssertEqual(end, .completed)
        let moved = try XCTUnwrap(store.catalog.technicalReading(forPhoto: 7))
        XCTAssertEqual(moved.state, .failed)
        XCTAssertEqual(moved.errorCode, "changed")
        XCTAssertNil(moved.meanLuminance)
        let foreign = try XCTUnwrap(store.catalog.technicalReading(forPhoto: 8))
        XCTAssertEqual(foreign.errorCode, "unsupported")
        XCTAssertNil(foreign.laplacianVariance)
        XCTAssertNil(foreign.errorText)
    }

    func testTextsDoNotScoreOrJudge() {
        let record = TechnicalRecord(
            assetID: 1, libraryID: 1, state: .ready, laplacianVariance: 12.5,
            meanLuminance: 0.5, shadowProportion: 0.25, highlightProportion: 0,
            formulaID: TechnicalReading.formulaID, parameterID: TechnicalReading.parameterID,
            storedWidth: 8, storedHeight: 8, sourceWidth: 8, sourceHeight: 8,
            analyzedWidth: 8, analyzedHeight: 8, orientationTag: 1, orientationApplied: false,
            computedAt: Date(timeIntervalSince1970: 1), jobID: "j", inputSize: 10, inputMTime: 1,
            relativePath: "a.jpg", errorCode: nil, errorText: nil
        )
        let shown = TechnicalPresentationBuilder.make(record: record, waiting: false, fileSize: 10, fileMTime: 1)
        XCTAssertTrue(shown.showsNumbers)
        XCTAssertEqual(shown.rows.map(\.label), [
            TechnicalCopy.sharpnessLabel, TechnicalFrenchChipRules.luminanceChipLabel,
            TechnicalCopy.shadowLabel, TechnicalCopy.highlightLabel,
        ])
        XCTAssertEqual(shown.rows.map(\.value), [
            "Non évaluée", "Intermédiaire", "Nombreux", "Aucun",
        ])
        XCTAssertFalse(shown.rows.map(\.value).joined().contains { $0.isNumber })
        XCTAssertEqual(shown.lines, [])
        XCTAssertTrue(shown.details.contains(TechnicalFrenchChipRules.sharpnessAvailableLimit))
        XCTAssertTrue(shown.details.contains("Variance : \(TechnicalCopy.compact(12.5))"))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.sharpnessCaption))
        XCTAssertTrue(shown.details.contains(TechnicalFrenchChipRules.luminanceLimit))
        XCTAssertTrue(shown.details.contains("Luminance moyenne : \(TechnicalCopy.luminanceValue(0.5))"))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.luminanceCaption))
        XCTAssertTrue(shown.details.contains(TechnicalFrenchChipRules.toneLimit))
        XCTAssertTrue(shown.details.contains("Tons sombres : 25 %"))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.shadowCaption))
        XCTAssertTrue(shown.details.contains("Tons clairs : 0 %"))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.highlightCaption))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.analyzedSize(width: 8, height: 8)))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.formula(TechnicalReading.formulaID)))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.parameters(TechnicalReading.parameterID)))
        XCTAssertTrue(shown.details.contains(TechnicalFrenchChipRules.versionLine))
        XCTAssertTrue(shown.details.contains("Variance du laplacien et proportions de tons. Ce n'est pas une décision."))
        XCTAssertEqual(shown.summary, "Netteté : Non évaluée")
        let waiting = TechnicalPresentationBuilder.make(record: record, waiting: true, fileSize: 10, fileMTime: 1)
        XCTAssertEqual(waiting.lines, [TechnicalCopy.waiting])
        XCTAssertTrue(waiting.rows.isEmpty)
        XCTAssertTrue(waiting.details.isEmpty)
        XCTAssertFalse(waiting.showsNumbers)
        let stale = TechnicalPresentationBuilder.make(record: record, waiting: false, fileSize: 11, fileMTime: 1)
        XCTAssertEqual(stale.lines, [TechnicalCopy.stale])
        XCTAssertTrue(stale.noticeIsAlert)
        XCTAssertTrue(stale.rows.isEmpty)
        XCTAssertFalse(stale.showsNumbers)
        var failed = record
        failed.state = .failed
        failed.laplacianVariance = nil
        failed.meanLuminance = nil
        failed.shadowProportion = nil
        failed.highlightProportion = nil
        failed.analyzedWidth = nil
        failed.analyzedHeight = nil
        failed.errorCode = "unsupported"
        failed.errorText = "Ce format n'est pas pris en charge."
        let refused = TechnicalPresentationBuilder.make(record: failed, waiting: false, fileSize: 10, fileMTime: 1)
        XCTAssertEqual(refused.lines, [TechnicalCopy.failedLead, "Ce format n'est pas pris en charge."])
        XCTAssertTrue(refused.rows.isEmpty)
        XCTAssertTrue(refused.details.isEmpty)
        let corpus = (
            shown.rows.map(\.value) + shown.details + refused.lines + [
                TechnicalCopy.title, TechnicalCopy.readAction, TechnicalCopy.runningAction,
                TechnicalCopy.rereadAction, TechnicalCopy.cancelAction, TechnicalCopy.detailsTitle,
                TechnicalCopy.refusal(.tooMany(13)), TechnicalCopy.notComparable,
                TechnicalCopy.automaticToggle, TechnicalCopy.automaticHelp,
                TechnicalFrenchChipRules.disclaimer, TechnicalFrenchChipRules.sharpnessAvailableLimit,
            ]
        ).joined(separator: "\n").lowercased()
        for word in TechnicalCopy.forbiddenWords {
            XCTAssertFalse(corpus.contains(word), word)
        }
        XCTAssertFalse(corpus.contains("/ 10"))
        XCTAssertFalse(corpus.contains("sur 10"))
        XCTAssertFalse(corpus.contains("excellente"))
        XCTAssertFalse(corpus.contains("équilibr"))
        XCTAssertFalse(corpus.contains("doublon"))
    }

    func testTheButtonFollowsTheWholeSelection() {
        XCTAssertEqual(TechnicalReadingActionRules.action(selectedIDs: [], readyIDs: [1], busy: false), .read)
        XCTAssertEqual(TechnicalReadingActionRules.action(selectedIDs: [1, 2, 3], readyIDs: [], busy: false), .read)
        XCTAssertEqual(TechnicalReadingActionRules.action(selectedIDs: [1, 2], readyIDs: [9], busy: false), .read)
        XCTAssertEqual(TechnicalReadingActionRules.action(selectedIDs: [1, 2], readyIDs: [2], busy: false), .reread)
        XCTAssertEqual(TechnicalReadingActionRules.action(selectedIDs: [1], readyIDs: [1], busy: true), .running)
        XCTAssertEqual(TechnicalReadingAction.read.localizationKey, "TechnicalCopy.readAction")
        XCTAssertEqual(TechnicalCopy.readAction, "Lire les indicateurs")
        XCTAssertEqual(TechnicalCopy.runningAction, "Lecture en cours…")
        XCTAssertEqual(TechnicalCopy.rereadAction, "Recalculer les indicateurs")
        XCTAssertFalse(TechnicalReadingAction.running.isEnabled)
        XCTAssertTrue(TechnicalReadingAction.reread.isEnabled)
        XCTAssertEqual(TechnicalCopy.percent(0), "0 %")
        XCTAssertEqual(TechnicalCopy.percent(0.25), "25 %")
        XCTAssertEqual(TechnicalCopy.percent(1), "100 %")
        XCTAssertEqual(TechnicalCopy.sharpnessValue(nil), TechnicalCopy.unavailableSharpness)
    }

    func testMissingOrInvalidValuesDoNotReceiveANormalQualification() {
        let missingVariance = TechnicalPresentationBuilder.make(
            record: readyRecord(variance: nil), waiting: false, fileSize: 10, fileMTime: 1
        )
        XCTAssertEqual(missingVariance.rows.first?.value, "Indisponible")
        XCTAssertEqual(Array(missingVariance.rows.map(\.value).dropFirst()), ["Intermédiaire", "Nombreux", "Aucun"])
        XCTAssertFalse(missingVariance.details.contains(TechnicalFrenchChipRules.sharpnessAvailableLimit))
        XCTAssertTrue(missingVariance.details.contains("Variance : indisponible"))
        XCTAssertEqual(missingVariance.summary, "Netteté : Indisponible")

        let negative = TechnicalPresentationBuilder.make(
            record: readyRecord(variance: -1), waiting: false, fileSize: 10, fileMTime: 1
        )
        XCTAssertEqual(negative.rows.first?.value, "Indisponible")
        XCTAssertFalse(negative.details.contains(TechnicalFrenchChipRules.sharpnessAvailableLimit))

        for invalid in [Double.nan, -0.01, 1.01] {
            var record = readyRecord(variance: 1)
            record.meanLuminance = invalid
            let hidden = TechnicalPresentationBuilder.make(record: record, waiting: false, fileSize: 10, fileMTime: 1)
            XCTAssertTrue(hidden.rows.isEmpty)
            XCTAssertTrue(hidden.details.isEmpty)
            XCTAssertEqual(hidden.lines, [TechnicalCopy.failedLead])
            XCTAssertFalse(hidden.summary.contains("Intermédiaire"))
            XCTAssertFalse(hidden.summary.contains("Non évaluée"))
        }

        var shadow = readyRecord(variance: 1)
        shadow.shadowProportion = .infinity
        let refusedShadow = TechnicalPresentationBuilder.make(record: shadow, waiting: false, fileSize: 10, fileMTime: 1)
        XCTAssertTrue(refusedShadow.rows.isEmpty)

        let foreignParameters = TechnicalPresentationBuilder.make(
            record: readyRecord(variance: 1), waiting: false, fileSize: 10, fileMTime: 1,
            acceptableParameterIDs: ["autre"]
        )
        XCTAssertEqual(foreignParameters.lines, [TechnicalCopy.stale])
        XCTAssertTrue(foreignParameters.rows.isEmpty)
        XCTAssertTrue(foreignParameters.details.isEmpty)

        for code in ["deepColor", "undetermined", "analysisBitmap", "hdrRange", "multipleImages", "systemBranch"] {
            var failed = readyRecord(variance: nil)
            failed.state = .failed
            failed.meanLuminance = nil
            failed.shadowProportion = nil
            failed.highlightProportion = nil
            failed.analyzedWidth = nil
            failed.analyzedHeight = nil
            failed.errorCode = code
            failed.errorText = "limite \(code)"
            let shown = TechnicalPresentationBuilder.make(record: failed, waiting: false, fileSize: 10, fileMTime: 1)
            XCTAssertTrue(shown.rows.isEmpty, code)
            XCTAssertTrue(shown.details.isEmpty, code)
            XCTAssertFalse(shown.summary.contains("Non évaluée"), code)
            XCTAssertFalse(shown.summary.contains("Intermédiaire"), code)
        }
    }

    private func readyRecord(variance: Double?) -> TechnicalRecord {
        TechnicalRecord(
            assetID: 1, libraryID: 1, state: .ready, laplacianVariance: variance,
            meanLuminance: 0.5, shadowProportion: 0.25, highlightProportion: 0,
            formulaID: TechnicalReading.formulaID, parameterID: TechnicalReading.parameterID,
            storedWidth: 8, storedHeight: 8, sourceWidth: 8, sourceHeight: 8,
            analyzedWidth: 8, analyzedHeight: 8, orientationTag: 1, orientationApplied: false,
            computedAt: Date(timeIntervalSince1970: 1), jobID: "j", inputSize: 10, inputMTime: 1,
            relativePath: "a.jpg", errorCode: nil, errorText: nil
        )
    }

    private func size(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    private func mtime(_ url: URL) -> TimeInterval {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
    }
}

/// Annulation visible depuis le calcul, sans verrou exposé par le type de production.
private final class TechnicalRunGateBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    func cancel() {
        lock.lock()
        value = true
        lock.unlock()
    }
}
