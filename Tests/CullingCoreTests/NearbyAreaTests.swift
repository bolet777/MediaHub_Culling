import CullingCore
import CullingTestSupport
import XCTest

/// Slice 087 : critère « Photos du même lieu » — distance (T-Distance), critère (T-Match), positions d'une
/// bibliothèque (`LocationSnapshot`).
final class NearbyAreaTests: XCTestCase {
    private let brest = GPSPosition(latitude: 48.3904, longitude: -4.4861)!
    private let paris = GPSPosition(latitude: 48.8566, longitude: 2.3522)!

    /// Point à `meters` plein nord de `origin` : sur un méridien, la distance est exactement l'arc de latitude.
    private func north(of origin: GPSPosition, meters: Double) -> GPSPosition {
        let degrees = meters / NearbyArea.earthRadiusMeters * 180 / .pi
        return GPSPosition(latitude: origin.latitude + degrees, longitude: origin.longitude)!
    }

    private func area(_ radius: NearbyRadius, at center: GPSPosition? = nil) -> NearbyArea {
        NearbyArea(center: center ?? brest, radius: radius, referenceName: "IMG_4821.jpg")
    }

    // MARK: - T-Distance

    func testTDistance_ParisBrestIsAbout505Kilometers() {
        XCTAssertEqual(NearbyArea.distanceMeters(paris, brest), 505_110, accuracy: 1_000)
        XCTAssertEqual(NearbyArea.distanceMeters(brest, paris), NearbyArea.distanceMeters(paris, brest), accuracy: 1e-6)
    }

    func testTDistance_SamePointIsZeroAndOneMetreIsOneMetre() {
        XCTAssertEqual(NearbyArea.distanceMeters(brest, brest), 0)
        XCTAssertEqual(NearbyArea.distanceMeters(brest, north(of: brest, meters: 1)), 1, accuracy: 1e-3)
    }

    func testTDistance_TheAntimeridianIsTheShortArc() {
        let east = GPSPosition(latitude: 0, longitude: 179.99)!
        let west = GPSPosition(latitude: 0, longitude: -179.99)!
        XCTAssertEqual(NearbyArea.distanceMeters(east, west), 2_224, accuracy: 1, "petit arc, pas le tour du monde")
        XCTAssertTrue(area(.km10, at: east).admits(west))
    }

    func testTDistance_EachRadiusIncludesItsBoundToTheMetre() {
        for radius in NearbyRadius.allCases {
            let inside = north(of: brest, meters: radius.meters - 1)
            let outside = north(of: brest, meters: radius.meters + 1)
            XCTAssertTrue(area(radius).admits(brest), "\(radius) : le centre")
            XCTAssertTrue(area(radius).admits(inside), "\(radius) : 1 m sous la borne")
            XCTAssertFalse(area(radius).admits(outside), "\(radius) : 1 m au-delà")
        }
        for radius in NearbyRadius.allCases {
            XCTAssertTrue(radius.contains(meters: radius.meters), "\(radius) : la borne exacte est dedans")
            XCTAssertFalse(radius.contains(meters: radius.meters.nextUp), "\(radius) : juste au-delà, dehors")
        }
        XCTAssertEqual(NearbyRadius.allCases.map(\.kilometers), [1, 10, 50])
    }

    // MARK: - T-Match

    private func photo() -> Photo {
        Photo(
            id: 1, libraryId: 1, relativePath: "a.jpg", fileExtension: "jpg", byteSize: 1,
            modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
    }

    private func matches(_ criteria: FilterCriteria, position: GPSPosition?, calls: inout Int) -> Bool {
        var count = 0
        let result = criteria.matches(
            photo: photo(), decision: nil, hasKeyword: false,
            note: { .unrated(provenance: .none, differs: false, review: nil) }, captureDate: { nil },
            position: { count += 1; return position }
        )
        calls = count
        return result
    }

    func testTMatch_APhotoWithoutPositionNeverMatchesAndThePositionIsReadOnlyWithTheCriterion() {
        var calls = 0
        XCTAssertTrue(matches(FilterCriteria(), position: nil, calls: &calls))
        XCTAssertEqual(calls, 0, "sans critère de lieu, la position n'est pas lue")

        let near = FilterCriteria(nearby: area(.km10))
        XCTAssertTrue(matches(near, position: north(of: brest, meters: 5_000), calls: &calls))
        XCTAssertEqual(calls, 1)
        XCTAssertFalse(matches(near, position: north(of: brest, meters: 20_000), calls: &calls))
        XCTAssertFalse(matches(near, position: nil, calls: &calls), "sans position : jamais")
    }

    func testTMatch_ALocationIsACriterionButIsNeverSavable() {
        let near = FilterCriteria(nearby: area(.km1))
        XCTAssertFalse(near.isEmpty)
        XCTAssertFalse(near.isSavable, "aucune règle de collection ne sait écrire le lieu")
        XCTAssertFalse(FilterCriteria(decisions: [.keep], nearby: area(.km1)).isSavable)
        XCTAssertFalse(FilterCriteria(keyword: ["Lieux"], nearby: area(.km1)).isKeywordOnly)
        XCTAssertTrue(FilterCriteria(decisions: [.keep]).isSavable, "sans lieu : inchangé")
        XCTAssertNil(CollectionRule.encoding(of: near), "rien à encoder")
    }

    // MARK: - LocationSnapshot

    func testTheSnapshotHoldsPositionsAndReadPhotosWithoutOne() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary(name: "Lieux")
        let other = try store.addLibrary(name: "Autre")
        let photos = try store.insertPhotos(4, inLibrary: library.id)
        let elsewhere = try store.insertPhotos(1, inLibrary: other.id)
        func read(_ photo: Photo, _ location: LocationRead) throws {
            try store.catalog.writeKeywordRead(PhotoKeywordRead(
                imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: .read,
                keywords: [], people: PeopleExtraction(), capture: .undated, location: location
            ), forPhoto: photo.id)
        }
        try read(photos[0], .located(brest))
        try read(photos[1], .unlocated)
        try read(photos[2], .unreadable)
        try read(elsewhere[0], .located(paris))
        let snapshot = try store.catalog.locationSnapshot(inLibrary: library.id)
        XCTAssertEqual(snapshot.positions, [photos[0].id: brest])
        XCTAssertEqual(snapshot.readWithoutPosition, [photos[1].id, photos[2].id], "photos[3] : pas encore lue")
    }
}
