import CryptoKit
import CullingCore
import CullingTestSupport
@testable import CullingMedia
import ImageIO
import XCTest

/// Fichiers temporaires seulement. Un HEIC synthétique, un HEIF d'encodeur et un conteneur adapté
/// ne sont pas des photos d'iPhone. JPEG et PNG gardent leurs identifiants.
final class HEICIndicatorTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        library = try TemporaryLibrary(prefix: "culling-heic")
    }

    override func tearDown() {
        library.remove()
    }

    func testASyntheticHeicGetsFourNumbersAndTheHeifParameterID() throws {
        let url = try requireHEIC("ordinaire.heic", shade: 0.5)
        let reading = try TechnicalReading.measure(file: url)
        XCTAssertEqual(reading.formulaID, TechnicalReading.formulaID)
        XCTAssertEqual(reading.parameterID, TechnicalReading.heifParameterID)
        XCTAssertNotEqual(reading.parameterID, TechnicalReading.parameterID)
        XCTAssertNotEqual(reading.parameterID, TechnicalReading.reducedParameterID)
        XCTAssertNotNil(reading.laplacianVariance)
        XCTAssertEqual(reading.meanLuminance, 0.5, accuracy: 0.08)
        XCTAssertGreaterThanOrEqual(reading.shadowProportion, 0)
        XCTAssertLessThanOrEqual(reading.highlightProportion, 1)
        XCTAssertGreaterThan(reading.storedWidth, 0)
        XCTAssertGreaterThan(reading.storedHeight, 0)
        XCTAssertEqual(reading.sourceWidth, reading.storedWidth)
        XCTAssertEqual(reading.sourceHeight, reading.storedHeight)
        let inspected = try XCTUnwrap(HEICIndicatorFixtures.inspect(url))
        XCTAssertEqual(inspected.typeIdentifier, "public.heic")
        XCTAssertFalse(HEICFixtureLedger.line(
            kind: .syntheticHEIC, produced: true, decoderType: inspected.typeIdentifier, decoderAcceptedStill: true
        ).verifiedDevicePhoto)
    }

    func testTheDecodedTypeWinsOverTheExtension() throws {
        let heic = try requireHEIC("photo.heic")
        let jpeg = try requireJPEG("photo.jpg")
        let heicNamedJpeg = library.url("deguise.jpg")
        let jpegNamedHeic = library.url("deguise.heic")
        try Data(contentsOf: heic).write(to: heicNamedJpeg)
        try Data(contentsOf: jpeg).write(to: jpegNamedHeic)
        let fromHeic = try TechnicalReading.measure(file: heicNamedJpeg)
        let fromJpeg = try TechnicalReading.measure(file: jpegNamedHeic)
        XCTAssertEqual(fromHeic.parameterID, TechnicalReading.heifParameterID)
        XCTAssertEqual(fromJpeg.formulaID, TechnicalReading.formulaID)
        XCTAssertTrue(
            fromJpeg.parameterID == TechnicalReading.parameterID
                || fromJpeg.parameterID == TechnicalReading.reducedParameterID
        )
    }

    func testJpegAndPngKeepTheExistingIdentifiers() throws {
        let jpeg = try requireJPEG("plat.jpg")
        let png = try requirePNG("plat.png")
        let jpegReading = try TechnicalReading.measure(file: jpeg)
        let pngReading = try TechnicalReading.measure(file: png)
        for reading in [jpegReading, pngReading] {
            XCTAssertEqual(reading.formulaID, TechnicalReading.formulaID)
            XCTAssertNotEqual(reading.parameterID, TechnicalReading.heifParameterID)
            XCTAssertTrue(
                reading.parameterID == TechnicalReading.parameterID
                    || reading.parameterID == TechnicalReading.reducedParameterID
            )
        }
    }

    func testRefusedUnreadableAndTruncatedFilesStoreNoNumbers() async throws {
        _ = try requireHEIC("base.heic")
        let truncated = library.url("tronque.heic")
        var bytes = try Data(contentsOf: library.url("base.heic"))
        if bytes.count > 40 { bytes = bytes.prefix(40) }
        try bytes.write(to: truncated)
        XCTAssertThrowsError(try TechnicalReading.measure(file: truncated)) { error in
            let failure = error as? TechnicalReading.Failure
            XCTAssertTrue(failure == .unreadable || failure == .undetermined)
        }
        XCTAssertThrowsError(try TechnicalReading.measure(file: library.url("absent.heic"))) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .missing)
        }
        let tiff = try library.addImage("page.tif", format: .tiff)
        XCTAssertThrowsError(try TechnicalReading.measure(file: tiff)) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .unsupported)
        }

        let store = try TestCatalog()
        defer { store.remove() }
        let libraryRow = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: libraryRow.id).first)
        try store.catalog.setDecision(.keep, forPhoto: photo.id, at: Date(timeIntervalSince1970: 40))
        let decisions = try store.rawDecisionRows()
        let item = workItem(id: photo.id, path: "tronque.heic", url: truncated)
        let end = await TechnicalRunner.run(jobID: "job", libraryID: libraryRow.id, items: [item], catalog: store.catalog)
        XCTAssertEqual(end, .completed)
        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(stored.state, .failed)
        XCTAssertNil(stored.meanLuminance)
        XCTAssertNil(stored.laplacianVariance)
        XCTAssertNil(stored.analyzedWidth)
        XCTAssertTrue(stored.errorCode == "unreadable" || stored.errorCode == "undetermined")
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
    }

    func testAFileWhoseDepthKeyIsAbsentStoresNoIndicators() async throws {
        try requireEncoder()
        let url = library.url("sans-profondeur.heic")
        guard let written = HEICIndicatorFixtures.write(to: url, type: "public.heic") else {
            throw XCTSkip("L'écriture HEIC a échoué. Test ignoré par conception.")
        }
        XCTAssertFalse(HEICFixtureLedger.line(
            kind: .syntheticHEIC, produced: true, decoderType: written.typeIdentifier,
            decoderAcceptedStill: written.decision == .heifStill
        ).verifiedDevicePhoto)
        guard case .propertyAbsent = written.depth else {
            throw XCTSkip("L'encodeur a inscrit une profondeur. Ce fichier temporaire ne couvre pas une clé absente, et ce n'est pas un fichier d'appareil. La politique couvre la clé absente.")
        }
        XCTAssertEqual(written.decision, .undetermined)
        XCTAssertThrowsError(try TechnicalReading.measure(file: url)) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .undetermined)
        }
        let store = try TestCatalog()
        defer { store.remove() }
        let row = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: row.id).first)
        let end = await TechnicalRunner.run(
            jobID: "job", libraryID: row.id, items: [workItem(id: photo.id, path: "sans-profondeur.heic", url: url)],
            catalog: store.catalog
        )
        XCTAssertEqual(end, .completed)
        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(stored.state, .failed)
        XCTAssertEqual(stored.errorCode, "undetermined")
        XCTAssertEqual(stored.errorText, TechnicalCopy.undeterminedLimit)
        XCTAssertNil(stored.meanLuminance)
        XCTAssertNil(stored.laplacianVariance)
        XCTAssertNil(stored.shadowProportion)
        XCTAssertNil(stored.highlightProportion)
        XCTAssertNil(stored.analyzedWidth)
    }

    func testADeepColorFileIfTheEncoderCanMakeOneStoresNoNumbers() async throws {
        try requireEncoder()
        let url = library.url("limite.heic")
        let attempts: [() -> HEICIndicatorFixtures.Written?] = [
            { HEICIndicatorFixtures.write(to: url, type: "public.heic", bits: 16, depthProperty: 16) },
            { HEICIndicatorFixtures.write(to: url, type: "public.heic", depthProperty: 10) },
            { HEICIndicatorFixtures.write(to: url, type: "public.heic", attachGainMap: true) },
        ]
        var produced: HEICIndicatorFixtures.Written?
        for attempt in attempts {
            try? FileManager.default.removeItem(at: url)
            if let written = attempt(), written.decision == .analysisCandidate {
                produced = written
                break
            }
        }
        guard let produced else {
            throw XCTSkip("Aucune fixture temporaire de profondeur ou de carte de gain n'a été produite. La politique couvre la décision.")
        }
        XCTAssertThrowsError(try TechnicalReading.measure(file: url)) { error in
            guard case let .analysisBitmap(bits, noted) = error as? TechnicalReading.Failure else {
                return XCTFail("Refus inattendu : \(error)")
            }
            let described = TechnicalFailureText.describe(.analysisBitmap(announcedBits: bits, gainMapNoted: noted))
            XCTAssertEqual(described.code, "analysisBitmap")
            XCTAssertNotEqual(described.code, "deepColor")
            XCTAssertFalse(described.text.localizedCaseInsensitiveContains("non appliquée"))
            if noted {
                XCTAssertTrue(described.text.contains(TechnicalCopy.gainMapNotSoleRefusal))
            }
        }
        let store = try TestCatalog()
        defer { store.remove() }
        let row = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: row.id).first)
        let end = await TechnicalRunner.run(
            jobID: "job", libraryID: row.id, items: [workItem(id: photo.id, path: "limite.heic", url: url)],
            catalog: store.catalog
        )
        XCTAssertEqual(end, .completed)
        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(stored.errorCode, "analysisBitmap")
        XCTAssertNotEqual(stored.errorText, TechnicalCopy.deepColorLimit)
        XCTAssertNil(stored.meanLuminance)
        XCTAssertNil(stored.analyzedWidth)
        XCTAssertNotEqual(produced.decision, .heifStill)
        XCTAssertEqual(
            TechnicalAutomaticRules.disposition(
                record: stored, catalogSize: stored.inputSize, catalogMTime: stored.inputMTime,
                fileSize: stored.inputSize, fileMTime: stored.inputMTime,
                acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "heic")
            ),
            .hold
        )
    }

    func testOrientationIsRecordedWhenTheTagIsWritten() throws {
        try requireEncoder()
        let url = library.url("tournee.heic")
        guard let written = HEICIndicatorFixtures.write(
            to: url, type: "public.heic", width: 32, height: 16, orientation: 6
        ) else { throw XCTSkip("L'encodeur HEIC n'a pas écrit l'orientation. Test ignoré par conception.") }
        guard case .tag(6) = written.orientation else {
            throw XCTSkip("L'étiquette 6 n'a pas été relue. Test d'orientation ignoré par conception, pas remplacé par un JPEG.")
        }
        let reading = try TechnicalReading.measure(file: url)
        XCTAssertEqual(reading.orientationTag, 6)
        XCTAssertTrue(reading.orientationApplied)
        XCTAssertEqual(reading.storedWidth, 32)
        XCTAssertEqual(reading.storedHeight, 16)
        XCTAssertEqual(reading.sourceWidth, 16)
        XCTAssertEqual(reading.sourceHeight, 32)
        XCTAssertEqual(reading.parameterID, TechnicalReading.heifParameterID)
    }

    func testASequenceIsRefusedWhenTheEncoderWritesOne() throws {
        try requireEncoder()
        let url = library.url("suite.heic")
        guard let written = HEICIndicatorFixtures.write(to: url, type: "public.heic", frames: 2), written.imageCount > 1
        else { throw XCTSkip("L'encodeur n'a pas produit une séquence HEIC. La politique refuse déjà un compte supérieur à un.") }
        XCTAssertThrowsError(try TechnicalReading.measure(file: url)) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .multipleImages)
            XCTAssertEqual(TechnicalFailureText.describe(.multipleImages).text, TechnicalCopy.multipleImagesLimit)
            XCTAssertFalse(TechnicalCopy.multipleImagesLimit.localizedCaseInsensitiveContains("séquence"))
        }
    }

    func testAQualifyingBitmapUsesTheExperimentedRenderIdentity() throws {
        try requireEncoder()
        guard AnalysisRenderPolicy.allowsCurrent else {
            throw XCTSkip("Cette branche du système n'est pas dans la liste essayée.")
        }
        let url = library.url("pq.heic")
        guard writeAnalysisCandidate(to: url) else {
            throw XCTSkip("L'encodeur n'a pas produit un HEIC temporaire dont l'en-tête est un candidat d'analyse.")
        }
        let before = try Data(contentsOf: url)
        let first = try TechnicalReading.measure(file: url)
        let second = try TechnicalReading.measure(file: url)
        XCTAssertEqual(try Data(contentsOf: url), before)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.parameterID, AnalysisRenderPolicy.parameterID)
        XCTAssertEqual(first.formulaID, TechnicalReading.formulaID)
        XCTAssertNotEqual(first.parameterID, TechnicalReading.heifParameterID)
        XCTAssertNotNil(first.laplacianVariance)
    }

    private func writeAnalysisCandidate(to url: URL) -> Bool {
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.itur_2100_PQ),
              let context = CGContext(
                data: nil, width: 32, height: 24, bitsPerComponent: 16, bytesPerRow: 0,
                space: space, bitmapInfo: info
              ),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil)
        else { return false }
        context.setFillColor(red: 0.2, green: 0.55, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 24))
        context.setFillColor(red: 0.8, green: 0.25, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 16, y: 0, width: 16, height: 24))
        guard let image = context.makeImage() else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination),
              HEICIndicatorFixtures.inspect(url)?.decision == .analysisCandidate
        else { return false }
        return true
    }

    func testAnAdaptedContainerIsNotReportedAsAVerifiedHEIF() throws {
        let source = try requireHEIC("source.heic")
        let adaptedURL = library.url("adapte.heif")
        let adapted = try XCTUnwrap(HEICIndicatorFixtures.writeAdaptedContainer(from: source, to: adaptedURL))
        let line = HEICFixtureLedger.line(
            kind: .adaptedContainer, produced: true, decoderType: adapted.typeIdentifier,
            decoderAcceptedStill: adapted.decision == .heifStill
        )
        XCTAssertFalse(line.verifiedEncoderHEIF)
        XCTAssertFalse(line.verifiedDevicePhoto)
        XCTAssertTrue(line.note.contains("pas un HEIF vérifié"))
        if adapted.decision == .heifStill {
            let reading = try TechnicalReading.measure(file: adaptedURL)
            XCTAssertEqual(reading.parameterID, TechnicalReading.heifParameterID)
            XCTAssertNotEqual(line.kind, .encoderHEIF)
        }
    }

    func testEncoderHEIFIsOnlyVerifiedWhenTheDecoderSaysSo() throws {
        try requireEncoder()
        let url = library.url("encodeur.heif")
        guard HEICIndicatorFixtures.encoderAvailable("public.heif"),
              let written = HEICIndicatorFixtures.write(to: url, type: "public.heif") else {
            let line = HEICFixtureLedger.line(kind: .encoderHEIF, produced: false, decoderType: nil, decoderAcceptedStill: false)
            XCTAssertFalse(line.verifiedEncoderHEIF)
            XCTAssertTrue(line.note.contains("non produit"))
            throw XCTSkip("L'encodeur n'a pas produit de HEIF. Le HEIC synthétique ne le remplace pas.")
        }
        let verified = written.typeIdentifier == "public.heif"
        let line = HEICFixtureLedger.line(
            kind: .encoderHEIF, produced: verified, decoderType: written.typeIdentifier,
            decoderAcceptedStill: written.decision == .heifStill
        )
        XCTAssertEqual(line.verifiedEncoderHEIF, verified)
        XCTAssertFalse(line.verifiedDevicePhoto)
        if verified {
            let reading = try TechnicalReading.measure(file: url)
            XCTAssertEqual(reading.parameterID, TechnicalReading.heifParameterID)
            XCTAssertEqual(reading.formulaID, TechnicalReading.formulaID)
        }
    }

    func testAHeicReadingPersistsAndLeavesTheDecisionUntouched() async throws {
        let url = try requireHEIC("ordinaire.heic", shade: 0.4)
        let store = try TestCatalog()
        defer { store.remove() }
        let row = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: row.id).first)
        try store.catalog.setDecision(.keep, forPhoto: photo.id, at: Date(timeIntervalSince1970: 50))
        let decisions = try store.rawDecisionRows()
        let members = try store.rawQuery("SELECT * FROM cull_member")
        let end = await TechnicalRunner.run(
            jobID: "job", libraryID: row.id, items: [workItem(id: photo.id, path: "ordinaire.heic", url: url)],
            catalog: store.catalog
        )
        XCTAssertEqual(end, .completed)
        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(stored.state, .ready)
        XCTAssertEqual(stored.formulaID, TechnicalReading.formulaID)
        XCTAssertEqual(stored.parameterID, TechnicalReading.heifParameterID)
        XCTAssertNotNil(stored.laplacianVariance)
        XCTAssertNotNil(stored.meanLuminance)
        XCTAssertNotNil(stored.shadowProportion)
        XCTAssertNotNil(stored.highlightProportion)
        XCTAssertNil(stored.errorCode)
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_member"), members)
        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.technicalReading(forPhoto: photo.id), stored)
    }

    func testAChangedHeicFileIsNoLongerShownAsCurrent() async throws {
        let url = try requireHEIC("ordinaire.heic")
        let store = try TestCatalog()
        defer { store.remove() }
        let row = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: row.id).first)
        let item = workItem(id: photo.id, path: "ordinaire.heic", url: url)
        _ = await TechnicalRunner.run(jobID: "job", libraryID: row.id, items: [item], catalog: store.catalog)
        let stored = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        let stale = TechnicalPresentationBuilder.make(
            record: stored, waiting: false, fileSize: stored.inputSize + 1, fileMTime: stored.inputMTime
        )
        XCTAssertEqual(stale.lines, [TechnicalCopy.stale])
        XCTAssertFalse(stale.showsNumbers)
        XCTAssertTrue(stale.rows.isEmpty)
        var changed = item
        changed.byteSize += 8
        _ = await TechnicalRunner.run(jobID: "next", libraryID: row.id, items: [changed], catalog: store.catalog)
        let replaced = try XCTUnwrap(store.catalog.technicalReading(forPhoto: photo.id))
        XCTAssertEqual(replaced.errorCode, "changed")
        XCTAssertNil(replaced.meanLuminance)
    }

    func testReadingAHeicDoesNotChangeItsBytes() throws {
        let url = try requireHEIC("stable.heic")
        let before = SHA256.hash(data: try Data(contentsOf: url))
        _ = try TechnicalReading.measure(file: url)
        XCTAssertEqual(SHA256.hash(data: try Data(contentsOf: url)), before)
    }

    func testTheDemoScriptRefusesAFolderOutsideTemporaryDirectories() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = root.appendingPathComponent("Scripts/demo-heic-indicators.sh")
        let source = try String(contentsOf: script, encoding: .utf8)
        XCTAssertFalse(source.contains("rm -rf"))
        XCTAssertFalse(source.contains("rm -fr"))
        XCTAssertFalse(source.contains("/Applications"))
        let refused = root.appendingPathComponent("heic-demo-must-not-exist-\(UUID().uuidString)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path, refused.path]
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        XCTAssertNotEqual(process.terminationStatus, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: refused.path))
    }

    private func requireEncoder() throws {
        guard HEICIndicatorFixtures.encoderAvailable() else {
            throw XCTSkip("Encodeur HEIC absent. Test ignoré par conception. Rien n'est téléchargé.")
        }
    }

    private func requireHEIC(_ name: String, shade: Double = 0.5) throws -> URL {
        try requireEncoder()
        let url = library.url(name)
        guard HEICIndicatorFixtures.write(to: url, type: "public.heic", shade: shade) != nil else {
            throw XCTSkip("L'écriture HEIC a échoué. Test ignoré par conception.")
        }
        return url
    }

    private func requireJPEG(_ name: String) throws -> URL {
        try library.addImage(name, format: .jpeg, width: 32, height: 24, shade: 0.5)
    }

    private func requirePNG(_ name: String) throws -> URL {
        try library.addImage(name, format: .png, width: 32, height: 24, shade: 0.5)
    }

    private func workItem(id: Int64, path: String, url: URL) -> TechnicalWorkItem {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return TechnicalWorkItem(
            assetID: id, relativePath: path, fileURL: url,
            byteSize: Int64(values?.fileSize ?? 0),
            modifiedAt: values?.contentModificationDate?.timeIntervalSince1970 ?? 0
        )
    }
}
