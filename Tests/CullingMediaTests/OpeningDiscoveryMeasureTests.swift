import CullingCore
@testable import CullingMedia
import Foundation
import XCTest

/// Slice 084, mesure M-Avant / M-Après : durée de la découverte d'une bibliothèque **inchangée**, de bout en bout puis
/// étape par étape. **Ne tourne que sur demande explicite** : `CULLING_084_MEASURE_CATALOG` désigne le dossier d'une
/// **copie** du catalogue (jamais celui de l'application), `CULLING_084_MEASURE_REPORT` le fichier du rapport,
/// `CULLING_084_MEASURE_BACKUPS` un dossier de sauvegardes vide hors du conteneur de l'application.
///
/// Les photos sont **lues** (parcours, en-têtes ImageIO, faits des couples) ; aucun fichier de photo n'est écrit :
/// la mesure refuse de tourner si la copie porte une écriture de fichier en attente (la reprise d'écriture de la
/// découverte pourrait sinon toucher un original). Le catalogue copié, lui, est écrit comme par l'application.
final class OpeningDiscoveryMeasureTests: XCTestCase {
    private static let libraries = ["Librairie_Amateur", "Librairie"]

    func testMeasureOpeningDiscoveryOnTheRealLibraries() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["CULLING_084_MEASURE_CATALOG"],
              let reportPath = environment["CULLING_084_MEASURE_REPORT"],
              let backups = environment["CULLING_084_MEASURE_BACKUPS"]
        else {
            throw XCTSkip("CULLING_084_MEASURE_CATALOG, CULLING_084_MEASURE_REPORT et CULLING_084_MEASURE_BACKUPS pour lancer la mesure.")
        }
        for path in [directory, backups] {
            XCTAssertFalse(path.contains("/Library/Containers/"), "jamais le conteneur de l'application")
            guard !path.contains("/Library/Containers/") else { return }
        }
        let catalog = try Catalog(directory: URL(fileURLWithPath: directory))
        let backupURL = URL(fileURLWithPath: backups)

        var report = """
        # Mesure de la découverte à l'ouverture, slice 084

        Copie du catalogue : `\(directory)`. Build debug, une exécution par étape. Bibliothèques **inchangées** depuis \
        la copie. Les en-têtes ImageIO sont lus après le passage de bout en bout (cache disque chaud).

        """
        for name in Self.libraries {
            let library = try XCTUnwrap(try catalog.libraries().first { $0.name == name }, name)
            let pending = try catalog.pendingFileWrites(inLibrary: library.id)
            guard pending.isEmpty else {
                XCTFail("\(name) : \(pending.count) écriture(s) de fichier en attente dans la copie, mesure refusée")
                return
            }
            report += try await measure(library: library, catalog: catalog, backups: backupURL)
        }
        try report.write(toFile: reportPath, atomically: true, encoding: .utf8)
    }

    private func measure(library: Bibliotheque, catalog: Catalog, backups: URL) async throws -> String {
        let root = URL(fileURLWithPath: library.lastPath)
        let known = try catalog.photoCount(inLibrary: library.id)

        // 0. De bout en bout, comme l'application (parcours, ouverture, écriture, rapprochement, couples).
        var start = Date()
        let progressCalls = Counter()
        let report = await LibraryDiscovery(catalog: catalog, backupDirectory: backups)
            .runReporting(library: library, root: root) { _ in progressCalls.add() }
        let total = Date().timeIntervalSince(start)
        guard case let .completed(found, removed) = report.outcome else {
            XCTFail("\(library.name) : découverte non complète, \(report.outcome)")
            return ""
        }

        // 1. Parcours du dossier : taille, date, `lstat` (observation 008).
        start = Date()
        let observer = SystemFileObserver()
        let rootIdentity = observer.rootIdentity(of: root)
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ))
        let prefix = PathNormalization.canonicalPath(of: root)
        var files: [(url: URL, photo: DiscoveredPhoto)] = []
        var observations: [String: Observation] = [:]
        while let url = enumerator.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            let ext = url.pathExtension.lowercased()
            let canonical = url.resolvingSymlinksInPath().path
            guard SupportedFormats.isSupported(extension: ext), canonical.hasPrefix(prefix + "/") else { continue }
            let relative = PathNormalization.nfc(String(canonical.dropFirst(prefix.count + 1)))
            if let observation = observer.observe(fileAt: url, root: rootIdentity, at: Date()) {
                observations[relative] = observation
            }
            files.append((url, DiscoveredPhoto(
                relativePath: relative, fileExtension: ext, byteSize: Int64(values.fileSize ?? 0),
                modifiedAt: values.contentModificationDate ?? Date(timeIntervalSince1970: 0), state: .present
            )))
        }
        let walk = Date().timeIntervalSince(start)

        // 2. Ouverture ImageIO de chaque image (`ImageDecoder.isReadable`).
        start = Date()
        var unreadable = 0
        for index in files.indices where !ImageDecoder.isReadable(files[index].url) {
            files[index].photo.state = .unreadable
            unreadable += 1
        }
        let open = Date().timeIntervalSince(start)

        // 2 bis. Combien de photos seraient « inchangées » (même extension, taille, date que `src_asset`).
        let stored = Dictionary(
            uniqueKeysWithValues: try catalog.photos(inLibrary: library.id).map { ($0.relativePath, $0) }
        )
        let unchanged = files.filter { file in
            guard let photo = stored[file.photo.relativePath] else { return false }
            return photo.fileExtension == file.photo.fileExtension && photo.byteSize == file.photo.byteSize
                && photo.modifiedAt.timeIntervalSince1970 == file.photo.modifiedAt.timeIntervalSince1970
                && photo.state == file.photo.state
        }.count

        // 3. Écriture par lots croissants (20, puis double jusqu'à 500), comme la découverte.
        start = Date()
        var transactions = 0
        var cursor = 0
        var identityChanges: [IdentityChange] = []
        while cursor < files.count {
            let size = DiscoveryBatchSchedule.size(
                at: transactions, first: 20, maximum: LibraryDiscovery.defaultMaximumBatchSize
            )
            let batch = files[cursor ..< min(cursor + size, files.count)].map(\.photo)
            var batchObservations: [String: Observation] = [:]
            for photo in batch { batchObservations[photo.relativePath] = observations[photo.relativePath] }
            identityChanges += try catalog.upsertPhotos(batch, inLibrary: library.id, observations: batchObservations)
            transactions += 1
            cursor += batch.count
        }
        let write = Date().timeIntervalSince(start)

        // 3 bis. Coût d'un réveil de l'observation des photos : une relecture complète de la bibliothèque.
        var fetches: [Double] = []
        for _ in 0 ..< 3 {
            let fetchStart = Date()
            _ = try catalog.photos(inLibrary: library.id)
            fetches.append(Date().timeIntervalSince(fetchStart))
        }
        let fetch = fetches.sorted()[1]

        // 4. Rapprochement après une découverte complète.
        start = Date()
        let seen = Set(files.map(\.photo.relativePath))
        _ = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: seen, identityChanges: identityChanges
        )
        let reconcile = Date().timeIntervalSince(start)

        // 5. Couples JPEG + DNG : faits relus dans les fichiers des candidats.
        let reader = CountingFactsReader()
        start = Date()
        try CapturePairRefresh.refresh(catalog: catalog, libraryID: library.id, root: root, reader: reader)
        let pairs = Date().timeIntervalSince(start)

        // 6. Après la découverte : choix des photos à relire (métadonnées).
        start = Date()
        let toRead = try catalog.photosNeedingKeywordRead(inLibrary: library.id).count
        let choose = Date().timeIntervalSince(start)

        func s(_ value: Double) -> String { String(format: "%.2f s", value) }
        let steps = walk + open + write + reconcile + pairs
        return """

        ## \(library.name)

        \(known) photos connues ; \(files.count) fichiers pris en charge trouvés ; \(unreadable) illisibles ; \
        **\(unchanged) inchangés** (extension, taille, date, état) ; découverte de bout en bout : \(found) trouvées, \
        \(removed) retirées, \(progressCalls.value) rappels de progression.

        | Étape | Durée |
        |---|---:|
        | **0. De bout en bout** (`LibraryDiscovery.runReporting`, comme l'application) | **\(s(total))** |
        | 1. Parcours du dossier + `lstat` | \(s(walk)) |
        | 2. Ouverture ImageIO de chaque image | \(s(open)) |
        | 3. Écriture `src_asset` + observations, \(transactions) transactions | \(s(write)) |
        | 4. Rapprochement (`reconcileAfterCompleteDiscovery`) | \(s(reconcile)) |
        | 5. Couples JPEG + DNG, \(reader.count.value) fichiers ouverts | \(s(pairs)) |
        | Somme des étapes 1 à 5 | \(s(steps)) |
        | 6. Après : choix des photos à relire (\(toRead) à relire) | \(s(choose)) |
        | Réveil de l'observation des photos : une relecture de la bibliothèque | \(s(fetch)) |
        | Estimation : \(transactions) réveils × une relecture (thread de lecture, puis grille sur le principal) | \(s(fetch * Double(transactions))) |

        """
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func add() { lock.withLock { count += 1 } }
}

private struct CountingFactsReader: CaptureFactsReading {
    let count = Counter()
    func facts(at url: URL) -> CaptureFacts {
        count.add()
        return CaptureMetadata.facts(at: url)
    }
}
