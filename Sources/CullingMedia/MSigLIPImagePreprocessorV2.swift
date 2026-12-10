import CoreGraphics
import Foundation
import ImageIO

/// Recette `exif-thumb512-bicubic-v2` : miniature ImageIO redressée, puis bicubique 256.
///
/// Absence d’EXIF, ou valeur d’orientation hors 1…8 : ImageIO n’applique pas de rotation
/// (équivalent orientation 1). Un fichier illisible échoue pour cette photo seulement.
/// Décomposition opt-in slice 044 (étape 0) — sans impact si non journalisée.
public struct MSigLIPPreprocessorV2PhaseTimings: Sendable, Equatable {
    public var decodeImageIOMs: Double
    public var colorToRGBMs: Double
    public var bicubicResizeMs: Double
    public var normalizeMs: Double

    public var postDecodeMs: Double { colorToRGBMs + bicubicResizeMs + normalizeMs }
}

public struct MSigLIPImagePreprocessorV2: Sendable {
    public static let thumbnailMaxPixelSize = 512
    public static let recipeID = "exif-thumb512-bicubic-v2"

    public init() {}

    public func pixelValuesNCHW(fileURL: URL) throws -> [Float] {
        try pixelValuesNCHW(fileURL: fileURL, recordPhases: nil)
    }

    func pixelValuesNCHW(
        fileURL: URL,
        recordPhases: (@Sendable (MSigLIPPreprocessorV2PhaseTimings) -> Void)?
    ) throws -> [Float] {
        let decodeStart = CFAbsoluteTimeGetCurrent()
        let image = try thumbnail(url: fileURL)
        let decodeMs = (CFAbsoluteTimeGetCurrent() - decodeStart) * 1000
        try MSigLIPImagePreprocessor.validateControlledDecodeSize(width: image.width, height: image.height)
        let rgbStart = CFAbsoluteTimeGetCurrent()
        let rgb = try rgb8(image: image)
        let rgbMs = (CFAbsoluteTimeGetCurrent() - rgbStart) * 1000
        let edge = MSigLIPImagePreprocessor.edgeSize
        let resizeStart = CFAbsoluteTimeGetCurrent()
        let resized = try PillowBicubicResize.resize(
            rgb: rgb.buffer,
            inputWidth: rgb.width,
            inputHeight: rgb.height,
            outputWidth: edge,
            outputHeight: edge
        )
        let resizeMs = (CFAbsoluteTimeGetCurrent() - resizeStart) * 1000
        let normalizeStart = CFAbsoluteTimeGetCurrent()
        let normalized = normalizeNCHW(rgb: resized, width: edge, height: edge)
        let normalizeMs = (CFAbsoluteTimeGetCurrent() - normalizeStart) * 1000
        recordPhases?(MSigLIPPreprocessorV2PhaseTimings(
            decodeImageIOMs: decodeMs,
            colorToRGBMs: rgbMs,
            bicubicResizeMs: resizeMs,
            normalizeMs: normalizeMs
        ))
        return normalized
    }

    private func thumbnail(url: URL) throws -> CGImage {
        let openOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, openOptions as CFDictionary) else {
            throw MSigLIPPreprocessorError.sourceImage
        }
        try rejectOversizedSource(source)
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.thumbnailMaxPixelSize,
            kCGImageSourceShouldCache: false,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            throw MSigLIPPreprocessorError.sourceImage
        }
        return image
    }

    private func rejectOversizedSource(_ source: CGImageSource) throws {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int
        else { throw MSigLIPPreprocessorError.sourceImage }
        try MSigLIPImagePreprocessor.validateControlledDecodeSize(width: width, height: height)
    }

    private struct RGBBuffer {
        var buffer: [UInt8]
        var width: Int
        var height: Int
    }

    /// Même aplatissement alpha que la recette v1 (fond noir si alpha nul).
    private func rgb8(image: CGImage) throws -> RGBBuffer {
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

    private func normalizeNCHW(rgb: [UInt8], width: Int, height: Int) -> [Float] {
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
