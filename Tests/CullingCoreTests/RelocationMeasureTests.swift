@testable import CullingCore
import CullingTestSupport
import XCTest

/// Slice 008 : **mesure**, jamais assertion de durée (comme `PeriodIndexMeasureTests`). Catalogue temporaire de
/// 50 000 photos aux observations fabriquées. Les durées sont **affichées** ; seule la justesse du résultat est
/// vérifiée. Ce n'est **pas** une validation de la performance de l'application : une machine, un disque, un état de
/// cache, et aucun parcours de dossier (le coût du `stat` par fichier n'est pas mesuré ici).
final class RelocationMeasureTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try CullingMeasureTestsGate.skipUnlessFullProfileOrMeasureOptIn()
    }

    func testObservationOverheadAndReconciliationOfAThousandDeparturesAmongFiftyThousandPhotos() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let total = 50_000, departures = 1_000

        func photo(_ path: String) -> DiscoveredPhoto {
            DiscoveredPhoto(relativePath: path, fileExtension: "jpg", byteSize: 100, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present)
        }
        func observation(_ index: Int, at observedAt: Double) -> Observation {
            Observation(fileNo: UInt64(index + 1), volumeUUID: "V", fsKind: .apfs, linkCount: 1, size: 100,
                        mtimeNs: 1_700_000_000_000_000_000, observedAt: observedAt, basis: .observed)
        }
        let paths = (0 ..< total).map { "a/\($0 / 500)/IMG_\($0).jpg" }

        let clock = ContinuousClock()
        var withObservations = Duration.zero
        for chunk in stride(from: 0, to: total, by: 5_000) {
            let slice = Array(paths[chunk ..< chunk + 5_000])
            var observations: [String: Observation] = [:]
            for (offset, path) in slice.enumerated() { observations[path] = observation(chunk + offset, at: 1_000) }
            withObservations += try clock.measure { try store.catalog.upsertPhotos(slice.map(photo), inLibrary: library.id, observations: observations) }
        }
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), total)

        let baseline = try store.addLibrary(path: "/culling-test/measure-baseline", name: "Sans observation")
        var withoutObservations = Duration.zero
        for chunk in stride(from: 0, to: total, by: 5_000) {
            let slice = Array(paths[chunk ..< chunk + 5_000])
            withoutObservations += try clock.measure { try store.catalog.upsertPhotos(slice.map(photo), inLibrary: baseline.id) }
        }

        // Redécouverte sans aucun changement (le cas courant) : les mêmes 50 000 lignes, les mêmes observations.
        var againWith = Duration.zero, againWithout = Duration.zero
        for chunk in stride(from: 0, to: total, by: 5_000) {
            let slice = Array(paths[chunk ..< chunk + 5_000])
            var again: [String: Observation] = [:]
            for (offset, path) in slice.enumerated() { again[path] = observation(chunk + offset, at: 1_500) }
            againWith += try clock.measure { try store.catalog.upsertPhotos(slice.map(photo), inLibrary: library.id, observations: again) }
            againWithout += try clock.measure { try store.catalog.upsertPhotos(slice.map(photo), inLibrary: baseline.id) }
        }

        // 1 000 photos décidées, puis renommées (même identifiant de fichier, nouveau chemin).
        let all = try store.catalog.photos(inLibrary: library.id)
        for item in all.prefix(departures) { try store.catalog.setDecision(.keep, forPhoto: item.id, at: Date(timeIntervalSince1970: 2_000)) }
        let moved = (0 ..< departures).map { "moved/IMG_\($0).jpg" }
        var observations: [String: Observation] = [:]
        for (index, path) in moved.enumerated() { observations[path] = observation(index, at: 3_000) }
        try store.catalog.upsertPhotos(moved.map(photo), inLibrary: library.id, observations: observations)
        let seen = Set(paths.dropFirst(departures)).union(moved)

        var result: RelocationReconciliation?
        let reconcile = try clock.measure {
            result = try store.catalog.reconcileAfterCompleteDiscovery(
                libraryID: library.id, seen: seen, identityChanges: [], at: Date(timeIntervalSince1970: 5_000)
            )
        }
        XCTAssertEqual(result?.summary, RelocationSummary(relocated: departures))
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), total)
        XCTAssertEqual(try store.catalog.decisions(inLibrary: library.id).count, departures)

        print("MESURE 008 (une machine, catalogue temporaire, sans parcours de dossier) :")
        print("  écriture de 50 000 photos : \(withoutObservations) sans observation, \(withObservations) avec observation")
        print("  redécouverte inchangée de 50 000 photos : \(againWithout) sans observation, \(againWith) avec observation")
        print("  rapprochement de \(departures) départs parmi \(total) photos : \(reconcile)")
    }

    /// Livraison 2 : coût du calcul des propositions (lecture seule) et d'une confirmation, quand 1 000 photos
    /// décidées ont été copiées puis supprimées (autre identifiant, même taille, même date) parmi 50 000 photos
    /// de tailles et dates **toutes différentes** (le cas où le filtre par couple taille/date est le plus utile).
    func testProposalCostForAThousandCopiedDeparturesAmongFiftyThousandPhotos() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let total = 50_000, departures = 1_000
        let base: Int64 = 1_700_000_000_000_000_000

        func photo(_ path: String, index: Int) -> DiscoveredPhoto {
            DiscoveredPhoto(
                relativePath: path, fileExtension: "jpg", byteSize: Int64(1_000 + index),
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            )
        }
        func observation(_ index: Int, fileNo: UInt64, at observedAt: Double) -> Observation {
            Observation(
                fileNo: fileNo, volumeUUID: "V", fsKind: .apfs, linkCount: 1, size: Int64(1_000 + index),
                mtimeNs: base + Int64(index) * 1_000, observedAt: observedAt, basis: .observed
            )
        }
        let paths = (0 ..< total).map { "a/\($0 / 500)/IMG_\($0).jpg" }
        for chunk in stride(from: 0, to: total, by: 5_000) {
            var observations: [String: Observation] = [:]
            var batch: [DiscoveredPhoto] = []
            for offset in 0 ..< 5_000 {
                let index = chunk + offset
                batch.append(photo(paths[index], index: index))
                observations[paths[index]] = observation(index, fileNo: UInt64(index + 1), at: 1_000)
            }
            try store.catalog.upsertPhotos(batch, inLibrary: library.id, observations: observations)
        }
        let all = try store.catalog.photos(inLibrary: library.id)
        for item in all.prefix(departures) { try store.catalog.setDecision(.keep, forPhoto: item.id, at: Date(timeIntervalSince1970: 2_000)) }

        // Les 1 000 premières sont copiées (autre identifiant, même taille et même date), puis supprimées.
        let copies = (0 ..< departures).map { "copy/IMG_\($0).jpg" }
        var copyObservations: [String: Observation] = [:]
        var copyPhotos: [DiscoveredPhoto] = []
        for (index, path) in copies.enumerated() {
            copyPhotos.append(photo(path, index: index))
            copyObservations[path] = observation(index, fileNo: UInt64(900_000 + index), at: 3_000)
        }
        try store.catalog.upsertPhotos(copyPhotos, inLibrary: library.id, observations: copyObservations)
        let seen = Set(paths.dropFirst(departures)).union(copies)
        let reconciliation = try store.catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: seen, identityChanges: [], at: Date(timeIntervalSince1970: 5_000)
        )
        XCTAssertEqual(reconciliation.summary.relocated, 0, "une copie n'est jamais rapprochée seule")
        XCTAssertEqual(try store.catalog.relocationOverview(inLibrary: library.id, limit: departures).setAside.count, departures)

        let clock = ContinuousClock()
        var capped: [RelocationProposalGroup] = []
        let cappedTime = try clock.measure { capped = try store.catalog.relocationProposals(inLibrary: library.id) }
        var every: [RelocationProposalGroup] = []
        let everyTime = try clock.measure { every = try store.catalog.relocationProposals(inLibrary: library.id, limit: departures) }
        XCTAssertEqual(capped.count, RelocationProposalLimits.groups)
        XCTAssertEqual(every.count, departures)
        XCTAssertTrue(every.allSatisfy { $0.proposals.count == 1 }, "un seul candidat par départ, aucun choisi")

        let first = try XCTUnwrap(every.first)
        let candidate = try XCTUnwrap(first.proposals.first).candidate.photoID
        var previewResult: RelocationAttachPreview?
        let previewTime = try clock.measure {
            previewResult = try store.catalog.relocationAttachPreview(departureID: first.departure.id, candidatePhotoID: candidate)
        }
        let preview = try XCTUnwrap(previewResult)
        var confirmation: RelocationConfirmResult?
        let confirmTime = try clock.measure {
            confirmation = try store.catalog.confirmRelocation(
                departureID: first.departure.id, candidatePhotoID: candidate, keeping: nil, expecting: preview.fingerprint
            )
        }
        XCTAssertEqual(confirmation, .applied(relocationID: first.departure.id))

        print("MESURE 008 L2 (une machine, catalogue temporaire, sans parcours de dossier) :")
        print("  propositions pour \(departures) départs parmi \(total) photos : \(everyTime) (toutes) ; \(cappedTime) (200 premiers groupes, valeur par défaut)")
        print("  aperçu d'un rattachement : \(previewTime) ; confirmation : \(confirmTime)")
    }
}
