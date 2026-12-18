import CullingCore
@testable import CullingMedia
import CullingTestSupport
import ImageIO
import XCTest

/// Slice 085, SC-005 : mesure sur les bibliothèques réelles. **Ne tourne que sur demande explicite** :
/// `CULLING_085_MEASURE_CATALOG` désigne le dossier d'une **copie** du catalogue (jamais celui de l'application),
/// `CULLING_085_MEASURE_REPORT` le fichier où écrire le rapport. La copie reçoit la migration v25 et le remplissage ;
/// les dossiers de photos ne sont que lus (empreinte taille + date comparée avant et après).
final class LocationRealLibraryMeasureTests: XCTestCase {
    private static let libraries = ["Librairie", "Librairie_Amateur"]

    func testMeasureTheBackfillOnTheRealLibraries() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["CULLING_085_MEASURE_CATALOG"], let reportPath = environment["CULLING_085_MEASURE_REPORT"]
        else { throw XCTSkip("CULLING_085_MEASURE_CATALOG et CULLING_085_MEASURE_REPORT pour lancer la mesure.") }
        let folder = URL(fileURLWithPath: directory)
        XCTAssertFalse(folder.path.contains("/Library/Containers/"), "jamais le catalogue de l'application")

        // Avant la migration v25 : avertissements et dates du catalogue tel quel.
        let database = folder.appendingPathComponent(Catalog.databaseFileName)
        let rawBefore = try Self.warnings(databaseAt: database)
        let capturesBefore = try Self.captures(databaseAt: database)
        let catalog = try Catalog(directory: folder)
        var report = "# Mesure SC-005, slice 085\n\nCopie du catalogue : `\(directory)`\n"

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

            let after = try Self.warnings(databaseAt: catalog.databaseURL)[library.id] ?? Warnings()
            let summary = try catalog.locationSummary(inLibrary: library.id)
            let causesStarted = Date()
            let causes = try Self.causes(catalog: catalog, libraryID: library.id, root: root)
            let causesSeconds = Date().timeIntervalSince(causesStarted)
            XCTAssertEqual(
                RealLibraryFolderSnapshot.digest(try RealLibraryFolderSnapshot.capture(root: root)), folderBefore,
                "\(name) : la lecture n'écrit rien dans le dossier"
            )
            let capturesAfter = try Self.captures(databaseAt: catalog.databaseURL)[library.id] ?? [:]
            report += """

            ## \(name)

            - Racine : `\(root.path)`
            - Photos à lire au départ : \(pending) ; issue : `\(outcome)` ; durée : \(Int(seconds.rounded())) s
            - **Positions : \(summary.located) avec position, \(summary.unlocated) sans position**, \(summary.unreadable) illisibles, \(summary.unread) non lues

            \(try Self.byFormat(catalog: catalog, libraryID: library.id))
            Seconde lecture des propriétés (motifs, `GPSStatus`), \(Int(causesSeconds.rounded())) s :

            | Constat | Photos |
            |---|---:|
            | Sans position : pas de GPS (dictionnaire ou valeur absente) | \(causes.absent) |
            | Sans position : `0,0` | \(causes.zeroZero) |
            | Sans position : référence absente ou inconnue | \(causes.badReference) |
            | Sans position : hors bornes ou valeur négative | \(causes.outOfRange) |
            | Avec position : `GPSStatus = V` | \(causes.voidStatus) |
            | Avec position : `GPSStatus = A` | \(causes.activeStatus) |
            | Verdict relu différent de la ligne rangée | \(causes.mismatch) |
            | Fichier non relu (absent, illisible) | \(causes.notReopened) |

            | Dates (`src_capture`) | Avant | Après |
            |---|---:|---:|
            \(["dated", "undated", "unreadable"].map { "| \($0) | \(capturesBefore[library.id]?[$0] ?? 0) | \(capturesAfter[$0] ?? 0) |" }.joined(separator: "\n"))

            | Avertissement | Avant | Après |
            |---|---:|---:|
            | Personnes non lues (`photosUnread`) | \(before.peopleUnread) | \(after.peopleUnread) |
            | Lecture des personnes incomplète (`photosPotentiallyIncomplete`) | \(before.peopleIncomplete) | \(after.peopleIncomplete) |
            | Mots-clés IPTC potentiellement non lus (`iptc_unread`) | \(before.iptcUnread) | \(after.iptcUnread) |
            | Images illisibles (`image_status = unreadable`) | \(before.unreadableImages) | \(after.unreadableImages) |

            """
            try report.write(toFile: reportPath, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Motifs

    private struct Causes {
        var absent = 0, zeroZero = 0, badReference = 0, outOfRange = 0
        var voidStatus = 0, activeStatus = 0, mismatch = 0, notReopened = 0
    }

    /// Relit les seules propriétés de chaque photo lue (ni décodage ni cache) pour dire **pourquoi** une photo est
    /// sans position, et combien de positions portent `GPSStatus = V` (Q-B). Aucune écriture.
    private static func causes(catalog: Catalog, libraryID: Int64, root: URL) throws -> Causes {
        let rows = try TestCatalog.rawQuery("""
            SELECT a.rel_path, l.status FROM src_asset a JOIN src_location l ON l.asset_id = a.id
            WHERE a.root_id = \(libraryID) AND l.status <> 'unreadable'
            """, at: catalog.databaseURL)
        var causes = Causes()
        for row in rows {
            let url = root.appendingPathComponent(row[0])
            guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            else { causes.notReopened += 1; continue }
            let verdict = GPSMetadata.verdict(in: properties)
            let stored = row[1]
            if (verdict.read.position != nil) != (stored == "located") { causes.mismatch += 1 }
            switch verdict {
            case .located:
                switch GPSMetadata.status(in: properties)?.uppercased() {
                case "V": causes.voidStatus += 1
                case "A": causes.activeStatus += 1
                default: break
                }
            case .absent: causes.absent += 1
            case .zeroZero: causes.zeroZero += 1
            case .badReference: causes.badReference += 1
            case .outOfRange: causes.outOfRange += 1
            }
        }
        return causes
    }

    // MARK: - Avertissements et dates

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

    /// Mêmes requêtes que la mesure de la 080 (`fetchPeopleReadLimits`), lues sur le fichier brut.
    private static func warnings(databaseAt url: URL) throws -> [Int64: Warnings] {
        var result: [Int64: Warnings] = [:]
        for row in try TestCatalog.rawQuery(warningSQL, at: url) {
            result[Int64(row[0])!] = Warnings(
                peopleUnread: Int(row[1])!, peopleIncomplete: Int(row[2])!, iptcUnread: Int(row[3])!, unreadableImages: Int(row[4])!
            )
        }
        return result
    }

    private static func captures(databaseAt url: URL) throws -> [Int64: [String: Int]] {
        var result: [Int64: [String: Int]] = [:]
        for row in try TestCatalog.rawQuery("""
            SELECT a.root_id, c.status, COUNT(*) FROM src_capture c JOIN src_asset a ON a.id = c.asset_id
            GROUP BY a.root_id, c.status
            """, at: url) {
            result[Int64(row[0])!, default: [:]][row[1]] = Int(row[2])!
        }
        return result
    }

    // MARK: - Répartition

    private static func byFormat(catalog: Catalog, libraryID: Int64) throws -> String {
        let rows = try TestCatalog.rawQuery("""
            SELECT lower(a.ext),
              SUM(l.status = 'located'), SUM(l.status = 'unlocated'), SUM(l.status = 'unreadable'), SUM(l.status IS NULL), COUNT(*)
            FROM src_asset a LEFT JOIN src_location l ON l.asset_id = a.id
            WHERE a.root_id = \(libraryID) GROUP BY lower(a.ext) ORDER BY COUNT(*) DESC
            """, at: catalog.databaseURL)
        return "Par format :\n\n| Format | Avec position | Sans position | Illisibles | Non lues | Total |\n|---|---|---|---|---|---|\n"
            + rows.map { "| \($0.joined(separator: " | ")) |" }.joined(separator: "\n") + "\n"
    }
}
