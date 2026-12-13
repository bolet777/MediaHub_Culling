import CoreGraphics
import CullingCore
import CullingTestSupport
@testable import CullingMedia
import ImageIO
import XCTest

final class TechnicalAdmissionTests: XCTestCase {
    func testAnEightBitStillHeicOrHeifIsAdmittedAndASequenceIsNot() {
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.heic")), .heifStill)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.heif")), .heifStill)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.heic", count: 2)), .multipleImages)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.heics")), .unsupported)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.avif")), .unsupported)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.tiff")), .unsupported)
    }

    func testDeepColorAndUndeterminedAreNotSilentAbsences() {
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .bits(10))), .analysisCandidate)
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .bits(16))), .analysisCandidate)
        XCTAssertEqual(TechnicalAdmission.decide(facts(gainMap: .present)), .analysisCandidate)
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .bits(16), gainMap: .undetermined)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .propertyAbsent)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .bits(8), gainMap: .notReported)), .heifStill)
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .unreadable)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(depth: .bits(4))), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(gainMap: .undetermined)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(orientation: .unreadable)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: nil)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: nil, readiness: .notComplete)), .unreadable)
        XCTAssertEqual(TechnicalAdmission.decide(facts(readiness: .notComplete)), .unreadable)
        XCTAssertEqual(TechnicalAdmission.decide(facts(hasPixelSize: false)), .unreadable)
        XCTAssertEqual(TechnicalAdmission.decide(facts(count: 0)), .unreadable)
    }

    func testAMissingDepthKeyOnHeicOrHeifIsUndeterminedAndStoresNoAdmission() {
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.heic", depth: .propertyAbsent)), .undetermined)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.heif", depth: .propertyAbsent)), .undetermined)
        XCTAssertEqual(
            TechnicalAdmission.decide(facts(type: "public.heic", depth: .propertyAbsent, gainMap: .notReported)),
            .undetermined
        )
        XCTAssertEqual(
            TechnicalAdmission.decide(facts(type: "public.heic", depth: .propertyAbsent, gainMap: .present)),
            .undetermined
        )
        XCTAssertEqual(
            TechnicalAdmission.decide(facts(type: "public.heic", depth: .bits(8), gainMap: .notReported)),
            .heifStill
        )
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.jpeg", depth: .propertyAbsent)), .jpegPNG)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.png", depth: .propertyAbsent)), .jpegPNG)
    }

    func testJpegAndPngStayOnTheirPathWhateverTheDepthOrGainMap() {
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.jpeg", depth: .bits(16), gainMap: .present)), .jpegPNG)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.png", count: 2, depth: .unreadable, readiness: .notComplete)), .jpegPNG)
        XCTAssertEqual(TechnicalAdmission.decide(facts(type: "public.jpeg", orientation: .unreadable)), .jpegPNG)
    }

    func testADecodedChannelAboveEightBitsRefusesBeforeTheSRGBDrawing() throws {
        let eight = try XCTUnwrap(bitmap(bits: 8))
        XCTAssertNil(TechnicalAdmission.refusalAfterDecode(eight))
        let sixteen = try XCTUnwrap(bitmap(bits: 16))
        XCTAssertEqual(TechnicalAdmission.refusalAfterDecode(sixteen), .deepColor)
    }

    func testASwappedOrientationMustMatchTheThumbnailShape() {
        XCTAssertTrue(TechnicalAdmission.thumbnailFollowsOrientation(
            storedWidth: 32, storedHeight: 16, tag: 6, thumbnailWidth: 16, thumbnailHeight: 32
        ))
        XCTAssertFalse(TechnicalAdmission.thumbnailFollowsOrientation(
            storedWidth: 32, storedHeight: 16, tag: 6, thumbnailWidth: 32, thumbnailHeight: 16
        ))
        XCTAssertTrue(TechnicalAdmission.thumbnailFollowsOrientation(
            storedWidth: 32, storedHeight: 16, tag: 1, thumbnailWidth: 32, thumbnailHeight: 16
        ))
    }

    func testTheRenderPolicyNamesOnlyTheExperimentedSystemBranch() {
        let tried = OperatingSystemVersion(majorVersion: 26, minorVersion: 7, patchVersion: 3)
        XCTAssertTrue(AnalysisRenderPolicy.allows(tried))
        XCTAssertFalse(AnalysisRenderPolicy.allows(OperatingSystemVersion(majorVersion: 14, minorVersion: 0, patchVersion: 0)))
        XCTAssertFalse(AnalysisRenderPolicy.allows(OperatingSystemVersion(majorVersion: 26, minorVersion: 7, patchVersion: 2)))
        let identifier = AnalysisRenderPolicy.parameterID(for: tried)
        XCTAssertEqual(
            identifier,
            "srgb8-white-matte-exif-long-edge-1600-imageio-thumb-decode-to-sdr-luma-on-cg-srgb8-heif-r2-macos-26.7.3"
        )
        XCTAssertNotEqual(identifier, TechnicalReading.heifParameterID)
        XCTAssertEqual(TechnicalReading.formulaID, "culling-swift/laplacian-interior-4/mean-shadow29-highlight225")
        XCTAssertTrue(AnalysisRenderPolicy.isRenderIdentifier(identifier))
        XCTAssertFalse(AnalysisRenderPolicy.isRenderIdentifier(TechnicalReading.heifParameterID))
        let options = AnalysisRenderPolicy.thumbnailOptions()
        XCTAssertEqual(options[kCGImageSourceDecodeRequest] as? String, kCGImageSourceDecodeToSDR as String)
        XCTAssertEqual(options[kCGImageSourceShouldAllowFloat] as? Bool, false)
        XCTAssertEqual(options[kCGImageSourceCreateThumbnailWithTransform] as? Bool, true)
        XCTAssertEqual(options[kCGImageSourceCreateThumbnailFromImageAlways] as? Bool, true)
        XCTAssertEqual(options[kCGImageSourceShouldCacheImmediately] as? Bool, true)
        XCTAssertEqual(options[kCGImageSourceThumbnailMaxPixelSize] as? Int, 1600)
        if #available(macOS 15, *) {
            XCTAssertEqual(options[kCGImageSourceGenerateImageSpecificLumaScaling] as? Bool, true)
        }
    }

    func testTheLedgerDoesNotCallAnAdaptedContainerOrADeviceFileVerified() {
        let adapted = HEICFixtureLedger.line(
            kind: .adaptedContainer, produced: true, decoderType: "public.heif", decoderAcceptedStill: true
        )
        XCTAssertTrue(adapted.decoderAcceptedStill)
        XCTAssertFalse(adapted.verifiedEncoderHEIF)
        XCTAssertFalse(adapted.verifiedDevicePhoto)
        XCTAssertTrue(adapted.note.contains("pas un HEIF vérifié"))

        let device = HEICFixtureLedger.line(
            kind: .deviceNotUsed, produced: false, decoderType: nil, decoderAcceptedStill: false
        )
        XCTAssertFalse(device.verifiedDevicePhoto)
        XCTAssertTrue(device.note.contains("Aucun fichier d'iPhone"))

        let synthetic = HEICFixtureLedger.line(
            kind: .syntheticHEIC, produced: true, decoderType: "public.heic", decoderAcceptedStill: true
        )
        XCTAssertFalse(synthetic.verifiedEncoderHEIF)
        XCTAssertFalse(synthetic.verifiedDevicePhoto)
        XCTAssertTrue(synthetic.note.contains("pas une photo d'iPhone"))

        let missingHEIF = HEICFixtureLedger.line(
            kind: .encoderHEIF, produced: true, decoderType: "public.heic", decoderAcceptedStill: true
        )
        XCTAssertFalse(missingHEIF.verifiedEncoderHEIF)
    }

    func testDeepColorAndUndeterminedAreVisibleWithoutDetailsAndAreNotTheGenericFailure() {
        let deep = presentation(code: "deepColor", text: TechnicalCopy.deepColorLimit)
        XCTAssertEqual(deep.lines, [TechnicalCopy.deepColorLimit])
        XCTAssertTrue(deep.details.isEmpty)
        XCTAssertFalse(deep.showsNumbers)
        XCTAssertFalse(deep.lines.joined().contains(TechnicalCopy.failedLead))

        let unknown = presentation(code: "undetermined", text: TechnicalCopy.undeterminedLimit)
        XCTAssertEqual(unknown.lines, [TechnicalCopy.undeterminedLimit])
        XCTAssertTrue(unknown.details.isEmpty)
        XCTAssertFalse(unknown.showsNumbers)

        var heif = readyRecord(parameterID: TechnicalReading.heifParameterID)
        let shown = TechnicalPresentationBuilder.make(record: heif, waiting: false, fileSize: 10, fileMTime: 1)
        XCTAssertTrue(shown.showsNumbers)
        XCTAssertEqual(shown.lines, [])
        XCTAssertTrue(shown.details.contains(TechnicalCopy.parameters(TechnicalReading.heifParameterID)))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.formula(TechnicalReading.formulaID)))
        XCTAssertTrue(shown.details.contains(TechnicalCopy.heifNotJpeg))
        XCTAssertFalse(shown.details.joined(separator: "\n").contains("sur 10"))

        let renderID = AnalysisRenderPolicy.parameterID(for: OperatingSystemVersion(majorVersion: 26, minorVersion: 7, patchVersion: 3))
        let render = TechnicalPresentationBuilder.make(
            record: readyRecord(parameterID: renderID), waiting: false, fileSize: 10, fileMTime: 1
        )
        XCTAssertTrue(render.showsNumbers)
        XCTAssertTrue(render.details.contains(TechnicalCopy.heifNotJpeg))
        XCTAssertTrue(render.details.contains(TechnicalCopy.analysisRenderScope))
        XCTAssertTrue(render.details.contains(TechnicalCopy.parameters(renderID)))
        XCTAssertFalse(render.details.joined(separator: "\n").localizedCaseInsensitiveContains("non appliquée"))

        let container = presentation(code: "multipleImages", text: TechnicalCopy.multipleImagesLimit)
        XCTAssertEqual(container.lines, [TechnicalCopy.multipleImagesLimit])
        XCTAssertFalse(container.lines.joined().localizedCaseInsensitiveContains("séquence"))
        XCTAssertFalse(container.showsNumbers)

        let bitmapRefusal = TechnicalFailureText.describe(.analysisBitmap(announcedBits: 16, gainMapNoted: true))
        XCTAssertEqual(bitmapRefusal.code, "analysisBitmap")
        XCTAssertEqual(bitmapRefusal.payload, "16|1")
        XCTAssertTrue(TechnicalCopy.analysisBitmapText(announcedBits: 16).contains("16 bits"))
        XCTAssertTrue(TechnicalCopy.withGainNote(TechnicalCopy.analysisBitmapText(announcedBits: 16), noted: true).contains(TechnicalCopy.gainMapNotSoleRefusal))
        let branch = TechnicalFailureText.describe(.systemBranch)
        XCTAssertEqual(branch.code, "systemBranch")
        XCTAssertNil(branch.payload)
        XCTAssertEqual(TechnicalFailureText.describe(.multipleImages).code, "multipleImages")

        heif.parameterID = TechnicalReading.parameterID
        let jpeg = TechnicalPresentationBuilder.make(record: heif, waiting: false, fileSize: 10, fileMTime: 1)
        XCTAssertFalse(jpeg.details.contains(TechnicalCopy.heifNotJpeg))

        XCTAssertTrue(TechnicalJobRules.differentConditions(
            (TechnicalReading.formulaID, TechnicalReading.heifParameterID),
            (TechnicalReading.formulaID, TechnicalReading.parameterID)
        ))
        XCTAssertTrue(TechnicalJobRules.differentConditions(
            (TechnicalReading.formulaID, TechnicalReading.heifParameterID),
            (TechnicalReading.formulaID, TechnicalReading.reducedParameterID)
        ))
        XCTAssertFalse(TechnicalJobRules.differentConditions(
            (TechnicalReading.formulaID, TechnicalReading.heifParameterID),
            (TechnicalReading.formulaID, TechnicalReading.heifParameterID)
        ))
        XCTAssertTrue(TechnicalJobRules.differentConditions(
            (TechnicalReading.formulaID, TechnicalReading.heifParameterID),
            (TechnicalReading.formulaID, renderID)
        ))
        let corpus = (
            deep.lines + unknown.lines + shown.details + render.details + container.lines
                + [
                    TechnicalCopy.analysisBitmapText(announcedBits: 16),
                    TechnicalCopy.systemBranchLimit,
                    TechnicalCopy.heifNotJpeg,
                    TechnicalCopy.analysisRenderScope,
                ]
        ).joined(separator: "\n").lowercased()
        for word in TechnicalCopy.forbiddenWords {
            XCTAssertFalse(corpus.contains(word), word)
        }
    }

    private func facts(
        type: String? = "public.heic", count: Int? = 1,
        depth: TechnicalAdmission.Depth = .bits(8),
        gainMap: TechnicalAdmission.GainMap = .notReported,
        orientation: TechnicalAdmission.Orientation = .propertyAbsent,
        hasPixelSize: Bool = true,
        readiness: TechnicalAdmission.Readiness = .complete
    ) -> TechnicalAdmission.Facts {
        TechnicalAdmission.Facts(
            imageCount: count, typeIdentifier: type, depth: depth, gainMap: gainMap,
            orientation: orientation, hasPixelSize: hasPixelSize, readiness: readiness
        )
    }

    private func bitmap(bits: Int) -> CGImage? {
        let info: UInt32 = bits > 8
            ? CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            : CGImageAlphaInfo.noneSkipLast.rawValue
        let context = CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: bits, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info
        )
        context?.setFillColor(gray: 0.4, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        return context?.makeImage()
    }

    private func readyRecord(parameterID: String) -> TechnicalRecord {
        TechnicalRecord(
            assetID: 1, libraryID: 1, state: .ready, laplacianVariance: 1,
            meanLuminance: 0.5, shadowProportion: 0, highlightProportion: 0,
            formulaID: TechnicalReading.formulaID, parameterID: parameterID,
            storedWidth: 32, storedHeight: 24, sourceWidth: 32, sourceHeight: 24,
            analyzedWidth: 32, analyzedHeight: 24, orientationTag: 1, orientationApplied: false,
            computedAt: Date(timeIntervalSince1970: 1), jobID: "j", inputSize: 10, inputMTime: 1,
            relativePath: "a.heic", errorCode: nil, errorText: nil
        )
    }

    private func presentation(code: String, text: String) -> TechnicalPresentation {
        var record = readyRecord(parameterID: TechnicalReading.parameterID)
        record.state = .failed
        record.laplacianVariance = nil
        record.meanLuminance = nil
        record.shadowProportion = nil
        record.highlightProportion = nil
        record.analyzedWidth = nil
        record.analyzedHeight = nil
        record.storedWidth = nil
        record.storedHeight = nil
        record.sourceWidth = nil
        record.sourceHeight = nil
        record.errorCode = code
        record.errorText = text
        return TechnicalPresentationBuilder.make(record: record, waiting: false, fileSize: 10, fileMTime: 1)
    }
}
