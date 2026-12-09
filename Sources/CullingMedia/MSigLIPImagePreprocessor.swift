import CoreGraphics
import Foundation
import ImageIO

/// Prétraitement mSigLIP aligné POC (`pillow-bicubic-v1`).
///
/// Limites documentées : pas de transposition EXIF explicite (même choix que SiglipImageProcessor slow
/// + `convert("RGB")`) ; alpha conservé sans composite sur fond ; profils ICC non réappliqués.
public enum MSigLIPPreprocessorError: Error, Equatable {
    case sourceImage
    case graphicsContext
    case unexpectedSize
    case unsupportedPixelFormat
    /// Image trop grande pour un tampon plein format contrôlé (voir `maxDecodePixels`).
    case resourceLimitExceeded
}

public struct MSigLIPImagePreprocessor: Sendable {
    public static let edgeSize = 256
    /// Plafond documenté : tampon RGB 8 bits avant bicubique (pas un plafond RSS global).
    public static let maxDecodeDimension = 16_384
    public static let maxDecodePixels = 48_000_000
    public static let channelMean: Float = 0.5
    public static let channelStd: Float = 0.5

    public init() {}

    public func pixelValuesNCHW(fileURL: URL) throws -> [Float] {
        let rgb = try decodeInteriorRGB(url: fileURL)
        let resized = try PillowBicubicResize.resize(
            rgb: rgb.buffer,
            inputWidth: rgb.width,
            inputHeight: rgb.height,
            outputWidth: Self.edgeSize,
            outputHeight: Self.edgeSize
        )
        return normalizeNCHW(rgb: resized, width: Self.edgeSize, height: Self.edgeSize)
    }

    private struct RGBBuffer {
        var buffer: [UInt8]
        var width: Int
        var height: Int
    }

    private func decodeInteriorRGB(url: URL) throws -> RGBBuffer {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldAllowFloat: false,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else {
            throw MSigLIPPreprocessorError.sourceImage
        }
        try Self.rejectOversizedImage(source: source)
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw MSigLIPPreprocessorError.sourceImage
        }

        let alpha = image.alphaInfo
        let hasAlpha = alpha != .none && alpha != .noneSkipFirst && alpha != .noneSkipLast
        if hasAlpha { return try readRGBAFlattened(image: image) }
        return try drawOpaqueRGB(image: image)
    }

    private func readRGBAFlattened(image: CGImage) throws -> RGBBuffer {
        let w = image.width
        let h = image.height
        let stride = w * 4
        var rgba = [UInt8](repeating: 0, count: stride * h)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: stride,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw MSigLIPPreprocessorError.graphicsContext }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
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
        return RGBBuffer(buffer: rgb, width: w, height: h)
    }

    private func drawOpaqueRGB(image: CGImage) throws -> RGBBuffer {
        let w = image.width
        let h = image.height
        let stride = w * 4
        var rgba = [UInt8](repeating: 0, count: stride * h)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: stride,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw MSigLIPPreprocessorError.graphicsContext }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
        for i in 0..<(w * h) {
            let o4 = i * 4
            let o3 = i * 3
            rgb[o3] = rgba[o4]
            rgb[o3 + 1] = rgba[o4 + 1]
            rgb[o3 + 2] = rgba[o4 + 2]
        }
        return RGBBuffer(buffer: rgb, width: w, height: h)
    }

    /// Contrôle dimensions / overflow avant allocation d’un tampon RGB plein format.
    public static func validateControlledDecodeSize(width: Int, height: Int) throws {
        guard width > 0, height > 0 else { throw MSigLIPPreprocessorError.sourceImage }
        guard width <= maxDecodeDimension, height <= maxDecodeDimension else {
            throw MSigLIPPreprocessorError.resourceLimitExceeded
        }
        let pixels = Int64(width) * Int64(height)
        guard pixels <= Int64(maxDecodePixels) else {
            throw MSigLIPPreprocessorError.resourceLimitExceeded
        }
        let rgbBytes = pixels * 3
        guard rgbBytes <= Int64(maxDecodePixels) * 3 else {
            throw MSigLIPPreprocessorError.resourceLimitExceeded
        }
    }

    private static func rejectOversizedImage(source: CGImageSource) throws {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int
        else { throw MSigLIPPreprocessorError.sourceImage }
        try validateControlledDecodeSize(width: width, height: height)
    }

    private func normalizeNCHW(rgb: [UInt8], width: Int, height: Int) -> [Float] {
        let count = 3 * width * height
        var out = [Float](repeating: 0, count: count)
        let rescale: Float = 1.0 / 255.0
        let invStd: Float = 1.0 / Self.channelStd
        for y in 0..<height {
            for x in 0..<width {
                let base = (y * width + x) * 3
                for c in 0..<3 {
                    let v = Float(rgb[base + c]) * rescale
                    out[c * width * height + y * width + x] = (v - Self.channelMean) * invStd
                }
            }
        }
        return out
    }
}