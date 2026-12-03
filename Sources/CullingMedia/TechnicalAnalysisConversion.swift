import CoreGraphics
import Foundation
import ImageIO

/// Sonde de la conversion d'analyse v1. Aucun appel depuis l'application.
/// Les options disent ce qui est demandé. Les champs d'observation disent seulement ce qui a été lu.
/// `gainMapApplied` reste faux : ce code n'applique pas de carte. Ce n'est pas la preuve que le décodeur n'en a pas utilisé une.
public enum AnalysisConversion {
    public static let formulaID = TechnicalReading.formulaID
    /// Demande v1. Aucune autre valeur n'est admise. Ce n'est pas une observation sur un fichier.
    public static let gainMapApplied = false
    public static let specimen = "synthétique"
    /// Plafond déjà livré : au-dessus, aucune image n'est créée.
    public static let weightedPixelCeiling = TechnicalReading.reducedDecodeCeiling
    /// Au-dessus, la sonde ne décode pas l'image entière. La vignette reste bornée par `weightedPixelCeiling`.
    public static let fullImageObservationLimit = TechnicalReading.pixelLimit

    public enum LumaCorrection: String, Equatable, Sendable {
        /// La clé n'existe pas sur ce système. Branche documentée pour macOS 14, non exécutée si le système est plus récent.
        case unavailable
        /// La clé existe et la sonde la pose à faux.
        case off
    }

    public struct Options: Equatable, Sendable {
        public var decodeRequestSDR: Bool
        public var allowFloat: Bool
        public var hdrExpansionRequested: Bool
        public var lumaCorrection: LumaCorrection
        public var usesPrimaryImageIndex: Bool
        public var gainMapApplied: Bool
    }

    public static var lumaCorrection: LumaCorrection {
        if #available(macOS 15, *) { return .off }
        return .unavailable
    }

    public static var options: Options {
        Options(
            decodeRequestSDR: true,
            allowFloat: false,
            hdrExpansionRequested: false,
            lumaCorrection: lumaCorrection,
            usesPrimaryImageIndex: true,
            gainMapApplied: gainMapApplied
        )
    }

    public enum DecodedSlot: Equatable, Sendable {
        case thumbnail
        case primary
    }

    /// `v1` est la demande de la sonde. `existingThumbnail` est la vignette déjà livrée, sans ces clés.
    public enum ObservationOptions: Equatable, Sendable {
        case v1
        case existingThumbnail
    }

    public struct BitmapObservation: Equatable, Sendable {
        public var bitsPerComponent: Int
        public var bitsPerPixel: Int
        public var floatComponents: Bool
        public var colorSpaceMissing: Bool
        public var rec2100: Bool
        public var pq: Bool
        public var hlg: Bool
        public var wideGamut: Bool
        public var colorSpaceName: String?
        public var width: Int
        public var height: Int

        /// 8 bits, sans flottant, espace lu, transfert qui n'est pas Rec. 2100. Le large gamut ne refuse pas.
        public var acceptsAnalysisImage: Bool {
            bitsPerComponent == 8 && !floatComponents && !colorSpaceMissing && !rec2100 && !pq && !hlg
        }
    }

    public struct Output: Equatable, Sendable {
        public var indicators: TechnicalReading.Indicators
        public var parameterIdentity: String
    }

    public enum Refusal: Equatable, Sendable {
        case missing
        case unreadable
        case undetermined
        case sequence
        case unsupported
        case notProposed
        case tooLarge
        case bitmapNotAnalysisImage
        case gainMapNotOpened
        case fullImageNotObserved
    }

    /// Décision avant tout décodage. Les faits construits ne remplacent pas un fichier.
    public enum Proposal: Equatable, Sendable {
        case notProposed
        case decodeDepth
        case gainMapPresentNoNumbers
        case noNumbers(Refusal)
    }

    public struct Result: Equatable, Sendable {
        public var primaryIndex: Int?
        public var decodedIndex: Int?
        public var options: Options
        public var gainMapApplied: Bool
        public var formulaID: String
        public var output: Output?
        public var thumbnail: BitmapObservation?
        public var primaryImage: BitmapObservation?
        public var refusal: Refusal?
        public var depth: TechnicalAdmission.Depth?
        public var gainMap: TechnicalAdmission.GainMap?
        /// `nil` : aucune carte présente, donc rien à observer. `true` : l'auxiliaire est encore lisible. Cela ne dit pas s'il a servi au décodage.
        public var auxiliaryReadableAfterDecode: Bool?
        public var weightedPixels: Int?
        public var decodedThumbnail: Bool
        public var decodedPrimary: Bool
        public var bytesUnchanged: Bool
        public var specimen: String
        public var devicePhotoVerified: Bool
    }

    public struct DecodeObservation: Equatable, Sendable {
        public var primaryIndex: Int?
        public var decodedIndex: Int?
        public var bitmap: BitmapObservation?
        public var refusal: Refusal?
        public var bytesUnchanged: Bool
    }

    public struct LumaComparison: Equatable, Sendable {
        public var off: BitmapObservation?
        public var on: BitmapObservation?
        /// `nil` si les deux bitmaps n'ont pas pu être comparés sans les redessiner. Une égalité ne prouve pas que la carte est ignorée.
        public var propertiesDiffer: Bool?
        public var auxiliaryReadableAfterOffDecode: Bool?
    }

    public static func refusesBeforeDecode(_ header: ImageHeader) -> Bool {
        header.weightedPixels > weightedPixelCeiling
    }

    public static func bitmapObservation(_ image: CGImage) -> BitmapObservation {
        let info = CGBitmapInfo(rawValue: image.bitmapInfo.rawValue)
        let space = image.colorSpace
        let rec2100 = space.map(CGColorSpaceUsesITUR_2100TF) ?? false
        let pq = space.map(CGColorSpaceIsPQBased) ?? false
        let hlg = space.map(CGColorSpaceIsHLGBased) ?? false
        let wide = space?.isWideGamutRGB ?? false
        let name = space?.name as String?
        return BitmapObservation(
            bitsPerComponent: image.bitsPerComponent,
            bitsPerPixel: image.bitsPerPixel,
            floatComponents: info.contains(.floatComponents),
            colorSpaceMissing: space == nil,
            rec2100: rec2100,
            pq: pq,
            hlg: hlg,
            wideGamut: wide,
            colorSpaceName: name,
            width: image.width,
            height: image.height
        )
    }

    public static func acceptsAnalysisImage(_ image: CGImage) -> Bool {
        bitmapObservation(image).acceptsAnalysisImage
    }

    public static func proposal(for facts: TechnicalAdmission.Facts) -> Proposal {
        switch TechnicalAdmission.decide(facts) {
        case .jpegPNG, .heifStill:
            return .notProposed
        case .analysisCandidate, .deepColor:
            if case .present = facts.gainMap { return .gainMapPresentNoNumbers }
            if case .bits(let bits) = facts.depth, bits > 8 { return .decodeDepth }
            return .noNumbers(.undetermined)
        case .multipleImages:
            return .noNumbers(.sequence)
        case .unsupported:
            if let count = facts.imageCount, count != 1 { return .noNumbers(.sequence) }
            return .noNumbers(.unsupported)
        case .undetermined:
            return .noNumbers(.undetermined)
        case .unreadable:
            return .noNumbers(.unreadable)
        }
    }

    /// Dictionnaire réellement passé à ImageIO pour la vignette v1.
    public static func thumbnailDictionary(maxPixel: Int = TechnicalReading.longEdge) -> [CFString: Any] {
        imageOptions(requestSDR: true, luma: .requestOff, thumbnailMaxPixel: maxPixel)
    }

    public static func probe(file url: URL) -> Result {
        let before = fileBytes(url)
        var result = Result(
            primaryIndex: nil,
            decodedIndex: nil,
            options: options,
            gainMapApplied: gainMapApplied,
            formulaID: formulaID,
            output: nil,
            thumbnail: nil,
            primaryImage: nil,
            refusal: nil,
            depth: nil,
            gainMap: nil,
            auxiliaryReadableAfterDecode: nil,
            weightedPixels: nil,
            decodedThumbnail: false,
            decodedPrimary: false,
            bytesUnchanged: true,
            specimen: specimen,
            devicePhotoVerified: false
        )
        guard FileManager.default.fileExists(atPath: url.path) else {
            result.refusal = .missing
            result.bytesUnchanged = fileBytes(url) == before
            return result
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0
        else {
            result.refusal = .unreadable
            result.bytesUnchanged = fileBytes(url) == before
            return result
        }
        let primary = Int(CGImageSourceGetPrimaryImageIndex(source))
        result.primaryIndex = primary
        let facts = TechnicalImageInspection.read(source)
        result.depth = facts.depth
        result.gainMap = facts.gainMap
        switch proposal(for: facts) {
        case .notProposed:
            result.refusal = .notProposed
        case .noNumbers(let refusal):
            result.refusal = refusal
        case .gainMapPresentNoNumbers, .decodeDepth:
            guard let header = try? ImageDecoder.header(of: url) else {
                result.refusal = .unreadable
                break
            }
            result.weightedPixels = header.weightedPixels
            if refusesBeforeDecode(header) {
                result.refusal = .tooLarge
                break
            }
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, primary, thumbnailDictionary() as CFDictionary)
            result.decodedThumbnail = thumbnail != nil
            if thumbnail != nil { result.decodedIndex = primary }
            result.thumbnail = thumbnail.map(bitmapObservation)
            if header.weightedPixels <= fullImageObservationLimit {
                let primaryOptions = imageOptions(requestSDR: true, luma: .requestOff, thumbnailMaxPixel: nil)
                let full = CGImageSourceCreateImageAtIndex(source, primary, primaryOptions as CFDictionary)
                result.decodedPrimary = full != nil
                if full != nil { result.decodedIndex = primary }
                result.primaryImage = full.map(bitmapObservation)
            }
            if case .present = facts.gainMap {
                result.auxiliaryReadableAfterDecode = gainMapStillReadable(source, index: primary)
            }
            result.refusal = refusalAfterImages(
                proposal: proposal(for: facts),
                header: header,
                thumbnail: result.thumbnail,
                primaryImage: result.primaryImage
            )
            if result.refusal == nil, let thumbnail, let headerImage = result.primaryImage, headerImage.acceptsAnalysisImage,
               let drawn = TechnicalReading.rgbBitmap(from: thumbnail) {
                result.output = output(from: drawn, header: header)
            } else if result.refusal == nil {
                result.refusal = .unreadable
            }
        }
        result.bytesUnchanged = fileBytes(url) == before
        result.devicePhotoVerified = false
        result.gainMapApplied = false
        return result
    }

    /// Observation d'un décodage. Ne calcule aucun indicateur et n'écrit aucun fichier.
    public static func observeDecodedImage(of url: URL, slot: DecodedSlot, options requested: ObservationOptions) -> DecodeObservation {
        let before = fileBytes(url)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return DecodeObservation(primaryIndex: nil, decodedIndex: nil, bitmap: nil, refusal: .missing, bytesUnchanged: fileBytes(url) == before)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0
        else {
            return DecodeObservation(primaryIndex: nil, decodedIndex: nil, bitmap: nil, refusal: .unreadable, bytesUnchanged: fileBytes(url) == before)
        }
        let primary = Int(CGImageSourceGetPrimaryImageIndex(source))
        guard let header = try? ImageDecoder.header(of: url) else {
            return DecodeObservation(primaryIndex: primary, decodedIndex: nil, bitmap: nil, refusal: .unreadable, bytesUnchanged: fileBytes(url) == before)
        }
        if refusesBeforeDecode(header) {
            return DecodeObservation(primaryIndex: primary, decodedIndex: nil, bitmap: nil, refusal: .tooLarge, bytesUnchanged: fileBytes(url) == before)
        }
        if slot == .primary, header.weightedPixels > fullImageObservationLimit {
            return DecodeObservation(primaryIndex: primary, decodedIndex: nil, bitmap: nil, refusal: .fullImageNotObserved, bytesUnchanged: fileBytes(url) == before)
        }
        let image = decodedImage(source, index: primary, slot: slot, options: requested)
        return DecodeObservation(
            primaryIndex: primary,
            decodedIndex: image == nil ? nil : primary,
            bitmap: image.map(bitmapObservation),
            refusal: image == nil ? .unreadable : nil,
            bytesUnchanged: fileBytes(url) == before
        )
    }

    /// Comparaison demandée seulement lorsqu'une carte est déjà lisible. Ne produit pas de nombres.
    public static func compareLumaScaling(of url: URL) -> LumaComparison? {
        guard #available(macOS 15, *),
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0
        else { return nil }
        let facts = TechnicalImageInspection.read(source)
        guard case .present = facts.gainMap else { return nil }
        guard let header = try? ImageDecoder.header(of: url), !refusesBeforeDecode(header) else { return nil }
        let primary = Int(CGImageSourceGetPrimaryImageIndex(source))
        let offImage = CGImageSourceCreateThumbnailAtIndex(
            source, primary, imageOptions(requestSDR: true, luma: .requestOff, thumbnailMaxPixel: TechnicalReading.longEdge) as CFDictionary
        )
        let onImage = CGImageSourceCreateThumbnailAtIndex(
            source, primary, imageOptions(requestSDR: true, luma: .requestOn, thumbnailMaxPixel: TechnicalReading.longEdge) as CFDictionary
        )
        let off = offImage.map(bitmapObservation)
        let on = onImage.map(bitmapObservation)
        let propertiesDiffer: Bool?
        if let off, let on {
            propertiesDiffer = off.bitsPerComponent != on.bitsPerComponent
                || off.floatComponents != on.floatComponents
                || off.rec2100 != on.rec2100
                || off.pq != on.pq
                || off.hlg != on.hlg
                || off.width != on.width
                || off.height != on.height
                || off.colorSpaceName != on.colorSpaceName
        } else {
            propertiesDiffer = nil
        }
        return LumaComparison(
            off: off,
            on: on,
            propertiesDiffer: propertiesDiffer,
            auxiliaryReadableAfterOffDecode: gainMapStillReadable(source, index: primary)
        )
    }

    private static func decodedImage(
        _ source: CGImageSource, index: Int, slot: DecodedSlot, options requested: ObservationOptions
    ) -> CGImage? {
        switch (slot, requested) {
        case (.thumbnail, .v1):
            return CGImageSourceCreateThumbnailAtIndex(source, index, thumbnailDictionary() as CFDictionary)
        case (.primary, .v1):
            return CGImageSourceCreateImageAtIndex(
                source, index, imageOptions(requestSDR: true, luma: .requestOff, thumbnailMaxPixel: nil) as CFDictionary
            )
        case (.thumbnail, .existingThumbnail):
            let existing: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: TechnicalReading.longEdge,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, index, existing as CFDictionary)
        case (.primary, .existingThumbnail):
            return CGImageSourceCreateImageAtIndex(
                source, index, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            )
        }
    }

    private enum LumaRequest {
        case omit
        case requestOff
        case requestOn
    }

    private static func imageOptions(requestSDR: Bool, luma: LumaRequest, thumbnailMaxPixel: Int?) -> [CFString: Any] {
        var options: [CFString: Any] = [
            kCGImageSourceShouldAllowFloat: false,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if requestSDR {
            options[kCGImageSourceDecodeRequest] = kCGImageSourceDecodeToSDR
        }
        if #available(macOS 15, *) {
            switch luma {
            case .omit:
                break
            case .requestOff:
                options[kCGImageSourceGenerateImageSpecificLumaScaling] = false
            case .requestOn:
                options[kCGImageSourceGenerateImageSpecificLumaScaling] = true
            }
        }
        if let thumbnailMaxPixel {
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            options[kCGImageSourceCreateThumbnailWithTransform] = true
            options[kCGImageSourceThumbnailMaxPixelSize] = thumbnailMaxPixel
        }
        return options
    }

    private static func refusalAfterImages(
        proposal: Proposal, header: ImageHeader, thumbnail: BitmapObservation?, primaryImage: BitmapObservation?
    ) -> Refusal? {
        if case .gainMapPresentNoNumbers = proposal { return .gainMapNotOpened }
        guard let thumbnail else { return .unreadable }
        if !thumbnail.acceptsAnalysisImage { return .bitmapNotAnalysisImage }
        if let primaryImage, !primaryImage.acceptsAnalysisImage { return .bitmapNotAnalysisImage }
        if primaryImage == nil, header.weightedPixels > fullImageObservationLimit { return .fullImageNotObserved }
        if primaryImage == nil { return .unreadable }
        return nil
    }

    private static func output(from drawn: (rgb: [UInt8], width: Int, height: Int), header: ImageHeader) -> Output {
        var indicators = TechnicalReading.measure(rgb: drawn.rgb, width: drawn.width, height: drawn.height)
        indicators.formulaID = formulaID
        indicators.parameterID = ParameterIdentity.value
        indicators.storedWidth = header.pixelWidth
        indicators.storedHeight = header.pixelHeight
        indicators.sourceWidth = header.orientedWidth
        indicators.sourceHeight = header.orientedHeight
        indicators.orientationTag = header.orientation
        indicators.orientationApplied = (2...8).contains(header.orientation)
        indicators.resized = indicators.analyzedWidth != header.orientedWidth || indicators.analyzedHeight != header.orientedHeight
        return Output(indicators: indicators, parameterIdentity: ParameterIdentity.value)
    }

    private static func gainMapStillReadable(_ source: CGImageSource, index: Int) -> Bool {
        if CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, index, kCGImageAuxiliaryDataTypeHDRGainMap) != nil {
            return true
        }
        if #available(macOS 15, *) {
            if CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, index, kCGImageAuxiliaryDataTypeISOGainMap) != nil {
                return true
            }
        }
        return false
    }

    private static func fileBytes(_ url: URL) -> Data? {
        try? Data(contentsOf: url)
    }
}

/// Identifiant qui correspond aux options de ce système. Il n'est pas enregistré par la sonde.
public enum ParameterIdentity {
    public static let lumaUnavailable = "srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-unavailable"
    public static let lumaOff = "srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-off"

    public static var value: String {
        switch AnalysisConversion.lumaCorrection {
        case .unavailable:
            return lumaUnavailable
        case .off:
            return lumaOff
        }
    }
}
