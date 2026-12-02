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
    /// Le fichier n'existe plus (supprimé ou déplacé depuis la liste), à distinguer d'un fichier illisible.
    case missing
}

/// Ce que l'en-tête d'une image dit d'elle, **sans décoder un seul pixel** (slice 009).
public struct ImageHeader: Equatable, Sendable {
    /// Dimensions **stockées** dans le fichier.
    public let pixelWidth: Int
    public let pixelHeight: Int
    /// Orientation EXIF, 1 à 8 (1 si absente).
    public let orientation: Int
    /// Profondeur d'un canal, en bits (8 si absente).
    public let bitDepth: Int

    public init(pixelWidth: Int, pixelHeight: Int, orientation: Int = 1, bitDepth: Int = 8) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.orientation = (1...8).contains(orientation) ? orientation : 1
        self.bitDepth = bitDepth > 0 ? bitDepth : 8
    }

    /// Dimensions de l'image **orientée** : celles que la personne voit (5 à 8 échangent largeur et hauteur).
    public var orientedWidth: Int { orientation >= 5 ? pixelHeight : pixelWidth }
    public var orientedHeight: Int { orientation >= 5 ? pixelWidth : pixelHeight }

    /// Poids pour la limite de mémoire : pixels × octets par canal (16 bits = ×2, 32 bits = ×4), l'image de
    /// référence étant du 8 bits (`research.md`, section 5). Calculé sans débordement.
    public var weightedPixels: Int {
        let (product, overflow) = orientedWidth.multipliedReportingOverflow(by: orientedHeight)
        let weight = max(1, bitDepth / 8)
        let (total, overflow2) = product.multipliedReportingOverflow(by: weight)
        return overflow || overflow2 ? Int.max : total
    }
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

    /// Lit l'en-tête (dimensions, orientation, profondeur) **sans décoder** les pixels.
    /// `missing` si le fichier n'existe plus, `unreadable` si ImageIO n'y trouve pas d'image.
    public static func header(of url: URL) throws -> ImageHeader {
        guard let source = CGImageSourceCreateWithURL(
            url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary
        ), CGImageSourceGetCount(source) > 0,
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
            as? [CFString: Any],
        let width = properties[kCGImagePropertyPixelWidth] as? Int,
        let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0
        else {
            throw FileManager.default.fileExists(atPath: url.path) ? ImageDecodingError.unreadable : ImageDecodingError.missing
        }
        return ImageHeader(
            pixelWidth: width, pixelHeight: height,
            orientation: properties[kCGImagePropertyOrientation] as? Int ?? 1,
            bitDepth: properties[kCGImagePropertyDepth] as? Int ?? 8
        )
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
