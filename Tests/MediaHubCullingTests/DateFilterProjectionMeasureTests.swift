import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 081, SC-004 : temps de recalcul de la grille (`LibraryProjection.base`) sur une bibliothèque réelle, sans et
/// avec le filtre de date. **Ne tourne que sur demande explicite** : `CULLING_081_MEASURE_CATALOG` désigne le dossier
/// d'une **copie** du catalogue (jamais celui de l'application), `CULLING_081_MEASURE_REPORT` le fichier du rapport.
/// Rien n'est écrit dans le catalogue ; aucun fichier de photo n'est lu.
@MainActor
final class DateFilterProjectionMeasureTests: XCTestCase {
    private static let library = "Librairie"
    private static let runs = 15

    func testMeasureTheProjectionWithAndWithoutADate() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["CULLING_081_MEASURE_CATALOG"],
              let reportPath = environment["CULLING_081_MEASURE_REPORT"]
        else { throw XCTSkip("CULLING_081_MEASURE_CATALOG et CULLING_081_MEASURE_REPORT pour lancer la mesure.") }
        XCTAssertFalse(directory.contains("/Library/Containers/"), "jamais le catalogue de l'application")
        let catalog = try Catalog(directory: URL(fileURLWithPath: directory))
        let library = try XCTUnwrap(try catalog.libraries().first { $0.name == Self.library })
        let photos = try catalog.photos(inLibrary: library.id)
        let pairs = try catalog.capturePairs(inLibrary: library.id)
        let decisions = try catalog.decisions(inLibrary: library.id)
        let loadStart = Date()
        let days = try catalog.captureDays(inLibrary: library.id)
        let loadSeconds = Date().timeIntervalSince(loadStart)
        let snapshot = CaptureDaySnapshot(days: days)
        let periodIndex = PeriodIndex.build(from: photos)

        func input(_ filters: FilterCriteria, days: CaptureDaySnapshot?) -> LibraryProjection.Input {
            LibraryProjection.Input(
                photos: photos, scope: .library, periodIndex: periodIndex, filters: filters, filterKeywordIDs: [],
                decisions: decisions, displayedNote: { _ in .unrated(provenance: .none, differs: false, review: nil) },
                capturePairs: pairs, sortDirection: .descending, captureDays: days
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

        let summer = CaptureDayRange(CaptureDay(isoText: "2023-07-01")!, CaptureDay(isoText: "2023-08-31")!)
        let cases: [(String, LibraryProjection.Input)] = [
            ("Sans filtre, jours non observés (comme avant la slice)", input(FilterCriteria(), days: nil)),
            ("Sans filtre, jours observés (sous-partie Date visible)", input(FilterCriteria(), days: snapshot)),
            ("Date 01/07 → 31/08/2023", input(FilterCriteria(captureDays: summer), days: snapshot)),
            ("Date + « Conserver »", input(FilterCriteria(decisions: [.keep], captureDays: summer), days: snapshot)),
            ("« Conserver » seul (référence, filtre existant)", input(FilterCriteria(decisions: [.keep]), days: nil)),
        ]
        var report = """
        # Mesure SC-004, slice 081

        Copie du catalogue : `\(directory)`. Bibliothèque « \(Self.library) » : \(photos.count) photos, \(days.count) datées.
        Build debug (`swift test`), médiane de \(Self.runs) calculs de `LibraryProjection.base`, portée « bibliothèque ».
        Lecture des jours (`captureDays`, une fois par observation) : \(Int((loadSeconds * 1000).rounded())) ms.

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
