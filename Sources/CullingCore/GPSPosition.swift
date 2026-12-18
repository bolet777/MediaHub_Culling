import Foundation

// Slice 085 : position GPS lue dans l'image. Types purs : aucun fichier, aucune base, aucun ImageIO
// (`specs/085-position-gps/spec.md`, « Règle de la position »).

/// Latitude et longitude signées, en degrés décimaux. Toujours dans les bornes, jamais `0,0`.
public struct GPSPosition: Hashable, Sendable, CustomStringConvertible {
    public let latitude: Double
    public let longitude: Double

    public static let latitudes = -90.0 ... 90.0
    public static let longitudes = -180.0 ... 180.0

    /// `nil` hors bornes, pour une valeur non finie, ou pour `0,0` (GPS sans signal, décision Q2). Une seule
    /// coordonnée nulle reste une position (équateur, méridien de Greenwich).
    public init?(latitude: Double, longitude: Double) {
        guard latitude.isFinite, longitude.isFinite,
              Self.latitudes.contains(latitude), Self.longitudes.contains(longitude),
              !(latitude == 0 && longitude == 0)
        else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    public var description: String { "\(latitude), \(longitude)" }
}

/// Issue de la lecture de la position d'une photo.
public enum LocationRead: Sendable, Equatable {
    case located(GPSPosition)
    /// Fichier lu, aucune position utilisable.
    case unlocated
    /// Le fichier n'a pas pu être lu.
    case unreadable

    public var position: GPSPosition? {
        if case let .located(position) = self { return position }
        return nil
    }
}

/// Applique la règle de la position aux valeurs du dictionnaire GPS rendu par ImageIO, déjà extraites
/// (EXIF, sinon XMP intégré : c'est ImageIO qui choisit, constat CT-1).
public enum GPSPositionParser {
    /// Verdict détaillé, pour la mesure de fin de slice : un `unlocated` y garde son motif.
    public enum Verdict: Sendable, Equatable {
        case located(GPSPosition)
        /// Pas de dictionnaire GPS, ou latitude ou longitude absente.
        case absent
        /// Référence absente, ou autre que `N`/`S` et `E`/`W`.
        case badReference
        /// Valeur non finie, négative (le fichier porte des valeurs sans signe), ou hors bornes après signe.
        case outOfRange
        /// `0,0` (décision Q2).
        case zeroZero

        public var read: LocationRead {
            if case let .located(position) = self { return .located(position) }
            return .unlocated
        }
    }

    public static func verdict(
        latitude: Double?, latitudeRef: String?, longitude: Double?, longitudeRef: String?
    ) -> Verdict {
        guard let latitude, let longitude else { return .absent }
        guard let latitudeSign = sign(latitudeRef, positive: "N", negative: "S"),
              let longitudeSign = sign(longitudeRef, positive: "E", negative: "W")
        else { return .badReference }
        guard latitude.isFinite, longitude.isFinite, latitude >= 0, longitude >= 0 else { return .outOfRange }
        let signedLatitude = latitudeSign * latitude
        let signedLongitude = longitudeSign * longitude
        if signedLatitude == 0, signedLongitude == 0 { return .zeroZero }
        guard let position = GPSPosition(latitude: signedLatitude, longitude: signedLongitude) else { return .outOfRange }
        return .located(position)
    }

    public static func read(
        latitude: Double?, latitudeRef: String?, longitude: Double?, longitudeRef: String?
    ) -> LocationRead {
        verdict(latitude: latitude, latitudeRef: latitudeRef, longitude: longitude, longitudeRef: longitudeRef).read
    }

    /// Une lettre exactement, sans tenir compte de la casse. Une référence absente ne se devine pas.
    private static func sign(_ reference: String?, positive: String, negative: String) -> Double? {
        switch reference?.uppercased() {
        case positive: return 1
        case negative: return -1
        default: return nil
        }
    }
}
