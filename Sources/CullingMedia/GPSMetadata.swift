import CullingCore
import Foundation
import ImageIO

/// Slice 085 : position GPS des propriétés d'image rendues par ImageIO. Lecture seule, aucune ouverture de fichier :
/// les propriétés sont celles que la passe de lecture a déjà obtenues pour la date.
public enum GPSMetadata {
    /// Le dictionnaire GPS rendu par ImageIO : celui de l'EXIF, sinon celui qu'ImageIO fabrique depuis un XMP
    /// intégré (constat CT-1). Aucun `.xmp` voisin.
    public static func verdict(in properties: [CFString: Any]?) -> GPSPositionParser.Verdict {
        let gps = properties?[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        return GPSPositionParser.verdict(
            latitude: (gps?[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue,
            latitudeRef: gps?[kCGImagePropertyGPSLatitudeRef] as? String,
            longitude: (gps?[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue,
            longitudeRef: gps?[kCGImagePropertyGPSLongitudeRef] as? String
        )
    }

    /// `GPSStatus` tel qu'écrit (`A` ou `V`), pour la mesure seulement : il ne décide rien (Q-B).
    public static func status(in properties: [CFString: Any]?) -> String? {
        (properties?[kCGImagePropertyGPSDictionary] as? [CFString: Any])?[kCGImagePropertyGPSStatus] as? String
    }
}
