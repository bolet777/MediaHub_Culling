import CullingCore
import Foundation
import ImageIO

/// Lit les faits de prise de vue d'un fichier déjà candidat. Lecture seule.
/// Un JPEG annoté ici ne prouve pas qu'un DNG d'appareil se décode.
public enum CaptureMetadata {
    public static func facts(at url: URL) -> CaptureFacts {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        else { return .absent }
        let original = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        let digitized = exif[kCGImagePropertyExifDateTimeDigitized] as? String
        let instant = (original ?? digitized).flatMap(CaptureInstantParser.parse)
        return CaptureFacts(
            instant: instant,
            serial: exif[kCGImagePropertyExifBodySerialNumber] as? String,
            uniqueID: exif[kCGImagePropertyExifImageUniqueID] as? String
        )
    }
}
