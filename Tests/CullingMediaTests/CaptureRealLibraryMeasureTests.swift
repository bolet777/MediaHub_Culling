import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 080, SC-005 : mesure sur les bibliothèques réelles. **Ne tourne que sur demande explicite** :
/// `CULLING_080_MEASURE_CATALOG` désigne le dossier d'une **copie** du catalogue (jamais celui de l'application),
/// `CULLING_080_MEASURE_REPORT` le fichier où écrire le rapport. La copie reçoit la migration v24 et le remplissage ;
/// les dossiers de photos ne sont que lus (empreinte taille + date comparée avant et après).
final class CaptureRealLibraryMeasureTests: XCTestCase {
    private static let libraries = ["Librairie", "Librairie_Amateur"]

    func testMeasureTheBackfillOnTheRealLibraries() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["CULLING_080_MEASURE_CATALOG"], let reportPath = environment["CULLING_080_MEASURE_REPORT"]
        else { throw XCTSkip("CULLING_080_MEASURE_CATALOG et CULLING_080_MEASURE_REPORT pour lancer la mesure.") }
        let folder = URL(fileURLWithPath: directory)
        XCTAssertFalse(folder.path.contains("/Library/Containers/"), "jamais le catalogue de l'application")

        // Avant la migration v24 : avertissements de lecture du catalogue tel quel.
        let rawBefore = try Self.warnings(databaseAt: folder.appendingPathComponent(Catalog.databaseFileName))
        let catalog = try Catalog(directory: folder)
        var report = "# Mesure SC-005, slice 080\n\nCopie du catalogue : `\(directory)`\n"

        for name in Self.libraries {
            let library = try XCTUnwrap(try catalog.libraries().first { $0.name == name }, name)
            let root = URL(fileURLWithPath: library.lastPath, isDirectory: true)
            let folderBefore = RealLibraryFolderSnapshot.digest(try RealLibraryFolderSnapshot.capture(root: root))
            let before = rawBefore[library.id] ?? Warnings()
            let pending = try catalog.photosNeedingKeywordRead(inLibrary: library.id).count

            let started = Date()
            let outcome = await KeywordIndexer(catalog: catalog)
                .run(library: library, root: root, retryUnreadable: false, progress: { _, _ in })
            let seconds = Date().timeIntervalSince(started)

            let after = try Self.warnings(catalog: catalog, libraryID: library.id)
            let summary = try catalog.captureSummary(inLibrary: library.id)
            XCTAssertEqual(
                RealLibraryFolderSnapshot.digest(try RealLibraryFolderSnapshot.capture(root: root)), folderBefore,
                "\(name) : la lecture n'écrit rien dans le dossier"
            )
            report += """

            ## \(name)

            - Racine : `\(root.path)`
            - Photos à lire au départ : \(pending) ; issue : `\(outcome)` ; durée : \(Int(seconds.rounded())) s
            - Dates : \(summary.dated) datées, \(summary.undated) sans date, \(summary.unreadable) illisibles, \(summary.unread) non lues

            \(try Self.byFormat(catalog: catalog, libraryID: library.id))
            \(try Self.undatedPlacement(catalog: catalog, libraryID: library.id))
            \(try Self.sources(catalog: catalog, libraryID: library.id))

            | Avertissement | Avant | Après |
            |---|---:|---:|
            | Personnes non lues (`photosUnread`) | \(before.peopleUnread) | \(after.peopleUnread) |
            | Lecture des personnes incomplète (`photosPotentiallyIncomplete`) | \(before.peopleIncomplete) | \(after.peopleIncomplete) |
            | Mots-clés IPTC potentiellement non lus (`iptc_unread`) | \(before.iptcUnread) | \(after.iptcUnread) |
            | Images illisibles (`image_status = unreadable`) | \(before.unreadableImages) | \(after.unreadableImages) |

            """
        }
        try report.write(toFile: reportPath, atomically: true, encoding: .utf8)
    }

    // MARK: - Avertissements

    private struct Warnings {
        var peopleUnread = 0
        var peopleIncomplete = 0
        var iptcUnread = 0
        var unreadableImages = 0
    }

    private static let warningSQL = """
        SELECT a.root_id,
          (SELECT COUNT(*) FROM src_person_read r JOIN src_asset x ON x.id = r.asset_id JOIN src_meta m ON m.asset_id = r.asset_id
             WHERE x.root_id = a.root_id AND NOT EXISTS (SELECT 1 FROM src_person p WHERE p.asset_id = r.asset_id)
             AND m.image_status <> 'read'),
          (SELECT COUNT(*) FROM src_person_read r JOIN src_asset x ON x.id = r.asset_id
             WHERE x.root_id = a.root_id AND (r.regions_not_interpreted = 1 OR r.mwg_names_unsupported = 1)),
          (SELECT COUNT(*) FROM src_meta m JOIN src_asset x ON x.id = m.asset_id WHERE x.root_id = a.root_id AND m.iptc_unread = 1),
          (SELECT COUNT(*) FROM src_meta m JOIN src_asset x ON x.id = m.asset_id
             WHERE x.root_id = a.root_id AND m.image_status = 'unreadable')
        FROM src_asset a GROUP BY a.root_id
        """

    /// Mêmes requêtes que `fetchPeopleReadLimits`, lues sur le fichier brut avant toute migration.
    private static func warnings(databaseAt url: URL) throws -> [Int64: Warnings] {
        var result: [Int64: Warnings] = [:]
        for row in try TestCatalog.rawQuery(warningSQL, at: url) {
            result[Int64(row[0])!] = Warnings(
                peopleUnread: Int(row[1])!, peopleIncomplete: Int(row[2])!, iptcUnread: Int(row[3])!, unreadableImages: Int(row[4])!
            )
        }
        return result
    }

    private static func warnings(catalog: Catalog, libraryID: Int64) throws -> Warnings {
        let limits = try catalog.peopleReadLimits(inLibrary: libraryID)
        let raw = try warnings(databaseAt: catalog.databaseURL)[libraryID] ?? Warnings()
        XCTAssertEqual(raw.peopleUnread, limits.photosUnread, "requête du rapport = requête de l'application")
        XCTAssertEqual(raw.peopleIncomplete, limits.photosPotentiallyIncomplete)
        return raw
    }

    // MARK: - Répartitions

    private static func table(_ title: String, _ header: String, _ rows: [[String]]) -> String {
        let columns = header.split(separator: "|").count
        return "\(title)\n\n| \(header) |\n|\(String(repeating: "---|", count: columns))\n"
            + rows.map { "| \($0.joined(separator: " | ")) |" }.joined(separator: "\n") + "\n"
    }

    private static func byFormat(catalog: Catalog, libraryID: Int64) throws -> String {
        let rows = try TestCatalog.rawQuery("""
            SELECT lower(a.ext),
              SUM(c.status = 'dated'), SUM(c.status = 'undated'), SUM(c.status = 'unreadable'), SUM(c.status IS NULL), COUNT(*)
            FROM src_asset a LEFT JOIN src_capture c ON c.asset_id = a.id
            WHERE a.root_id = \(libraryID) GROUP BY lower(a.ext) ORDER BY COUNT(*) DESC
            """, at: catalog.databaseURL)
        return table("Par format :", "Format | Datées | Sans date | Illisibles | Non lues | Total", rows)
    }

    private static func undatedPlacement(catalog: Catalog, libraryID: Int64) throws -> String {
        let paths = try TestCatalog.rawQuery("""
            SELECT a.rel_path FROM src_asset a JOIN src_capture c ON c.asset_id = a.id
            WHERE a.root_id = \(libraryID) AND c.status = 'undated'
            """, at: catalog.databaseURL).map { $0[0] }
        var month = 0, yearOnly = 0, outside = 0
        for path in paths {
            switch PeriodRules.placement(ofRelativePath: path) {
            case .month: month += 1
            case .yearOnly: yearOnly += 1
            case .outside: outside += 1
            }
        }
        return table(
            "Photos sans date selon leur dossier (`FolderPeriod`) :", "Dossier AAAA/MM | Dossier AAAA seul | Hors structure",
            [[String(month), String(yearOnly), String(outside)]]
        )
    }

    private static func sources(catalog: Catalog, libraryID: Int64) throws -> String {
        let rows = try TestCatalog.rawQuery("""
            SELECT c.source, COUNT(*) FROM src_capture c JOIN src_asset a ON a.id = c.asset_id
            WHERE a.root_id = \(libraryID) AND c.status = 'dated' GROUP BY c.source ORDER BY c.source
            """, at: catalog.databaseURL)
        return table("Champ EXIF des photos datées :", "Champ | Photos", rows)
    }
}
