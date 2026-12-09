import CoreGraphics
import CoreML
import CullingCore
import CullingMedia
import Foundation
import ImageIO

/// Mesures slice 043 — lecture seule sur photos réelles ; aucun chemin de production modifié.
public enum ImageRecipeV2MeasureSeed {
    public static let jpegSeed: UInt64 = 0x0430_4A50_4730
    public static let heicSeed: UInt64 = 0x0430_4845_4943
    public static let pngSeed: UInt64 = 0x0430_504E_4730
    public static let jpegCount = 30
    public static let heicCount = 30
    public static let pngCount = 10
    public static let invarianceSeed: UInt64 = 0x0430_4F52_494E
    public static let invarianceSamples = 8
}

public enum ImageRecipeDecodePath: String, CaseIterable, Sendable {
    /// Recette actuelle : pleine résolution ImageIO puis bicubique 256 (sans orientation EXIF).
    case fullResolutionNoTransform = "fullres-notransform"
    /// Vignette max 512 px sans transform, puis bicubique vers 256.
    case thumbnail512NoTransform = "thumb512-notransform"
    /// Vignette max 512 px avec transform EXIF, puis bicubique vers 256.
    case thumbnail512WithTransform = "thumb512-transform"
    /// Vignette max 256 px sans transform (direct).
    case thumbnail256NoTransform = "thumb256-notransform"
    /// Vignette max 256 px avec transform EXIF.
    case thumbnail256WithTransform = "thumb256-transform"
}

public struct ImageRecipePixelDimensions: Equatable {
    public var pixelWidth: Int
    public var pixelHeight: Int

    public init(pixelWidth: Int, pixelHeight: Int) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

public enum ImageRecipeV2MeasureSupport {
    public static func listMedia(in root: URL) -> (jpeg: [URL], heic: [URL], png: [URL]) {
        var jpeg: [URL] = []
        var heic: [URL] = []
        var png: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return (jpeg, heic, png) }
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            switch ext {
            case "jpg", "jpeg": jpeg.append(url)
            case "heic", "heif": heic.append(url)
            case "png": png.append(url)
            default: continue
            }
        }
        return (jpeg, heic, png)
    }

    public static func sample(urls: [URL], count: Int, seed: UInt64) -> [URL] {
        guard !urls.isEmpty, count > 0 else { return [] }
        var rng = SplitMix64RNG(seed: seed)
        let shuffled = urls.shuffled(using: &rng)
        return Array(shuffled.prefix(min(count, shuffled.count)))
    }

    public static func pixelDimensions(at url: URL) -> ImageRecipePixelDimensions? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return ImageRecipePixelDimensions(pixelWidth: w, pixelHeight: h)
    }

    public static func medianP90Ms(_ valuesMs: [Double]) -> (median: Double, p90: Double) {
        guard !valuesMs.isEmpty else { return (0, 0) }
        let sorted = valuesMs.sorted()
        let median = sorted[sorted.count / 2]
        let p90Index = min(sorted.count - 1, Int(ceil(0.9 * Double(sorted.count))) - 1)
        return (median, sorted[max(0, p90Index)])
    }

    public struct PhaseTimingsMs: Equatable {
        public var decodeImageIO: Double
        public var colorToRGB: Double
        public var resize256: Double
        public var normalizeTensor: Double
        public var coreML: Double
        public var indexWrite: Double

        public var total: Double {
            decodeImageIO + colorToRGB + resize256 + normalizeTensor + coreML + indexWrite
        }
    }

    public struct RGBBuffer {
        public var buffer: [UInt8]
        public var width: Int
        public var height: Int
    }

    public static func decodeRGB(url: URL, path: ImageRecipeDecodePath) throws -> (rgb: RGBBuffer, decodeMs: Double, colorMs: Double) {
        let t0 = CFAbsoluteTimeGetCurrent()
        let image: CGImage
        switch path {
        case .fullResolutionNoTransform:
            let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else {
                throw MSigLIPPreprocessorError.sourceImage
            }
            if let dims = pixelDimensions(at: url) {
                try MSigLIPImagePreprocessor.validateControlledDecodeSize(
                    width: dims.pixelWidth,
                    height: dims.pixelHeight
                )
            }
            guard let full = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw MSigLIPPreprocessorError.sourceImage
            }
            image = full
        case .thumbnail512NoTransform:
            image = try thumbnailImage(url: url, maxPixel: 512, transform: false)
        case .thumbnail512WithTransform:
            image = try thumbnailImage(url: url, maxPixel: 512, transform: true)
        case .thumbnail256NoTransform:
            image = try thumbnailImage(url: url, maxPixel: 256, transform: false)
        case .thumbnail256WithTransform:
            image = try thumbnailImage(url: url, maxPixel: 256, transform: true)
        }
        let decodeMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000

        let t1 = CFAbsoluteTimeGetCurrent()
        let rgb = try drawToRGB(image: image)
        let colorMs = (CFAbsoluteTimeGetCurrent() - t1) * 1000
        return (rgb, decodeMs, colorMs)
    }

    public static func pipelineToVector(
        url: URL,
        path: ImageRecipeDecodePath,
        engine: ImageRecipeV2CoreMLEngine,
        index: SemanticIndex?,
        photo: Photo?,
        vectorSpaceID: String
    ) throws -> (vector: Data, timings: PhaseTimingsMs) {
        let decoded = try decodeRGB(url: url, path: path)
        var resizeMs = 0.0
        var rgb256: RGBBuffer
        let edge = MSigLIPImagePreprocessor.edgeSize
        let needsResize = decoded.rgb.width != edge || decoded.rgb.height != edge
        if needsResize {
            let t2 = CFAbsoluteTimeGetCurrent()
            let resized = try PillowBicubicResize.resize(
                rgb: decoded.rgb.buffer,
                inputWidth: decoded.rgb.width,
                inputHeight: decoded.rgb.height,
                outputWidth: edge,
                outputHeight: edge
            )
            resizeMs = (CFAbsoluteTimeGetCurrent() - t2) * 1000
            rgb256 = RGBBuffer(buffer: resized, width: edge, height: edge)
        } else {
            rgb256 = decoded.rgb
        }

        let t3 = CFAbsoluteTimeGetCurrent()
        let pixels = normalizeNCHW(rgb: rgb256.buffer, width: rgb256.width, height: rgb256.height)
        let normalizeMs = (CFAbsoluteTimeGetCurrent() - t3) * 1000

        let t4 = CFAbsoluteTimeGetCurrent()
        let vector = try engine.predict(pixels: pixels)
        let coreMs = (CFAbsoluteTimeGetCurrent() - t4) * 1000

        var writeMs = 0.0
        if let index, let photo {
            let t5 = CFAbsoluteTimeGetCurrent()
            try index.storeValid(photo: photo, vectorSpaceID: vectorSpaceID, vector: vector)
            writeMs = (CFAbsoluteTimeGetCurrent() - t5) * 1000
        }

        return (
            vector,
            PhaseTimingsMs(
                decodeImageIO: decoded.decodeMs,
                colorToRGB: decoded.colorMs,
                resize256: resizeMs,
                normalizeTensor: normalizeMs,
                coreML: coreMs,
                indexWrite: writeMs
            )
        )
    }

    /// Variante de miniature pour la sonde M4 (768, float). Ne change pas les chemins mesurés.
    public static func vector(
        url: URL,
        maxPixel: Int,
        transform: Bool,
        allowFloat: Bool,
        engine: ImageRecipeV2CoreMLEngine
    ) throws -> Data {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: transform,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldAllowFloat: allowFloat,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw MSigLIPPreprocessorError.sourceImage }
        let rgb = try drawToRGB(image: image)
        let edge = MSigLIPImagePreprocessor.edgeSize
        let buffer: [UInt8]
        if rgb.width == edge && rgb.height == edge {
            buffer = rgb.buffer
        } else {
            buffer = try PillowBicubicResize.resize(
                rgb: rgb.buffer,
                inputWidth: rgb.width,
                inputHeight: rgb.height,
                outputWidth: edge,
                outputHeight: edge
            )
        }
        let pixels = normalizeNCHW(rgb: buffer, width: edge, height: edge)
        return try engine.predict(pixels: pixels)
    }

    public static func encodeCurrentRecipe(url: URL, encoder: CoreMLSemanticImageEncoder, photo: Photo) throws -> Data {
        let fp = SemanticSourceFingerprint(
            byteSize: photo.byteSize,
            contentModificationTime: photo.modifiedAt.timeIntervalSince1970
        )
        // Référence historique v1 : le chemin de production encode() est passé en v2.
        return try encoder.encodeHistoricalPillowV1(photo: photo, sourceFileURL: url, fingerprint: fp)
    }

    public static func exportUprightPNG(source: URL, in directory: URL) throws -> URL {
        if let url = RealLibraryOrientedThumbnail.writeUprightPNG(source: source, in: directory) {
            return url
        }
        throw MSigLIPPreprocessorError.sourceImage
    }

    private static func thumbnailImage(url: URL, maxPixel: Int, transform: Bool) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: transform,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw MSigLIPPreprocessorError.sourceImage }
        return image
    }

    private static func drawToRGB(image: CGImage) throws -> RGBBuffer {
        let w = image.width
        let h = image.height
        let stride = w * 4
        var rgba = [UInt8](repeating: 0, count: stride * h)
        let cs = CGColorSpaceCreateDeviceRGB()
        let alpha = image.alphaInfo
        let hasAlpha = alpha != .none && alpha != .noneSkipFirst && alpha != .noneSkipLast
        let bitmapInfo = hasAlpha
            ? CGImageAlphaInfo.premultipliedLast.rawValue
            : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let ctx = CGContext(
            data: &rgba,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: stride,
            space: cs,
            bitmapInfo: bitmapInfo
        ) else { throw MSigLIPPreprocessorError.graphicsContext }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
        if hasAlpha {
            for i in 0..<(w * h) {
                let o4 = i * 4
                let a = Int(rgba[o4 + 3])
                let o3 = i * 3
                if a == 0 {
                    rgb[o3] = 0
                    rgb[o3 + 1] = 0
                    rgb[o3 + 2] = 0
                    continue
                }
                rgb[o3] = UInt8((Int(rgba[o4]) * 255 + a / 2) / a)
                rgb[o3 + 1] = UInt8((Int(rgba[o4 + 1]) * 255 + a / 2) / a)
                rgb[o3 + 2] = UInt8((Int(rgba[o4 + 2]) * 255 + a / 2) / a)
            }
        } else {
            for i in 0..<(w * h) {
                let o4 = i * 4
                let o3 = i * 3
                rgb[o3] = rgba[o4]
                rgb[o3 + 1] = rgba[o4 + 1]
                rgb[o3 + 2] = rgba[o4 + 2]
            }
        }
        return RGBBuffer(buffer: rgb, width: w, height: h)
    }

    private static func normalizeNCHW(rgb: [UInt8], width: Int, height: Int) -> [Float] {
        let count = 3 * width * height
        var out = [Float](repeating: 0, count: count)
        let rescale: Float = 1.0 / 255.0
        let invStd: Float = 1.0 / MSigLIPImagePreprocessor.channelStd
        for y in 0..<height {
            for x in 0..<width {
                let base = (y * width + x) * 3
                for c in 0..<3 {
                    let v = Float(rgb[base + c]) * rescale
                    out[c * width * height + y * width + x] = (v - MSigLIPImagePreprocessor.channelMean) * invStd
                }
            }
        }
        return out
    }
}

public final class ImageRecipeV2CoreMLEngine: @unchecked Sendable {
    private let bundle: SemanticModelBundle
    private let model: MLModel
    private let queue = DispatchQueue(label: "image-recipe-v2-measure.coreml", qos: .userInitiated)

    public init(bundle: SemanticModelBundle) throws {
        self.bundle = bundle
        var configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        guard let loaded = try? MLModel(contentsOf: bundle.compiledModelURL, configuration: configuration) else {
            throw CoreMLSemanticImageEncoderError.modelLoadFailed
        }
        self.model = loaded
    }

    public func predict(pixels: [Float]) throws -> Data {
        try queue.sync {
            let edge = MSigLIPImagePreprocessor.edgeSize
            guard pixels.count == 3 * edge * edge else { throw MSigLIPPreprocessorError.unexpectedSize }
            let array = try MLMultiArray(shape: [1, 3, NSNumber(value: edge), NSNumber(value: edge)], dataType: .float32)
            pixels.withUnsafeBufferPointer { buf in
                array.dataPointer.copyMemory(from: buf.baseAddress!, byteCount: buf.count * MemoryLayout<Float>.size)
            }
            let provider = try MLDictionaryFeatureProvider(dictionary: [
                bundle.manifest.inputFeatureName: MLFeatureValue(multiArray: array),
            ])
            let output = try model.prediction(from: provider)
            guard let feature = output.featureValue(for: bundle.manifest.outputFeatureName),
                  let outArray = feature.multiArrayValue
            else { throw CoreMLSemanticImageEncoderError.missingOutput }
            let dim = bundle.vectorSpace.dimension
            var values = [Float]()
            values.reserveCapacity(dim)
            if outArray.dataType == .float16 {
                let ptr = outArray.dataPointer.assumingMemoryBound(to: Float16.self)
                for i in 0..<dim { values.append(Float(ptr[i])) }
            } else {
                let ptr = outArray.dataPointer.assumingMemoryBound(to: Float.self)
                for i in 0..<dim { values.append(ptr[i]) }
            }
            let normalized = SemanticVectorFP16.l2Normalize(values)
            return try SemanticVectorFP16.encodeL2Unit(normalized, dimension: dim)
        }
    }
}