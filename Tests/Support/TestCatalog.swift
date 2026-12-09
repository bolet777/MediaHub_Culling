import CullingCore
import CryptoKit
import Foundation
import SQLite3

/// Ligne brute de `cull_decision`, lue sans passer par l'API du catalogue :
/// les décisions orphelines n'y sont pas filtrées.
public struct RawDecisionRow: Equatable {
    public var photoId: Int64
    public var flag: String
    public var updatedAt: Double
    public var libraryId: Int64
    public var relativePath: String
}

public enum RawSQLiteError: Error {
    case open(Int32)
    case statement(String)
}

/// Catalogue de test dans un dossier temporaire, séparé de tout catalogue réel.
public final class TestCatalog {
    public let directory: URL
    public private(set) var catalog: Catalog

    public init() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("culling-catalog-\(UUID().uuidString)", isDirectory: true)
        catalog = try Catalog(directory: directory)
    }

    /// Ferme et rouvre la base, comme le ferait un relancement.
    public func reopen() throws -> Catalog {
        catalog = try Catalog(directory: directory)
        return catalog
    }

    public func remove() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Racine fictive pour `SemanticIndexer.run` quand les fichiers ne sont pas matérialisés (encodeur simulé).
    public func indexerRoot(for library: Bibliotheque) -> URL {
        directory.appendingPathComponent("indexer-root-\(library.id)", isDirectory: true)
    }

    /// Empreinte du fichier catalogue (hors fichiers sémantiques) pour non-régression V-13.
    public func catalogContentFingerprint() throws -> (sha256: String, decisions: [RawDecisionRow]) {
        let sha = try SemanticTestSupport.sha256Hex(of: catalog.databaseURL)
        let decisions = try rawDecisionRows()
        return (sha, decisions)
    }

    // MARK: - Photos de test (sans dossier de photos)

    /// Ajoute une bibliothèque fictive (chemin et signet factices : aucun
    /// dossier réel n'est désigné) et renvoie sa ligne.
    @discardableResult
    public func addLibrary(
        path: String = "/culling-test/library-\(UUID().uuidString)", name: String = "Test"
    ) throws -> Bibliotheque {
        try catalog.addOrUpdateLibrary(path: path, name: name, bookmark: Data([1]), volumeUUID: nil)
    }

    /// Bibliothèque sur disque temporaire avec fichiers JPEG synthétiques (empreintes SHA testables).
    public func addOnDiskLibrary(
        photoCount: Int, folder: String = "p", name: String = "OnDisk"
    ) throws -> (library: Bibliotheque, root: URL, fileURLs: [URL]) {
        let root = directory.appendingPathComponent("photos-\(UUID().uuidString)", isDirectory: true)
        let folderURL = root.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        var fileURLs: [URL] = []
        var discovered: [DiscoveredPhoto] = []
        for index in 0..<photoCount {
            let relative = "\(folder)/IMG_\(String(format: "%04d", index)).jpg"
            let fileURL = root.appendingPathComponent(relative)
            let payload = Data("culling-test-on-disk-\(index)-\(UUID().uuidString)".utf8)
            try payload.write(to: fileURL)
            fileURLs.append(fileURL)
            discovered.append(
                DiscoveredPhoto(
                    relativePath: relative,
                    fileExtension: "jpg",
                    byteSize: Int64(payload.count),
                    modifiedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                    state: .present
                )
            )
        }
        let library = try catalog.addOrUpdateLibrary(
            path: root.path, name: name, bookmark: Data([2]), volumeUUID: nil
        )
        try catalog.upsertPhotos(discovered, inLibrary: library.id)
        return (library, root, fileURLs)
    }

    public func sha256Fingerprints(of fileURLs: [URL]) throws -> [URL: String] {
        try Dictionary(uniqueKeysWithValues: fileURLs.map {
            ($0, try SemanticTestSupport.sha256Hex(of: $0))
        })
    }

    /// Insère `count` photos découvertes dans la bibliothèque, aux chemins
    /// connus `folder/IMG_0000.jpg`, `folder/IMG_0001.jpg`… et les renvoie
    /// dans l'ordre du catalogue.
    @discardableResult
    public func insertPhotos(
        _ count: Int, inLibrary libraryId: Int64, folder: String = "p",
        state: PhotoState = .present
    ) throws -> [Photo] {
        let discovered = (0..<count).map { index in
            DiscoveredPhoto(
                relativePath: "\(folder)/IMG_\(String(format: "%04d", index)).jpg",
                fileExtension: "jpg", byteSize: 10 + Int64(index),
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: state
            )
        }
        try catalog.upsertPhotos(discovered, inLibrary: libraryId)
        return try catalog.photos(inLibrary: libraryId)
    }

    // MARK: - Lecture et écriture brutes du fichier SQLite

    /// Toutes les lignes de `cull_decision`, orphelines comprises.
    public func rawDecisionRows() throws -> [RawDecisionRow] {
        try Self.rawDecisionRows(at: catalog.databaseURL)
    }

    public static func rawDecisionRows(at url: URL) throws -> [RawDecisionRow] {
        try withDatabase(at: url, flags: SQLITE_OPEN_READONLY) { db in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(
                db, "SELECT asset_id, flag, updated_at, lib_id, rel_path FROM cull_decision ORDER BY asset_id",
                -1, &statement, nil
            ) == SQLITE_OK else { throw RawSQLiteError.statement(String(cString: sqlite3_errmsg(db))) }
            defer { sqlite3_finalize(statement) }
            var rows: [RawDecisionRow] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(RawDecisionRow(
                    photoId: sqlite3_column_int64(statement, 0),
                    flag: String(cString: sqlite3_column_text(statement, 1)),
                    updatedAt: sqlite3_column_double(statement, 2),
                    libraryId: sqlite3_column_int64(statement, 3),
                    relativePath: String(cString: sqlite3_column_text(statement, 4))
                ))
            }
            return rows
        }
    }

    /// Résultat d'une requête, colonnes lues comme du texte (`NULL` pour une valeur
    /// absente), par une connexion séparée en lecture seule. Sert à comparer des
    /// tables octet par octet avant et après une opération.
    public func rawQuery(_ sql: String) throws -> [[String]] {
        try Self.rawQuery(sql, at: catalog.databaseURL)
    }

    /// Même lecture sur le fichier d'un catalogue de test ouvert par un modèle de l'application.
    public static func rawQuery(_ sql: String, at url: URL) throws -> [[String]] {
        try withDatabase(at: url, flags: SQLITE_OPEN_READONLY) { db in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                throw RawSQLiteError.statement(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }
            var rows: [[String]] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append((0..<sqlite3_column_count(statement)).map { column in
                    sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "NULL"
                })
            }
            return rows
        }
    }

    /// Exécute une instruction SQL sur le fichier du catalogue de test, par une
    /// connexion séparée. Sert à vérifier les contraintes du schéma et à
    /// provoquer un échec d'écriture. Ne jamais l'utiliser sur un catalogue réel.
    public func rawExecute(_ sql: String) throws {
        try Self.rawExecute(sql, at: catalog.databaseURL)
    }

    public static func rawExecute(_ sql: String, at url: URL) throws {
        try withDatabase(at: url, flags: SQLITE_OPEN_READWRITE) { db in
            var message: UnsafeMutablePointer<CChar>?
            guard sqlite3_exec(db, sql, nil, nil, &message) == SQLITE_OK else {
                let text = message.map { String(cString: $0) } ?? "erreur SQLite"
                sqlite3_free(message)
                throw RawSQLiteError.statement(text)
            }
        }
    }

    private static func withDatabase<T>(
        at url: URL, flags: Int32, _ body: (OpaquePointer?) throws -> T
    ) throws -> T {
        var db: OpaquePointer?
        let code = sqlite3_open_v2(url.path, &db, flags, nil)
        defer { sqlite3_close(db) }
        guard code == SQLITE_OK else { throw RawSQLiteError.open(code) }
        sqlite3_busy_timeout(db, 3_000)
        sqlite3_exec(db, "PRAGMA foreign_keys = ON", nil, nil, nil)
        return try body(db)
    }
}
