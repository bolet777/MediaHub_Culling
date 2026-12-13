import CullingCore
import CullingTestSupport
import XCTest

/// Slice 007, T006 : **mesure**, pas test de performance. Elle chronomètre en mémoire la construction de
/// `PeriodIndex` et le filtre d'une période sur 50 000 puis 100 000 chemins synthétiques, et **affiche** les durées.
/// Aucune assertion de temps : seule la **justesse** (les sommes) est vérifiée, pour que la suite ne devienne jamais
/// instable selon la machine. Les durées sont consignées dans `verification.md` avec leurs conditions.
///
/// Ce que cette mesure **est** : le temps de la fonction pure, sur des chemins fabriqués, sur cette machine, dans la
/// configuration de compilation indiquée, à vide (sans interface, sans base, sans autre travail concurrent).
/// Ce qu'elle **n'est pas** : une validation des performances de l'application (rendu de la barre latérale, lecture du
/// catalogue, découverte, défilement), ni un chiffre sur une vraie bibliothèque.
final class PeriodIndexMeasureTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try CullingMeasureTestsGate.skipUnlessFullProfileOrMeasureOptIn()
    }

    /// Chemins synthétiques : 2000 à 2025, douze mois, sous-dossiers à diverses profondeurs, une part « hors structure »
    /// et une part « sans mois ». Déterministes (graine fixe).
    private func syntheticPhotos(count: Int) -> [Photo] {
        var state: UInt64 = 0xC0FF_EE00
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        let modified = Date(timeIntervalSince1970: 0)
        return (0 ..< count).map { index in
            let year = 2000 + next(26)
            let kind = next(100)
            let path: String
            switch kind {
            case 0 ..< 85: path = String(format: "%04d/%02d/IMG_%06d.jpg", year, 1 + next(12), index)
            case 85 ..< 90: path = String(format: "%04d/%02d/Export/Retouchees/IMG_%06d.jpg", year, 1 + next(12), index)
            case 90 ..< 94: path = String(format: "%04d/Divers/IMG_%06d.jpg", year, index)
            case 94 ..< 97: path = String(format: "%04d/IMG_%06d.jpg", year, index)
            default: path = String(format: "Archive/%04d/%02d/IMG_%06d.jpg", year, 1 + next(12), index)
            }
            return Photo(
                id: Int64(index + 1), libraryId: 1, relativePath: path, fileExtension: "jpg",
                byteSize: 1, modifiedAt: modified, state: .present
            )
        }
    }

    private func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    private func measureRuns(_ label: String, runs: Int = 7, _ body: () -> Void) -> [Double] {
        body() // un tour de chauffe, non compté
        let times = (0 ..< runs).map { _ in milliseconds(ContinuousClock().measure(body)) }.sorted()
        print(String(
            format: "MESURE %@ : min %.1f ms, médiane %.1f ms, max %.1f ms (%d passages)",
            label, times.first ?? 0, times[times.count / 2], times.last ?? 0, runs
        ))
        return times
    }

    func testMeasureBuildingTheIndexAndFilteringAPeriod() {
        #if DEBUG
        let configuration = "debug (swift test par défaut, sans optimisation)"
        #else
        let configuration = "release"
        #endif
        let info = ProcessInfo.processInfo
        print("MESURE conditions : \(configuration), \(info.processorCount) cœurs, \(info.operatingSystemVersionString), en mémoire, sans interface ni base")
        for count in [50_000, 100_000] {
            let photos = syntheticPhotos(count: count)
            var index = PeriodIndex.empty
            _ = measureRuns("construction de l'index, \(count) chemins") { index = PeriodIndex.build(from: photos) }

            // Justesse : les sommes (c'est la seule assertion).
            XCTAssertEqual(index.total, count)
            XCTAssertEqual(index.placements.count, count)
            XCTAssertEqual(index.years.map(\.count).reduce(0, +) + index.outsideCount, count)
            XCTAssertEqual(index.years.map(\.year), index.years.map(\.year).sorted(by: >))
            for year in index.years {
                XCTAssertEqual(year.months.map(\.count).reduce(0, +) + year.withoutMonthCount, year.count)
            }

            let year = index.years[index.years.count / 2]
            let month = year.months[0]
            var shown: [Photo] = []
            _ = measureRuns("filtre d'un mois, \(count) chemins") {
                shown = index.photos(in: .month(year: year.year, month: month.month), of: photos)
            }
            XCTAssertEqual(shown.count, month.count)
            _ = measureRuns("filtre d'une année, \(count) chemins") {
                shown = index.photos(in: .year(year.year), of: photos)
            }
            XCTAssertEqual(shown.count, year.count)
            _ = measureRuns("filtre « Hors structure », \(count) chemins") {
                shown = index.photos(in: .outside, of: photos)
            }
            XCTAssertEqual(shown.count, index.outsideCount)
        }
    }
}
