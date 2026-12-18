import Foundation

// Slice 087 : critère « Photos du même lieu » (`specs/087-photos-a-proximite/spec.md`, FR-001). Type pur : ni base,
// ni fichier. Le centre est figé au geste ; seul un critère de la barre, jamais une règle de collection.

/// Les trois rayons proposés (décision de l'auteur : pas de saisie libre).
public enum NearbyRadius: Int, CaseIterable, Sendable, Hashable {
    case km1 = 1
    case km10 = 10
    case km50 = 50

    /// Rayon en kilomètres, pour l'affichage.
    public var kilometers: Int { rawValue }

    /// Rayon en mètres, pour le calcul.
    public var meters: Double { Double(rawValue) * 1_000 }

    /// Une distance est dans le rayon si elle lui est au plus égale (borne incluse).
    public func contains(meters distance: Double) -> Bool { distance <= meters }
}

/// Un disque autour d'une position : les photos dont la position est à `radius` au plus du centre.
public struct NearbyArea: Equatable, Sendable {
    public var center: GPSPosition
    public var radius: NearbyRadius
    /// Nom du fichier de la photo de référence au moment du geste. Affichage seulement, sans effet sur le calcul.
    public var referenceName: String

    public init(center: GPSPosition, radius: NearbyRadius, referenceName: String) {
        self.center = center
        self.radius = radius
        self.referenceName = referenceName
    }

    /// Distance orthodromique au plus égale au rayon (borne incluse).
    public func admits(_ position: GPSPosition) -> Bool {
        radius.contains(meters: Self.distanceMeters(center, position))
    }

    /// Rayon terrestre moyen (UGGI), en mètres.
    public static let earthRadiusMeters = 6_371_008.8

    /// Distance du petit arc entre deux positions (haversine), en mètres. Juste de part et d'autre de l'antiméridien.
    public static func distanceMeters(_ a: GPSPosition, _ b: GPSPosition) -> Double {
        let radians = Double.pi / 180
        let lat1 = a.latitude * radians, lat2 = b.latitude * radians
        let dLat = lat2 - lat1
        let dLon = (b.longitude - a.longitude) * radians
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadiusMeters * asin(min(1, h.squareRoot()))
    }
}
