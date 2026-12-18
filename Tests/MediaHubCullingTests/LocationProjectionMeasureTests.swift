import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 087, SC-004 : temps de recalcul de la grille (`LibraryProjection.base`) sur une bibliothèque réelle, sans et
/// avec le filtre de lieu. **Ne tourne que sur demande explicite** : `CULLING_087_MEASURE_CATALOG` désigne le dossier
/// d'une **copie** du catalogue (jamais celui de l'application), `CULLING_087_MEASURE_REPORT` le fichier du rapport.
/// Rien n'est écrit dans le catalogue ; aucun fichier de photo n'est lu.
@MainActor
final class LocationProjectionMeasureTests: XCTestCase {
    private static let library = "Librairie"
    private static let runs = 15

    func testMeasureTheProjectionWithAndWithoutALocation() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["CULLING_087_MEASURE_CATALOG"],
              let reportPath = environment["CULLING_087_MEASURE_REPORT"]
        else { throw XCTSkip("CULLING_087_MEASURE_CATALOG et CULLING_087_MEASURE_REPORT pour lancer la mesure.") }
        XCTAssertFalse(directory.contains("/Library/Containers/"), "jamais le catalogue de l'application")
        let catalog = try Catalog(directory: URL(fileURLWithPath: directory))
        let library = try XCTUnwrap(try catalog.libraries().first { $0.name == Self.library })
        let photos = try catalog.photos(inLibrary: library.id)
        let pairs = try catalog.capturePairs(inLibrary: library.id)
        let decisions = try catalog.decisions(inLibrary: library.id)
        let loadStart = Date()
        let locations = try catalog.locationSnapshot(inLibrary: library.id)
        let loadSeconds = Date().timeIntervalSince(loadStart)
        let days = CaptureDaySnapshot(days: try catalog.captureDays(inLibrary: library.id))
        let periodIndex = PeriodIndex.build(from: photos)
        // Centre : la photo géolocalisée la plus récente (chemin le plus grand), stable d'une mesure à l'autre.
        let reference = try XCTUnwrap(photos.filter { locations.positions[$0.id] != nil }.max { $0.relativePath < $1.relativePath })
        let center = try XCTUnwrap(locations.positions[reference.id])

        func input(_ filters: FilterCriteria, places: LocationSnapshot?, dated: Bool = false) -> LibraryProjection.Input {
            LibraryProjection.Input(
                photos: photos, scope: .library, periodIndex: periodIndex, filters: filters, filterKeywordIDs: [],
                decisions: decisions, displayedNote: { _ in .unrated(provenance: .none, differs: false, review: nil) },
                capturePairs: pairs, sortDirection: .descending, captureDays: dated ? days : nil, locations: places
            )
        }
        func median(_ input: LibraryProjection.Input) -> (ms: Double, shown: Int) {
            var times: [Double] = []
            var shown = 0
            for _ in 0 ..< Self.runs {
                let start = Date()
                shown = LibraryProjection.base(input).entries.count
                times.append(Date().timeIntervalSince(start) * 1000)
            }
            return (times.sorted()[times.count / 2], shown)
        }
        func near(_ radius: NearbyRadius) -> NearbyArea {
            NearbyArea(center: center, radius: radius, referenceName: reference.relativePath)
        }

        let years = CaptureDayRange(CaptureDay(isoText: "2022-01-01")!, CaptureDay(isoText: "2025-12-31")!)
        let cases: [(String, LibraryProjection.Input)] = [
            ("Sans filtre, positions non observées (comme avant la slice)", input(FilterCriteria(), places: nil)),
            ("Lieu 1 km", input(FilterCriteria(nearby: near(.km1)), places: locations)),
            ("Lieu 10 km", input(FilterCriteria(nearby: near(.km10)), places: locations)),
            ("Lieu 50 km", input(FilterCriteria(nearby: near(.km50)), places: locations)),
            ("Lieu 50 km + date 2022 → 2025", input(FilterCriteria(captureDays: years, nearby: near(.km50)), places: locations, dated: true)),
            ("Date 2022 → 2025 seule (référence, 081)", input(FilterCriteria(captureDays: years), places: nil, dated: true)),
        ]
        var report = """
        # Mesure SC-004, slice 087

        Copie du catalogue : `\(directory)`. Bibliothèque « \(Self.library) » : \(photos.count) photos, \
        \(locations.positions.count) avec position. Centre : `\(reference.relativePath)`.
        Build debug (`swift test`), médiane de \(Self.runs) calculs de `LibraryProjection.base`, portée « bibliothèque ».
        Lecture des positions (`locationSnapshot`, une fois par observation) : \(Int((loadSeconds * 1000).rounded())) ms.

        | Cas | Médiane (ms) | Entrées |
        |---|---:|---:|

        """
        for (title, input) in cases {
            let result = median(input)
            report += "| \(title) | \(String(format: "%.1f", result.ms)) | \(result.shown) |\n"
        }
        try report.write(toFile: reportPath, atomically: true, encoding: .utf8)
    }
}
