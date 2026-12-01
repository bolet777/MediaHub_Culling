import CoreGraphics
import Foundation
import ImageIO

/// Image décodée, transmissible entre tâches. `CGImage` est immuable.
public struct LoadedImage: @unchecked Sendable {
    public let cgImage: CGImage
    public var width: Int { cgImage.width }
    public var height: Int { cgImage.height }

    public init(_ cgImage: CGImage) { self.cgImage = cgImage }
}

public enum ImageDecodingError: Error, Equatable {
    case unreadable
}

/// Lecture d'images par ImageIO. Ne fait que lire le fichier.
public enum ImageDecoder {
    /// ImageIO reconnaît-il une image dans ce fichier ? Ne décode pas les pixels.
    public static func isReadable(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(
            url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary
        ), CGImageSourceGetCount(source) > 0,
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        let width = properties[kCGImagePropertyPixelWidth] as? Int,
        let height = properties[kCGImagePropertyPixelHeight] as? Int else { return false }
        return width > 0 && height > 0
    }

    /// Image réduite à `maxPixel` sur son grand côté, orientation appliquée.
    /// Le décodage a lieu ici, pas à l'affichage.
    public static func thumbnail(of url: URL, maxPixel: Int) throws -> LoadedImage {
        guard let source = CGImageSourceCreateWithURL(
            url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary
        ) else { throw ImageDecodingError.unreadable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImageDecodingError.unreadable
        }
        return LoadedImage(image)
    }
}
