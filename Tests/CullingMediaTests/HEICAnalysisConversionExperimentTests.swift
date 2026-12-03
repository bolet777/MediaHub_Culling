import CryptoKit
import CullingCore
import CullingTestSupport
@testable import CullingMedia
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import XCTest

/// Sonde slice 016. Fixtures temporaires seulement. Aucune écriture de catalogue, aucune photo personnelle.
/// Un cas que l'encodeur ne produit pas reste non vérifié : il n'est pas remplacé par une autre fixture.
final class HEICAnalysisConversionExperimentTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        library = try TemporaryLibrary(prefix: "culling-016-probe")
    }

    override func tearDown() {
        library.remove()
    }

    func testTheRequestNamesSDRPrimaryImageAndDisablesThePlannedCorrections() throws {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        note("SYSTEM \(version.majorVersion).\(version.minorVersion).\(version.patchVersion) \(ProcessInfo.processInfo.operatingSystemVersionString)")
        let options = AnalysisConversion.options
        XCTAssertTrue(options.decodeRequestSDR)
        XCTAssertFalse(options.allowFloat)
        XCTAssertFalse(options.hdrExpansionRequested)
        XCTAssertFalse(options.gainMapApplied)
        XCTAssertFalse(AnalysisConversion.gainMapApplied)
        XCTAssertTrue(options.usesPrimaryImageIndex)
        XCTAssertEqual(AnalysisConversion.formulaID, TechnicalReading.formulaID)
        if version.majorVersion >= 15 {
            XCTAssertEqual(options.lumaCorrection, .off)
            XCTAssertEqual(ParameterIdentity.value, ParameterIdentity.lumaOff)
        } else {
            XCTAssertEqual(options.lumaCorrection, .unavailable)
            XCTAssertEqual(ParameterIdentity.value, ParameterIdentity.lumaUnavailable)
        }
        let dictionary = AnalysisConversion.thumbnailDictionary()
        XCTAssertEqual(string(dictionary[kCGImageSourceDecodeRequest]), kCGImageSourceDecodeToSDR as String)
        XCTAssertNotEqual(string(dictionary[kCGImageSourceDecodeRequest]), kCGImageSourceDecodeToHDR as String)
        XCTAssertEqual(bool(dictionary[kCGImageSourceShouldAllowFloat]), false)
        XCTAssertEqual(bool(dictionary[kCGImageSourceCreateThumbnailWithTransform]), true)
        XCTAssertEqual(dictionary[kCGImageSourceThumbnailMaxPixelSize] as? Int, TechnicalReading.longEdge)
        if #available(macOS 15, *) {
            XCTAssertEqual(bool(dictionary[kCGImageSourceGenerateImageSpecificLumaScaling]), false)
        } else {
            note("OPTIONS clé de luminance absente de cette exécution")
        }
        let keys = Set(dictionary.keys.map { $0 as String })
        XCTAssertFalse(keys.contains("kCIImageExpandToHDR"))
        XCTAssertFalse(keys.contains(kCGImageSourceDecodeToHDR as String))
        let source = try probeSource()
        XCTAssertFalse(source.contains("import CoreImage"))
        XCTAssertFalse(source.contains("imageByApplyingGainMap"))
        XCTAssertFalse(source.contains("kCIImageExpandToHDR"))
        XCTAssertFalse(source.contains("kCIImageToneMapHDRtoSDR"))
        XCTAssertFalse(source.contains("CIToneMapHeadroom"))
        XCTAssertFalse(source.contains("CISystemToneMap"))
        XCTAssertTrue(TechnicalJobRules.differentConditions(
            (AnalysisConversion.formulaID, ParameterIdentity.value),
            (TechnicalReading.formulaID, TechnicalReading.heifParameterID)
        ))
        XCTAssertNotEqual(ParameterIdentity.value, TechnicalReading.parameterID)
        XCTAssertNotEqual(ParameterIdentity.value, TechnicalReading.reducedParameterID)
        XCTAssertNotEqual(ParameterIdentity.value, TechnicalReading.heifParameterID)
        note("OPTIONS sdr=demandé float=refusé hdrExpansion=non-demandé luma=\(options.lumaCorrection.rawValue) identity=\(ParameterIdentity.value) gainMapApplied=demande-fausse")
    }

    func testRepeatedProbesMatchAndLeaveTheFileBytesUntouched() throws {
        try requireEncoder()
        let url = library.url("profondeur.heic")
        guard writeDepth(to: url, width: 64, height: 48) != nil else {
            note("CRITERE1 accepted=false raison=aucune profondeur synthétique supérieure à 8 bits")
            throw XCTSkip("L'encodeur n'a pas annoncé une profondeur supérieure à 8 bits. Le critère 1 n'a pas de fixture acceptée.")
        }
        let before = try digest(url)
        let first = AnalysisConversion.probe(file: url)
        let second = AnalysisConversion.probe(file: url)
        XCTAssertEqual(try digest(url), before)
        XCTAssertTrue(first.bytesUnchanged)
        XCTAssertTrue(second.bytesUnchanged)
        XCTAssertEqual(first.output, second.output)
        XCTAssertEqual(first.refusal, second.refusal)
        XCTAssertEqual(first.specimen, "synthétique")
        XCTAssertFalse(first.devicePhotoVerified)
        XCTAssertFalse(first.gainMapApplied)
        XCTAssertEqual(first.primaryIndex, second.primaryIndex)
        if let output = first.output {
            XCTAssertEqual(output.parameterIdentity, ParameterIdentity.value)
            XCTAssertEqual(output.indicators.formulaID, AnalysisConversion.formulaID)
            XCTAssertEqual(output.indicators.parameterID, ParameterIdentity.value)
            XCTAssertNotNil(output.indicators.laplacianVariance)
            XCTAssertEqual(first.decodedIndex, first.primaryIndex)
            XCTAssertEqual(first.gainMap, .notReported)
            XCTAssertEqual(first.thumbnail?.acceptsAnalysisImage, true)
            XCTAssertEqual(first.primaryImage?.acceptsAnalysisImage, true)
            note("CRITERE1 accepted=true \(numbers(output.indicators)) primary=\(first.primaryIndex ?? -1)")
            note("BITMAP vignette \(describe(first.thumbnail))")
            note("BITMAP primaire \(describe(first.primaryImage))")
        } else {
            note("CRITERE1 accepted=false refusal=\(String(describing: first.refusal)) depth=\(describe(first.depth))")
            note("BITMAP vignette \(describe(first.thumbnail))")
            note("BITMAP primaire \(describe(first.primaryImage))")
        }
    }

    func testADepthAboveEightFollowsTheBitmapNotTheOldEncoderNote() throws {
        try requireEncoder()
        let sixteen = try XCTUnwrap(makeBitmap(bits: 16, float: false, spaceName: CGColorSpace.sRGB))
        let sixteenFacts = AnalysisConversion.bitmapObservation(sixteen)
        XCTAssertGreaterThan(sixteenFacts.bitsPerComponent, 8)
        XCTAssertFalse(AnalysisConversion.acceptsAnalysisImage(sixteen))
        note("BITMAP memoire-16 \(describe(sixteenFacts)) fichier=non")
        if let floating = makeBitmap(bits: 16, float: true, spaceName: CGColorSpace.sRGB) {
            let facts = AnalysisConversion.bitmapObservation(floating)
            XCTAssertTrue(facts.floatComponents)
            XCTAssertFalse(AnalysisConversion.acceptsAnalysisImage(floating))
            note("BITMAP memoire-flottant \(describe(facts)) fichier=non")
        } else {
            note("BITMAP memoire-flottant produit=false")
        }

        let url = library.url("dix.heic")
        guard let written = writeDepth(to: url, width: 64, height: 48) else {
            note("PROFONDEUR fichier=non-produit. Le constat d'encodeur de la slice 014 n'ouvre rien.")
            throw XCTSkip("Aucune profondeur synthétique supérieure à 8 bits. Ce n'est pas un 10 bits d'appareil.")
        }
        let probe = AnalysisConversion.probe(file: url)
        let baseline = AnalysisConversion.observeDecodedImage(of: url, slot: .primary, options: .existingThumbnail)
        let requested = AnalysisConversion.observeDecodedImage(of: url, slot: .primary, options: .v1)
        let baselineThumb = AnalysisConversion.observeDecodedImage(of: url, slot: .thumbnail, options: .existingThumbnail)
        let requestedThumb = AnalysisConversion.observeDecodedImage(of: url, slot: .thumbnail, options: .v1)
        note("PROFONDEUR annoncée=\(describe(written.depth)) gain=\(describe(written.gainMap)) decision=\(written.decision)")
        note("DEMANDE sdr primaire \(describe(requested.bitmap))")
        note("DEFAUT primaire \(describe(baseline.bitmap))")
        note("DEMANDE sdr vignette \(describe(requestedThumb.bitmap))")
        note("DEFAUT vignette \(describe(baselineThumb.bitmap))")
        let thumbnailAccepts = probe.thumbnail?.acceptsAnalysisImage == true
        let primaryAccepts = probe.primaryImage?.acceptsAnalysisImage == true
        if thumbnailAccepts && primaryAccepts {
            XCTAssertNotNil(probe.output)
            note("CRITERE2 les deux bitmaps sont en 8 bits sans flottant ni Rec.2100. Les nombres viennent de cette observation, pas du constat d'encodeur de la slice 014.")
        } else {
            XCTAssertNil(probe.output)
            note("CRITERE5 bitmap d'analyse non obtenu. Nombres absents. Le constat d'encodeur de la slice 014 n'ouvre pas la classe.")
        }
        XCTAssertNotEqual(probe.refusal, .notProposed)
        XCTAssertTrue(probe.bytesUnchanged)
    }

    func testGainMapIsObservedSeparatelyAndDoesNotOpenNumbers() throws {
        try requireEncoder()
        let url = library.url("carte.heic")
        let hdr = HEICIndicatorFixtures.write(to: url, type: "public.heic", attachGainMap: true)
        var produced = hdr?.gainMap == .present ? hdr : nil
        if produced == nil {
            try? FileManager.default.removeItem(at: url)
            produced = writeAuxiliary(to: url, type: kCGImageAuxiliaryDataTypeHDRGainMap)
        }
        if produced == nil, #available(macOS 15, *) {
            try? FileManager.default.removeItem(at: url)
            produced = writeAuxiliary(to: url, type: kCGImageAuxiliaryDataTypeISOGainMap)
        }
        guard let produced, produced.gainMap == .present else {
            try? FileManager.default.removeItem(at: url)
            note("CARTE produced=false. Classe non ouverte. Application non observée. Ce n'est pas une carte d'appareil.")
            let policy = AnalysisConversion.proposal(for: facts(depth: .bits(8), gain: .present))
            XCTAssertEqual(policy, .gainMapPresentNoNumbers)
            throw XCTSkip("L'encodeur n'a pas écrit de carte de gain lisible. La classe reste fermée.")
        }
        let before = try digest(url)
        let probe = AnalysisConversion.probe(file: url)
        let comparison = AnalysisConversion.compareLumaScaling(of: url)
        XCTAssertEqual(try digest(url), before)
        XCTAssertNil(probe.output)
        XCTAssertEqual(probe.refusal, .gainMapNotOpened)
        XCTAssertFalse(probe.gainMapApplied)
        XCTAssertEqual(probe.gainMap, .present)
        if probe.auxiliaryReadableAfterDecode == false {
            XCTFail("une carte écrite n'est plus lisible comme auxiliaire après le décodage SDR")
        }
        note("CARTE produced=true auxiliaryAfter=\(String(describing: probe.auxiliaryReadableAfterDecode)) lumaPropertiesDiffer=\(String(describing: comparison?.propertiesDiffer))")
        note("CARTE demande gainMapApplied=false. La lisibilité auxiliaire ne démontre pas que le décodeur n'a pas utilisé la carte.")
        if comparison?.propertiesDiffer == false {
            note("CARTE les propriétés des deux vignettes sont identiques : observation insuffisante pour conclure à une absence d'application")
        } else if comparison?.propertiesDiffer == true {
            note("CARTE l'option de luminance change des propriétés du bitmap. Cela ne nomme pas la carte comme non appliquée.")
        }
        XCTAssertTrue(probe.bytesUnchanged)
    }

    func testHDRIsNotInferredFromDepthOrWideGamut() throws {
        try requireEncoder()
        for attempt in hdrAttempts {
            let url = library.url(attempt.name)
            guard let written = writeColor(to: url, spaceName: attempt.space, bits: attempt.bits, float: attempt.float) else {
                note("HDR tentative=\(attempt.name) ecriture=echouee")
                continue
            }
            let before = try digest(url)
            let probe = AnalysisConversion.probe(file: url)
            let again = AnalysisConversion.probe(file: url)
            let primary = AnalysisConversion.observeDecodedImage(of: url, slot: .primary, options: .v1)
            let baseline = AnalysisConversion.observeDecodedImage(of: url, slot: .primary, options: .existingThumbnail)
            let sdrIsHDR = primary.bitmap?.rec2100 == true || primary.bitmap?.pq == true || primary.bitmap?.hlg == true
            let baselineIsHDR = baseline.bitmap?.rec2100 == true || baseline.bitmap?.pq == true || baseline.bitmap?.hlg == true
            note("HDR tentative=\(attempt.name) depth=\(describe(written.depth)) gain=\(describe(written.gainMap)) decision=\(written.decision) refusal=\(String(describing: probe.refusal)) nombres=\(probe.output != nil)")
            note("HDR tentative=\(attempt.name) demande \(describe(primary.bitmap))")
            note("HDR tentative=\(attempt.name) défaut \(describe(baseline.bitmap))")
            note("HDR tentative=\(attempt.name) sonde-vignette \(describe(probe.thumbnail)) sonde-primaire \(describe(probe.primaryImage))")
            XCTAssertEqual(try digest(url), before)
            XCTAssertEqual(probe.output, again.output)
            XCTAssertTrue(probe.bytesUnchanged)
            XCTAssertFalse(probe.gainMapApplied)
            if let output = probe.output {
                XCTAssertEqual(probe.thumbnail?.acceptsAnalysisImage, true)
                XCTAssertEqual(probe.primaryImage?.acceptsAnalysisImage, true)
                XCTAssertEqual(output.parameterIdentity, ParameterIdentity.value)
                note("HDR tentative=\(attempt.name) NOMBRES \(numbers(output.indicators)) identity=\(output.parameterIdentity). Ils décrivent le bitmap SDR, pas la scène du décodage par défaut.")
            }
            if sdrIsHDR {
                XCTAssertNil(probe.output)
                note("HDR tentative=\(attempt.name) le bitmap demandé en SDR reste en plage HDR. Aucun nombre.")
            } else if baselineIsHDR {
                note("HDR tentative=\(attempt.name) le décodage déjà livré est en plage HDR. La demande SDR obtient un autre bitmap. Fichier synthétique, pas une photo d'appareil.")
            } else if probe.refusal == .notProposed {
                note("HDR tentative=\(attempt.name) ni l'un ni l'autre n'annonce Rec.2100. La sonde ne décode pas ce fichier déjà admis.")
            } else {
                note("HDR tentative=\(attempt.name) aucune plage HDR observée. Ce n'est pas un fichier HDR.")
            }
            try? FileManager.default.removeItem(at: url)
        }
        if let p3 = makeBitmap(bits: 8, float: false, spaceName: CGColorSpace.displayP3) {
            let facts = AnalysisConversion.bitmapObservation(p3)
            note("GAMUT memoire-display-p3 \(describe(facts)) fichier=non")
            if !facts.rec2100, !facts.pq, !facts.hlg, facts.bitsPerComponent == 8, !facts.floatComponents {
                XCTAssertTrue(facts.acceptsAnalysisImage)
                XCTAssertTrue(facts.wideGamut)
            }
        } else {
            note("GAMUT memoire-display-p3 produit=false")
        }
        if let pq = makeBitmap(bits: 16, float: false, spaceName: CGColorSpace.itur_2100_PQ) {
            let facts = AnalysisConversion.bitmapObservation(pq)
            note("HDR memoire-pq \(describe(facts)) fichier=non")
            if facts.rec2100 || facts.pq || facts.hlg {
                XCTAssertFalse(AnalysisConversion.acceptsAnalysisImage(pq))
            } else {
                note("HDR memoire-pq le transfert Rec.2100 n'est pas rapporté par Core Graphics sur cette image")
            }
        } else {
            note("HDR memoire-pq produit=false")
        }
        let depthURL = library.url("profondeur-seule.heic")
        if let depth = writeDepth(to: depthURL, width: 48, height: 32), depth.gainMap != .present {
            let primary = AnalysisConversion.observeDecodedImage(of: depthURL, slot: .primary, options: .v1)
            let hdr = primary.bitmap?.rec2100 == true || primary.bitmap?.pq == true || primary.bitmap?.hlg == true
            note("HDR profondeur-seule annoncée=\(describe(depth.depth)) plageHDR=\(hdr). Une profondeur supérieure à 8 bits n'est pas appelée HDR pour cette seule raison.")
            XCTAssertFalse(hdr)
        } else {
            note("HDR profondeur-seule fichier=non-produit")
        }
    }

    func testIndeterminateFactsAndUnreadableFilesProduceNoNumbers() throws {
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(depth: .propertyAbsent)), .noNumbers(.undetermined))
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(depth: .unreadable)), .noNumbers(.undetermined))
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(depth: .bits(8), gain: .undetermined)), .noNumbers(.undetermined))
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(depth: .bits(10), gain: .undetermined)), .noNumbers(.undetermined))
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(depth: .bits(10), gain: .present)), .gainMapPresentNoNumbers)
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(depth: .bits(8), gain: .notReported)), .notProposed)
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(type: "public.jpeg", depth: .bits(16))), .notProposed)
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(count: 2)), .noNumbers(.sequence))
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(type: nil)), .noNumbers(.undetermined))
        XCTAssertEqual(
            AnalysisConversion.proposal(for: facts(readiness: .notComplete)),
            .noNumbers(.unreadable)
        )
        XCTAssertEqual(AnalysisConversion.proposal(for: facts(orientation: .unreadable)), .noNumbers(.undetermined))
        note("POLITIQUE faits construits, sans fichier. Une clé absente n'est pas 8 bits.")

        try requireEncoder()
        let plain = library.url("sans-cle.heic")
        if let written = HEICIndicatorFixtures.write(to: plain, type: "public.heic") {
            let probe = AnalysisConversion.probe(file: plain)
            note("INDETERMINE sans-cle-demandée depth=\(describe(written.depth)) refusal=\(String(describing: probe.refusal))")
            XCTAssertNil(probe.output)
            if case .propertyAbsent = written.depth {
                XCTAssertEqual(probe.refusal, .undetermined)
                XCTAssertFalse(probe.decodedThumbnail)
            } else {
                note("INDETERMINE l'encodeur a inscrit une profondeur. Ce fichier ne couvre pas une clé absente.")
            }
        }
        if let odd = writeProperties(to: library.url("profondeur-texte.heic"), extra: [kCGImagePropertyDepth: "dix"]) {
            let probe = AnalysisConversion.probe(file: odd)
            note("INDETERMINE profondeur-texte depth=\(describe(probe.depth)) refusal=\(String(describing: probe.refusal))")
            XCTAssertNil(probe.output)
            if case .unreadable = probe.depth {
                XCTAssertEqual(probe.refusal, .undetermined)
                XCTAssertFalse(probe.decodedThumbnail)
            } else {
                note("INDETERMINE la valeur texte n'a pas été relue comme profondeur illisible.")
            }
        } else {
            note("INDETERMINE profondeur-texte ecriture=echouee")
        }
        if let turned = writeProperties(to: library.url("orientation-99.heic"), extra: [kCGImagePropertyOrientation: 99]) {
            let probe = AnalysisConversion.probe(file: turned)
            let inspected = HEICIndicatorFixtures.inspect(turned)
            note("INDETERMINE orientation-99 orientation=\(String(describing: inspected?.orientation)) depth=\(describe(probe.depth)) refusal=\(String(describing: probe.refusal))")
            XCTAssertNil(probe.output)
        } else {
            note("INDETERMINE orientation-99 ecriture=echouee")
        }
        let sequence = library.url("suite.heic")
        if let written = HEICIndicatorFixtures.write(to: sequence, type: "public.heic", frames: 2), written.imageCount > 1 {
            let before = try digest(sequence)
            let probe = AnalysisConversion.probe(file: sequence)
            XCTAssertEqual(probe.refusal, .sequence)
            XCTAssertNil(probe.output)
            XCTAssertFalse(probe.decodedThumbnail)
            XCTAssertFalse(probe.decodedPrimary)
            XCTAssertEqual(try digest(sequence), before)
            note("SEQUENCE images=\(written.imageCount) primaryIndex=\(probe.primaryIndex ?? -1) decode=non")
        } else {
            note("SEQUENCE fichier=non-produit. La politique refuse déjà un compte différent de un.")
        }
    }

    func testOrientationSwapsTheSidesOnce() throws {
        try requireEncoder()
        let admitted = library.url("huit.heic")
        guard let ordinary = HEICIndicatorFixtures.write(
            to: admitted, type: "public.heic", width: 64, height: 32, orientation: 6
        ), case .tag(6) = ordinary.orientation else {
            note("ORIENTATION 8 bits étiquette 6 non relue. Pas remplacée par un JPEG.")
            throw XCTSkip("L'étiquette 6 n'a pas été relue sur le HEIC 8 bits.")
        }
        let reading = try TechnicalReading.measure(file: admitted)
        XCTAssertEqual(reading.orientationTag, 6)
        XCTAssertEqual(reading.storedWidth, 64)
        XCTAssertEqual(reading.storedHeight, 32)
        XCTAssertEqual(reading.sourceWidth, 32)
        XCTAssertEqual(reading.sourceHeight, 64)
        XCTAssertTrue(reading.orientationApplied)
        XCTAssertEqual(reading.parameterID, TechnicalReading.heifParameterID)
        let admittedProbe = AnalysisConversion.probe(file: admitted)
        XCTAssertEqual(admittedProbe.refusal, .notProposed)
        XCTAssertFalse(admittedProbe.decodedThumbnail)
        note("ORIENTATION chemin-8-bits un-echange source=\(reading.sourceWidth)x\(reading.sourceHeight) v1=non-proposée")

        let deepURL = library.url("tournee-profonde.heic")
        guard let deep = writeDepth(to: deepURL, width: 64, height: 32, orientation: 6),
              case .tag(6) = deep.orientation else {
            note("ORIENTATION v1 étiquette 6 non produite sur la profondeur supérieure à 8 bits")
            throw XCTSkip("La profondeur supérieure à 8 bits n'a pas conservé l'étiquette 6.")
        }
        let probe = AnalysisConversion.probe(file: deepURL)
        note("ORIENTATION v1 depth=\(describe(deep.depth)) thumbnail=\(describe(probe.thumbnail)) output=\(probe.output != nil)")
        if let thumbnail = probe.thumbnail {
            XCTAssertEqual(thumbnail.width, 32)
            XCTAssertEqual(thumbnail.height, 64)
            note("ORIENTATION v1 un seul échange sur la vignette décodée")
        } else {
            note("ORIENTATION v1 vignette absente, échange non observé")
        }
        if let output = probe.output {
            XCTAssertEqual(output.indicators.storedWidth, 64)
            XCTAssertEqual(output.indicators.storedHeight, 32)
            XCTAssertEqual(output.indicators.sourceWidth, 32)
            XCTAssertEqual(output.indicators.sourceHeight, 64)
            XCTAssertEqual(output.indicators.orientationTag, 6)
            XCTAssertTrue(output.indicators.orientationApplied)
        }
        XCTAssertTrue(probe.bytesUnchanged)
    }

    func testTheWeightedCeilingIsTheExistingOneAndRunsBeforeDecode() throws {
        XCTAssertEqual(AnalysisConversion.weightedPixelCeiling, 100_000_000)
        XCTAssertEqual(AnalysisConversion.fullImageObservationLimit, 8_000_000)
        XCTAssertEqual(ImageHeader(pixelWidth: 10_000, pixelHeight: 10_000, bitDepth: 8).weightedPixels, 100_000_000)
        XCTAssertFalse(AnalysisConversion.refusesBeforeDecode(ImageHeader(pixelWidth: 10_000, pixelHeight: 10_000, bitDepth: 8)))
        XCTAssertTrue(AnalysisConversion.refusesBeforeDecode(ImageHeader(pixelWidth: 10_001, pixelHeight: 10_000, bitDepth: 8)))
        XCTAssertEqual(ImageHeader(pixelWidth: 8_000, pixelHeight: 6_000, bitDepth: 10).weightedPixels, 48_000_000)
        XCTAssertEqual(ImageHeader(pixelWidth: 8_000, pixelHeight: 6_000, bitDepth: 16).weightedPixels, 96_000_000)
        XCTAssertEqual(ImageHeader(pixelWidth: 8_000, pixelHeight: 6_000, bitDepth: 32).weightedPixels, 192_000_000)
        XCTAssertFalse(AnalysisConversion.refusesBeforeDecode(ImageHeader(pixelWidth: 8_000, pixelHeight: 6_250, bitDepth: 16)))
        XCTAssertTrue(AnalysisConversion.refusesBeforeDecode(ImageHeader(pixelWidth: 8_000, pixelHeight: 6_251, bitDepth: 16)))
        let swapped = ImageHeader(pixelWidth: 5_001, pixelHeight: 20_000, orientation: 6, bitDepth: 8)
        XCTAssertEqual(swapped.orientedWidth, 20_000)
        XCTAssertEqual(swapped.orientedHeight, 5_001)
        XCTAssertTrue(AnalysisConversion.refusesBeforeDecode(swapped))
        note("PLAFOND formule existante, poids 10 bits = poids 8 bits. Aucun fichier au-dessus de 100 000 000 pixels pondérés n'est écrit.")

        try requireEncoder()
        let url = library.url("petit.heic")
        guard HEICIndicatorFixtures.write(to: url, type: "public.heic", width: 40, height: 30) != nil else {
            throw XCTSkip("HEIC synthétique non écrit.")
        }
        let header = try ImageDecoder.header(of: url)
        let probe = AnalysisConversion.probe(file: url)
        XCTAssertEqual(header.weightedPixels, 1_200)
        XCTAssertFalse(AnalysisConversion.refusesBeforeDecode(header))
        XCTAssertEqual(probe.refusal, .notProposed)
        XCTAssertFalse(probe.decodedThumbnail)
        XCTAssertNil(probe.weightedPixels)
    }

    func testAdmittedJPEGPNGandHEICDoNotChange() throws {
        let jpeg = try library.addImage("plat.jpg", format: .jpeg, width: 80, height: 48, shade: 0.42)
        let png = try library.addImage("plat.png", format: .png, width: 80, height: 48, shade: 0.42)
        let jpegBefore = try digest(jpeg)
        let pngBefore = try digest(png)
        let jpegReading = try TechnicalReading.measure(file: jpeg)
        let jpegAgain = try TechnicalReading.measure(file: jpeg)
        let pngReading = try TechnicalReading.measure(file: png)
        let pngAgain = try TechnicalReading.measure(file: png)
        XCTAssertEqual(jpegReading, jpegAgain)
        XCTAssertEqual(pngReading, pngAgain)
        XCTAssertEqual(jpegReading.formulaID, TechnicalReading.formulaID)
        XCTAssertEqual(pngReading.formulaID, TechnicalReading.formulaID)
        for reading in [jpegReading, pngReading] {
            XCTAssertTrue(reading.parameterID == TechnicalReading.parameterID || reading.parameterID == TechnicalReading.reducedParameterID)
            XCTAssertNotEqual(reading.parameterID, ParameterIdentity.lumaOff)
            XCTAssertNotEqual(reading.parameterID, ParameterIdentity.lumaUnavailable)
        }
        XCTAssertEqual(try digest(jpeg), jpegBefore)
        XCTAssertEqual(try digest(png), pngBefore)
        let jpegProbe = AnalysisConversion.probe(file: jpeg)
        let pngProbe = AnalysisConversion.probe(file: png)
        XCTAssertEqual(jpegProbe.refusal, .notProposed)
        XCTAssertEqual(pngProbe.refusal, .notProposed)
        XCTAssertNil(jpegProbe.output)
        XCTAssertNil(pngProbe.output)
        XCTAssertFalse(jpegProbe.decodedThumbnail)
        XCTAssertFalse(pngProbe.decodedThumbnail)
        note("REGRESSION jpeg id=\(jpegReading.parameterID) png id=\(pngReading.parameterID)")

        try requireEncoder()
        let heic = library.url("huit.heic")
        guard let written = HEICIndicatorFixtures.write(to: heic, type: "public.heic", width: 80, height: 48, shade: 0.42),
              written.decision == .heifStill else {
            note("REGRESSION heic-8 fichier non admis par la slice 014 sur cet encodeur")
            throw XCTSkip("Le HEIC synthétique 8 bits n'est pas admis. Il n'est pas remplacé.")
        }
        let heicBefore = try digest(heic)
        let first = try TechnicalReading.measure(file: heic)
        let second = try TechnicalReading.measure(file: heic)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.parameterID, TechnicalReading.heifParameterID)
        XCTAssertEqual(first.formulaID, TechnicalReading.formulaID)
        XCTAssertNotNil(first.laplacianVariance)
        let heicProbe = AnalysisConversion.probe(file: heic)
        XCTAssertEqual(heicProbe.refusal, .notProposed)
        XCTAssertFalse(heicProbe.decodedThumbnail)
        XCTAssertNil(heicProbe.output)
        XCTAssertNotEqual(heicProbe.primaryIndex, nil)
        XCTAssertEqual(try digest(heic), heicBefore)
        note("REGRESSION heic-8 id=\(first.parameterID) sdr-non-demandé primaryIndex=\(heicProbe.primaryIndex ?? -1) decode=non")
    }

    func testAMismatchedSizeOrDateHidesNumbersAndTheProbeWritesNoCatalog() {
        let current = readyRecord(parameterID: TechnicalReading.heifParameterID, size: 10, mtime: 100)
        let same = TechnicalPresentationBuilder.make(record: current, waiting: false, fileSize: 10, fileMTime: 100.5)
        XCTAssertTrue(same.showsNumbers)
        XCTAssertFalse(same.rows.isEmpty)
        let size = TechnicalPresentationBuilder.make(record: current, waiting: false, fileSize: 11, fileMTime: 100)
        let date = TechnicalPresentationBuilder.make(record: current, waiting: false, fileSize: 10, fileMTime: 101)
        for hidden in [size, date] {
            XCTAssertFalse(hidden.showsNumbers)
            XCTAssertTrue(hidden.rows.isEmpty)
            XCTAssertEqual(hidden.lines, [TechnicalCopy.stale])
        }
        let admissible = TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: "heic")
        XCTAssertFalse(admissible.contains(ParameterIdentity.value))
        XCTAssertTrue(admissible.contains(TechnicalReading.heifParameterID))
        if AnalysisRenderPolicy.allowsCurrent {
            XCTAssertTrue(admissible.contains(AnalysisRenderPolicy.parameterID))
            XCTAssertEqual(admissible.count, 2)
        } else {
            XCTAssertEqual(admissible, [TechnicalReading.heifParameterID])
        }
        let v1 = readyRecord(parameterID: ParameterIdentity.value, size: 10, mtime: 100)
        let notShown = TechnicalPresentationBuilder.make(
            record: v1, waiting: false, fileSize: 10, fileMTime: 100, acceptableParameterIDs: admissible
        )
        XCTAssertFalse(notShown.showsNumbers)
        XCTAssertTrue(notShown.rows.isEmpty)
        note("INVALIDATION taille ou date : nombres masqués. Identifiant v1 absent des identifiants admis. Aucune ligne de catalogue écrite.")
    }

    func testRepresentativeDimensionsStayInsideTheExistingProtections() throws {
        try requireEncoder()
        let sizes: [(String, Int, Int, Int)] = [
            ("24mp-8", 6_000, 4_000, 8),
            ("48mp-8", 8_000, 6_000, 8),
            ("24mp-16", 6_000, 4_000, 16),
        ]
        var measured = 0
        for item in sizes {
            try autoreleasepool {
                let started = Date()
                guard let url = writeLarge(name: "\(item.0).heic", width: item.1, height: item.2, bits: item.3) else {
                    note("MESURE \(item.0) ecriture=echouee")
                    return
                }
                let encodeSeconds = Date().timeIntervalSince(started)
                let header = try ImageDecoder.header(of: url)
                let fileSize = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                XCTAssertLessThanOrEqual(header.weightedPixels, AnalysisConversion.weightedPixelCeiling)
                XCTAssertFalse(AnalysisConversion.refusesBeforeDecode(header))
                let beforeBlock = Self.sample()
                let blockStarted = Date()
                let blocked = AnalysisConversion.observeDecodedImage(of: url, slot: .primary, options: .v1)
                let blockSeconds = Date().timeIntervalSince(blockStarted)
                let afterBlock = Self.sample()
                if header.weightedPixels > AnalysisConversion.fullImageObservationLimit {
                    XCTAssertEqual(blocked.refusal, .fullImageNotObserved)
                    XCTAssertNil(blocked.bitmap)
                    XCTAssertNil(blocked.decodedIndex)
                }
                let beforeThumb = Self.sample()
                let thumbStarted = Date()
                let thumb = AnalysisConversion.observeDecodedImage(of: url, slot: .thumbnail, options: .v1)
                let thumbSeconds = Date().timeIntervalSince(thumbStarted)
                let afterThumb = Self.sample()
                if let bitmap = thumb.bitmap {
                    XCTAssertLessThanOrEqual(max(bitmap.width, bitmap.height), TechnicalReading.longEdge)
                }
                var readSeconds = -1.0
                var readID = "non-lu"
                if item.3 == 8 {
                    let readStarted = Date()
                    let reading = try TechnicalReading.measure(file: url)
                    readSeconds = Date().timeIntervalSince(readStarted)
                    readID = reading.parameterID
                    XCTAssertEqual(reading.parameterID, TechnicalReading.heifParameterID)
                    XCTAssertLessThanOrEqual(max(reading.analyzedWidth, reading.analyzedHeight), TechnicalReading.longEdge)
                    let probe = AnalysisConversion.probe(file: url)
                    XCTAssertEqual(probe.refusal, .notProposed)
                    XCTAssertNil(probe.output)
                    XCTAssertFalse(probe.decodedThumbnail)
                } else {
                    let probe = AnalysisConversion.probe(file: url)
                    XCTAssertNil(probe.output)
                    readID = "sonde:\(String(describing: probe.refusal))"
                    note("MESURE \(item.0) depth=\(describe(probe.depth)) vignette \(describe(probe.thumbnail)) primaireDecode=\(probe.decodedPrimary)")
                }
                let blockGrowth = afterBlock.resident - beforeBlock.resident
                let thumbGrowth = afterThumb.resident - beforeThumb.resident
                note(String(
                    format: "MESURE %@ fichier=%d en-tête-pondéré=%d encode=%.3f s plein-refusé=%.3f s vignette-sdr=%.3f s lecture-existante=%.3f s id=%@ résident-plein %.1f→%.1f (%.1f) résident-vignette %.1f→%.1f (%.1f) empreinte-vignette %.1f→%.1f",
                    item.0, fileSize, header.weightedPixels, encodeSeconds, blockSeconds, thumbSeconds, readSeconds, readID,
                    beforeBlock.resident, afterBlock.resident, blockGrowth,
                    beforeThumb.resident, afterThumb.resident, thumbGrowth,
                    beforeThumb.footprint, afterThumb.footprint
                ))
                XCTAssertLessThan(blockSeconds, 5, "le refus de l'image entière précède un décodage long")
                if header.weightedPixels > AnalysisConversion.fullImageObservationLimit {
                    XCTAssertLessThan(blockGrowth, 80, "le refus de l'image entière ne garde pas un bitmap de \(item.0)")
                }
                measured += 1
                try? FileManager.default.removeItem(at: url)
            }
        }
        if measured == 0 {
            throw XCTSkip("Aucune image HEIC de dimension représentative n'a été écrite.")
        }
    }

    func testErrorsProduceNoNumbersAndDoNotChangeBytes() throws {
        let missing = AnalysisConversion.probe(file: library.url("absent.heic"))
        XCTAssertEqual(missing.refusal, .missing)
        XCTAssertNil(missing.output)
        XCTAssertFalse(missing.decodedThumbnail)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url("absent.heic").path))

        try requireEncoder()
        let source = library.url("base.heic")
        guard HEICIndicatorFixtures.write(to: source, type: "public.heic") != nil else {
            throw XCTSkip("HEIC de base non écrit.")
        }
        let truncated = library.url("tronque.heic")
        var bytes = try Data(contentsOf: source)
        if bytes.count > 40 { bytes = bytes.prefix(40) }
        try bytes.write(to: truncated)
        let before = try digest(truncated)
        let probe = AnalysisConversion.probe(file: truncated)
        XCTAssertNil(probe.output)
        XCTAssertFalse(probe.decodedThumbnail)
        XCTAssertTrue(probe.refusal == .unreadable || probe.refusal == .undetermined)
        XCTAssertEqual(try digest(truncated), before)

        let empty = library.url("vide.heic")
        try Data().write(to: empty)
        let emptyProbe = AnalysisConversion.probe(file: empty)
        XCTAssertNil(emptyProbe.output)
        XCTAssertEqual(try Data(contentsOf: empty), Data())

        let tiff = try library.addImage("page.tif", format: .tiff)
        let tiffProbe = AnalysisConversion.probe(file: tiff)
        XCTAssertEqual(tiffProbe.refusal, .unsupported)
        XCTAssertNil(tiffProbe.output)
        XCTAssertFalse(tiffProbe.decodedThumbnail)
        note("ERREUR absent tronqué vide tiff : aucun nombre")
    }

    func testTheProbeStaysOutOfTheApplicationAndSaysSynthetic() throws {
        XCTAssertEqual(AnalysisConversion.specimen, "synthétique")
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directories = ["Sources/CullingMedia", "Sources/CullingCore", "Sources/MediaHubCulling"]
        for directory in directories {
            let folder = root.appendingPathComponent(directory)
            let files = try FileManager.default.subpathsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }
            for relative in files where URL(fileURLWithPath: relative).lastPathComponent != "TechnicalAnalysisConversion.swift" {
                let text = try String(contentsOf: folder.appendingPathComponent(relative), encoding: .utf8)
                XCTAssertFalse(text.contains("AnalysisConversion"), relative)
                XCTAssertFalse(text.contains("ParameterIdentity"), relative)
            }
        }
        note("PORTEE sonde historique hors de l'application. Rendu de production séparé. Synthétique. Aucun fichier d'appareil.")
    }

    private struct HDRAttempt {
        var name: String
        var space: CFString
        var bits: Int
        var float: Bool
    }

    private var hdrAttempts: [HDRAttempt] {
        [
            HDRAttempt(name: "pq-16", space: CGColorSpace.itur_2100_PQ, bits: 16, float: false),
            HDRAttempt(name: "hlg-16", space: CGColorSpace.itur_2100_HLG, bits: 16, float: false),
            HDRAttempt(name: "pq-float", space: CGColorSpace.itur_2100_PQ, bits: 16, float: true),
            HDRAttempt(name: "display-p3", space: CGColorSpace.displayP3, bits: 8, float: false),
        ]
    }

    private func note(_ message: String) {
        print("PROBE \(message)")
    }

    private func requireEncoder() throws {
        if !HEICIndicatorFixtures.encoderAvailable() {
            throw XCTSkip("Encodeur HEIC absent. Rien n'est téléchargé.")
        }
    }

    private func facts(
        count: Int? = 1,
        type: String? = "public.heic",
        depth: TechnicalAdmission.Depth = .bits(8),
        gain: TechnicalAdmission.GainMap = .notReported,
        orientation: TechnicalAdmission.Orientation = .tag(1),
        pixels: Bool = true,
        readiness: TechnicalAdmission.Readiness = .complete
    ) -> TechnicalAdmission.Facts {
        TechnicalAdmission.Facts(
            imageCount: count, typeIdentifier: type, depth: depth, gainMap: gain,
            orientation: orientation, hasPixelSize: pixels, readiness: readiness
        )
    }

    @discardableResult
    private func writeDepth(to url: URL, width: Int, height: Int, orientation: Int? = nil) -> HEICIndicatorFixtures.Written? {
        let attempts: [(Int, Int)] = [(16, 16), (8, 10), (16, 10)]
        for (bits, depth) in attempts {
            try? FileManager.default.removeItem(at: url)
            if let written = HEICIndicatorFixtures.write(
                to: url, type: "public.heic", width: width, height: height, orientation: orientation,
                bits: bits, depthProperty: depth
            ), case .bits(let value) = written.depth, value > 8 {
                return written
            }
        }
        try? FileManager.default.removeItem(at: url)
        return nil
    }

    private func writeAuxiliary(to url: URL, type: CFString) -> HEICIndicatorFixtures.Written? {
        guard let image = makeBitmap(bits: 8, float: false, spaceName: CGColorSpace.sRGB),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        let info: [CFString: Any] = [
            kCGImageAuxiliaryDataInfoData: Data(repeating: 1, count: 64) as CFData,
            kCGImageAuxiliaryDataInfoDataDescription: [
                kCGImagePropertyWidth: 2,
                kCGImagePropertyHeight: 2,
                kCGImagePropertyBytesPerRow: 8,
            ] as CFDictionary,
        ]
        CGImageDestinationAddAuxiliaryDataInfo(destination, type, info as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return HEICIndicatorFixtures.inspect(url)
    }

    private func writeProperties(to url: URL, extra: [CFString: Any]) -> URL? {
        guard let image = makeBitmap(bits: 8, float: false, spaceName: CGColorSpace.sRGB),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, extra as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return url
    }

    private func writeColor(to url: URL, spaceName: CFString, bits: Int, float: Bool) -> HEICIndicatorFixtures.Written? {
        guard let image = makeBitmap(bits: bits, float: float, spaceName: spaceName, width: 32, height: 24, split: true),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return HEICIndicatorFixtures.inspect(url)
    }

    private func writeLarge(name: String, width: Int, height: Int, bits: Int) -> URL? {
        let url = library.url(name)
        guard let image = makeBitmap(bits: bits, float: false, spaceName: CGColorSpace.sRGB, width: width, height: height, split: true),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil)
        else { return nil }
        var properties: [CFString: Any] = [:]
        if bits > 8 { properties[kCGImagePropertyDepth] = bits }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return url
    }

    private func makeBitmap(bits: Int, float: Bool, spaceName: CFString, width: Int = 8, height: Int = 8, split: Bool = false) -> CGImage? {
        guard let space = CGColorSpace(name: spaceName) else { return nil }
        var info = CGImageAlphaInfo.noneSkipLast.rawValue
        if float {
            info |= CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        } else if bits > 8 {
            info |= CGBitmapInfo.byteOrder16Little.rawValue
        }
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: bits, bytesPerRow: 0,
            space: space, bitmapInfo: info
        ) else { return nil }
        context.setFillColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: split ? height / 2 : height))
        if split {
            context.setFillColor(red: 0.8, green: 0.8, blue: 0.8, alpha: 1)
            context.fill(CGRect(x: 0, y: height / 2, width: width, height: height - height / 2))
        }
        return context.makeImage()
    }

    private func readyRecord(parameterID: String, size: Int64, mtime: TimeInterval) -> TechnicalRecord {
        TechnicalRecord(
            assetID: 1, libraryID: 1, state: .ready,
            laplacianVariance: 1, meanLuminance: 0.4, shadowProportion: 0, highlightProportion: 0,
            formulaID: TechnicalReading.formulaID, parameterID: parameterID,
            storedWidth: 8, storedHeight: 8, sourceWidth: 8, sourceHeight: 8,
            analyzedWidth: 8, analyzedHeight: 8, orientationTag: 1, orientationApplied: false,
            computedAt: Date(timeIntervalSince1970: 1), jobID: "sonde", inputSize: size, inputMTime: mtime,
            relativePath: "a.heic", errorCode: nil, errorText: nil
        )
    }

    private func digest(_ url: URL) throws -> SHA256.Digest {
        SHA256.hash(data: try Data(contentsOf: url))
    }

    private func probeSource() throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("Sources/CullingMedia/TechnicalAnalysisConversion.swift"), encoding: .utf8)
    }

    private func string(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let text = value as? NSString { return text as String }
        return nil
    }

    private func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    private func describe(_ depth: TechnicalAdmission.Depth?) -> String {
        switch depth {
        case .propertyAbsent: return "absente"
        case .bits(let bits): return "\(bits)"
        case .unreadable: return "illisible"
        case nil: return "nil"
        }
    }

    private func describe(_ gain: TechnicalAdmission.GainMap?) -> String {
        switch gain {
        case .notReported: return "non-rapportée"
        case .present: return "présente"
        case .undetermined: return "indéterminée"
        case nil: return "nil"
        }
    }

    private func describe(_ bitmap: AnalysisConversion.BitmapObservation?) -> String {
        guard let bitmap else { return "nil" }
        return "bits=\(bitmap.bitsPerComponent) float=\(bitmap.floatComponents) rec2100=\(bitmap.rec2100) pq=\(bitmap.pq) hlg=\(bitmap.hlg) wide=\(bitmap.wideGamut) space=\(bitmap.colorSpaceName ?? "-") \(bitmap.width)x\(bitmap.height) accept=\(bitmap.acceptsAnalysisImage)"
    }

    private func numbers(_ indicators: TechnicalReading.Indicators) -> String {
        String(
            format: "variance=%.6f moyenne=%.6f sombres=%.6f clairs=%.6f analysé=%dx%d",
            indicators.laplacianVariance ?? -1, indicators.meanLuminance,
            indicators.shadowProportion, indicators.highlightProportion,
            indicators.analyzedWidth, indicators.analyzedHeight
        )
    }

    private struct Sample { var footprint = 0.0, resident = 0.0 }

    private static func sample() -> Sample {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return Sample(footprint: -1, resident: -1) }
        return Sample(footprint: Double(info.phys_footprint) / 1_048_576, resident: Double(info.resident_size) / 1_048_576)
    }
}
