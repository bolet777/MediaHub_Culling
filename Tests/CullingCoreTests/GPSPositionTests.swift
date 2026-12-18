import CullingCore
import XCTest

/// Slice 085, T-Parse : la règle de la position, sur des valeurs déjà extraites du dictionnaire GPS. Couvre aussi
/// les cas qu'une fixture ImageIO ne peut pas porter (constat CT-1) : référence absente ou inconnue, longitude
/// au-delà de 180, valeur négative.
final class GPSPositionTests: XCTestCase {
    private func verdict(
        _ latitude: Double?, _ latitudeRef: String?, _ longitude: Double?, _ longitudeRef: String?
    ) -> GPSPositionParser.Verdict {
        GPSPositionParser.verdict(latitude: latitude, latitudeRef: latitudeRef, longitude: longitude, longitudeRef: longitudeRef)
    }

    private func position(_ latitude: Double, _ longitude: Double) -> GPSPositionParser.Verdict {
        .located(GPSPosition(latitude: latitude, longitude: longitude)!)
    }

    func testTheReferenceGivesTheSign() {
        XCTAssertEqual(verdict(48.85837, "N", 2.29448, "E"), position(48.85837, 2.29448))
        XCTAssertEqual(verdict(33.8688, "S", 151.2093, "E"), position(-33.8688, 151.2093))
        XCTAssertEqual(verdict(40.7128, "N", 74.006, "W"), position(40.7128, -74.006))
        XCTAssertEqual(verdict(33.8688, "S", 74.006, "W"), position(-33.8688, -74.006))
    }

    func testTheReferenceIgnoresCaseButIsNeverGuessed() {
        XCTAssertEqual(verdict(48.85837, "n", 2.29448, "e"), position(48.85837, 2.29448))
        XCTAssertEqual(verdict(48.85837, nil, 2.29448, "E"), .badReference)
        XCTAssertEqual(verdict(48.85837, "N", 2.29448, nil), .badReference)
        XCTAssertEqual(verdict(48.85837, "E", 2.29448, "N"), .badReference, "références inversées")
        XCTAssertEqual(verdict(48.85837, "X", 2.29448, "E"), .badReference)
        XCTAssertEqual(verdict(48.85837, "", 2.29448, "E"), .badReference)
        XCTAssertEqual(verdict(48.85837, "NN", 2.29448, "E"), .badReference, "une lettre exactement")
        XCTAssertEqual(verdict(48.85837, "North", 2.29448, "E"), .badReference)
    }

    func testAMissingValueIsAbsent() {
        XCTAssertEqual(verdict(nil, nil, nil, nil), .absent)
        XCTAssertEqual(verdict(nil, "N", 2.29448, "E"), .absent)
        XCTAssertEqual(verdict(48.85837, "N", nil, "E"), .absent)
    }

    func testZeroZeroIsNoPositionButOneZeroIsAPosition() {
        XCTAssertEqual(verdict(0, "N", 0, "E"), .zeroZero)
        XCTAssertEqual(verdict(0, "S", 0, "W"), .zeroZero)
        XCTAssertEqual(verdict(0, "N", 2.29448, "E"), position(0, 2.29448), "équateur")
        XCTAssertEqual(verdict(48.85837, "N", 0, "W"), position(48.85837, 0), "méridien de Greenwich")
        XCTAssertNil(GPSPosition(latitude: 0, longitude: 0))
    }

    func testTheBoundsAreInclusiveAndCheckedAfterTheSign() {
        XCTAssertEqual(verdict(90, "N", 180, "E"), position(90, 180))
        XCTAssertEqual(verdict(90, "S", 180, "W"), position(-90, -180))
        XCTAssertEqual(verdict(90.000001, "N", 2, "E"), .outOfRange)
        XCTAssertEqual(verdict(123, "N", 2, "E"), .outOfRange)
        XCTAssertEqual(verdict(48, "N", 180.000001, "E"), .outOfRange)
        XCTAssertEqual(verdict(48, "N", 200, "W"), .outOfRange)
    }

    /// Le fichier porte des valeurs sans signe (EXIF) : une valeur négative n'est pas interprétée.
    func testANegativeOrNonFiniteValueIsRefused() {
        XCTAssertEqual(verdict(-33.8688, "S", 74.006, "W"), .outOfRange)
        XCTAssertEqual(verdict(33.8688, "S", -74.006, "W"), .outOfRange)
        XCTAssertEqual(verdict(.nan, "N", 2, "E"), .outOfRange)
        XCTAssertEqual(verdict(48, "N", .infinity, "E"), .outOfRange)
    }

    func testEveryRefusalReadsAsUnlocated() {
        for refused: GPSPositionParser.Verdict in [.absent, .badReference, .outOfRange, .zeroZero] {
            XCTAssertEqual(refused.read, .unlocated)
        }
        XCTAssertEqual(
            GPSPositionParser.read(latitude: 48.85837, latitudeRef: "N", longitude: 2.29448, longitudeRef: "E"),
            .located(GPSPosition(latitude: 48.85837, longitude: 2.29448)!)
        )
    }

    func testTheValueIsKeptWithoutRounding() {
        let read = GPSPositionParser.read(latitude: 48.858374123, latitudeRef: "N", longitude: 2.294481987, longitudeRef: "E")
        XCTAssertEqual(read.position?.latitude, 48.858374123)
        XCTAssertEqual(read.position?.longitude, 2.294481987)
    }
}
