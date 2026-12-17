@testable import CullingCore
import XCTest

/// Slice 083, SC-001 : combien de photos sans date EXIF reçoivent un mois de dossier, et le temps de lecture des
/// jours avec le calcul du mois. **Ne tourne que sur demande explicite** : `CULLING_083_MEASURE_CATALOG` désigne le
/// dossier d'une **copie** du catalogue (jamais celui de l'application), `CULLING_083_MEASURE_REPORT` le fichier du
/// rapport. Rien n'est écrit dans le catalogue ; aucun fichier de photo n'est lu.
final class FolderDateMeasureTests: XCTestCase {
    private static let libraries = ["Librairie", "Librairie_Amateur"]
    private static let runs = 9

    func testMeasureFolderMonthsOnTheRealLibraries() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["CULLING_083_MEASURE_CATALOG"],
              let reportPath = environment["CULLING_083_MEASURE_REPORT"]
        else { throw XCTSkip("CULLING_083_MEASURE_CATALOG et CULLING_083_MEASURE_REPORT pour lancer la mesure.") }
        XCTAssertFalse(directory.contains("/Library/Containers/"), "jamais le catalogue de l'application")
        let catalog = try Catalog(directory: URL(fileURLWithPath: directory))
        let august = CaptureDayRange(CaptureDay(isoText: "2003-08-01")!, CaptureDay(isoText: "2003-08-31")!)
        let mid = CaptureDayRange(CaptureDay(isoText: "2003-08-10")!, CaptureDay(isoText: "2003-08-20")!)
        var report = """
        # Mesure SC-001, slice 083

        Copie du catalogue : `\(directory)`. Médiane de \(Self.runs) lectures de l'instantané (`fetchCaptureDaySnapshot`, build debug).

        | Bibliothèque | Photos | Datées EXIF | Lues sans date | Mois de dossier | Sans date (dont `1970/`) | Pas encore lues | Lecture (ms) | Août 2003 entier / 10 au 20 août |
        |---|---:|---:|---:|---:|---:|---:|---:|---|

        """
        for name in Self.libraries {
            let library = try XCTUnwrap(try catalog.libraries().first { $0.name == name }, name)
            let photos = try catalog.photos(inLibrary: library.id)
            var times: [Double] = []
            var snapshot = CaptureDaySnapshot()
            for _ in 0 ..< Self.runs {
                let start = Date()
                snapshot = try catalog.pool.read { db in try Catalog.fetchCaptureDaySnapshot(libraryId: library.id, db: db) }
                times.append(Date().timeIntervalSince(start) * 1000)
            }
            let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
            let without = snapshot.readWithoutDay.subtracting(snapshot.folderMonths.keys)
            let in1970 = without.filter { byID[$0]?.relativePath.hasPrefix("1970/") == true }.count
            let unread = photos.count - snapshot.days.count - snapshot.readWithoutDay.count
            let admitted = snapshot.folderMonths.values.filter(august.covers).count
            let midAdmitted = snapshot.folderMonths.values.filter(mid.covers).count
            let median = times.sorted()[times.count / 2]
            report += "| \(name) | \(photos.count) | \(snapshot.days.count) | \(snapshot.readWithoutDay.count) | "
                + "**\(snapshot.folderMonths.count)** | \(without.count) (\(in1970)) | \(unread) | "
                + String(format: "%.1f", median) + " | \(admitted) / \(midAdmitted) |\n"
        }
        try report.write(toFile: reportPath, atomically: true, encoding: .utf8)
    }
}
