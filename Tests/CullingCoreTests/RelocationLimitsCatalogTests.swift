@testable import CullingCore
import CullingTestSupport
import XCTest

/// Slice 008, correction après la livraison 2 : (1) « Oublier » (005) ne retire jamais l'appartenance d'une photo
/// mise à part en attente de rapprochement ; (2) aucune liste n'est tronquée sans total exact ni accès à la suite :
/// historique, photos mises à part, propositions, candidats d'une photo, recherche de rattachement. Les limites
/// sont franchies **aux tailles réelles de page** (`RelocationPaging`). Catalogue temporaire, observations
/// fabriquées, aucun dossier de photos.
final class RelocationLimitsCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private let baseMtimeNs: Int64 = 1_700_000_000_000_000_000

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
    }

    override func tearDown() { store?.remove() }

    private var catalog: Catalog { store.catalog }

    // MARK: - Aides

    private struct Item {
        var id: Int64
        var path: String
        var size: Int64
    }

    private func photo(_ path: String, size: Int64) -> DiscoveredPhoto {
        DiscoveredPhoto(
            relativePath: path, fileExtension: "jpg", byteSize: size,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    private func observation(fileNo: UInt64, size: Int64, at observedAt: Double) -> Observation {
        Observation(
            fileNo: fileNo, volumeUUID: "V", fsKind: .apfs, linkCount: 1, size: size,
            mtimeNs: baseMtimeNs, observedAt: observedAt, basis: .observed
        )
    }

    /// `count` photos décidées, de tailles toutes différentes : chacune deviendra un départ.
    private func makeDecidedPhotos(_ count: Int, prefix: String = "d/IMG_") throws -> [Item] {
        var items: [Item] = []
        for index in 0 ..< count {
            let path = "\(prefix)\(String(format: "%03d", index)).jpg"
            let size = Int64(1_000 + index)
            try catalog.upsertPhotos(
                [photo(path, size: size)], inLibrary: library.id,
                observations: [path: observation(fileNo: UInt64(index + 1), size: size, at: 1_000)]
            )
            let row = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == path })
            try catalog.setDecision(.keep, forPhoto: row.id, at: Date(timeIntervalSince1970: 2_000))
            items.append(Item(id: row.id, path: path, size: size))
        }
        return items
    }

    /// `perItem` copies de chaque photo (même taille, même date, **autre** identifiant de fichier).
    @discardableResult
    private func addCopies(of items: [Item], perItem: Int = 1) throws -> Set<String> {
        var paths = Set<String>()
        var fileNo: UInt64 = 900_000
        for item in items {
            for copy in 0 ..< perItem {
                let path = "c/\(item.id)_\(String(format: "%03d", copy)).jpg"
                fileNo += 1
                try catalog.upsertPhotos(
                    [photo(path, size: item.size)], inLibrary: library.id,
                    observations: [path: observation(fileNo: fileNo, size: item.size, at: 3_000)]
                )
                paths.insert(path)
            }
        }
        return paths
    }

    /// Découverte complète qui ne revoit que `seen` : toutes les photos décidées absentes deviennent des départs.
    private func reconcile(seen: Set<String>) throws {
        let result = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: seen, identityChanges: [], at: Date(timeIntervalSince1970: 5_000)
        )
        XCTAssertEqual(result.summary.relocated, 0, "une copie n'est jamais rapprochée seule")
    }

    private func photoID(_ path: String) throws -> Int64 {
        try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == path }, path).id
    }

    // MARK: - « Oublier » et les photos en attente de rapprochement

    func testForgettingNeverRemovesTheMembershipsOfAPhotoWaitingForARelocation() throws {
        let collection = try catalog.createManualCollection(libraryID: library.id, name: "À imprimer", addingPhotoID: nil)
        let items = try makeDecidedPhotos(2)
        let departing = items[0], staying = items[1]
        let copies = try addCopies(of: [departing])
        for item in items { try catalog.addPhoto(item.id, toCollection: collection.id) }
        // Un ancien introuvable, sans départ (antérieur à la 008) : oubliable comme avant.
        try store.rawExecute("""
            INSERT INTO cull_member (collection_id, asset_id, added_at, rel_path)
            VALUES (\(collection.id), 900001, 1, 'Lieux/ancien.jpg')
            """)
        try reconcile(seen: copies.union([staying.path]))

        func summary() throws -> ManualCollectionSummary {
            try XCTUnwrap(catalog.manualCollectionSummaries(inLibrary: library.id).first { $0.id == collection.id })
        }
        let before = try summary()
        XCTAssertEqual(before.missingCount, 2, "la photo partie et l'ancien introuvable")
        XCTAssertEqual(before.awaitingRelocationCount, 1)
        XCTAssertEqual(before.forgettableCount, 1)
        XCTAssertEqual(before.missing.first { $0.assetID == 900_001 }?.awaitsRelocation, false)
        XCTAssertEqual(before.missing.first { $0.assetID == departing.id }?.awaitsRelocation, true)

        let decisions = try store.rawQuery("SELECT * FROM cull_decision ORDER BY asset_id")
        let relocations = try store.rawQuery("SELECT * FROM cull_relocation ORDER BY id")
        XCTAssertEqual(try catalog.forgetMissingMembers(inCollection: collection.id), 1, "seul l'ancien introuvable est oublié")
        let after = try summary()
        XCTAssertEqual(after.missing.map(\.assetID), [departing.id], "la photo en attente garde son appartenance")
        XCTAssertEqual(after.forgettableCount, 0)
        XCTAssertEqual(after.presentCount, 1, "la photo présente ne bouge pas")
        XCTAssertEqual(try catalog.forgetMissingMembers(inCollection: collection.id), 0, "rien d'autre n'est oubliable")
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_decision ORDER BY asset_id"), decisions)
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_relocation ORDER BY id"), relocations)
    }

    func testTheMembershipKeptByTheGuardIsGivenBackByTheRelocation() throws {
        let collection = try catalog.createManualCollection(libraryID: library.id, name: "À imprimer", addingPhotoID: nil)
        let item = try makeDecidedPhotos(1)[0]
        let copies = try addCopies(of: [item])
        try catalog.addPhoto(item.id, toCollection: collection.id)
        try reconcile(seen: copies)

        XCTAssertEqual(try catalog.forgetMissingMembers(inCollection: collection.id), 0, "tentative d'oubli : rien")
        let page = try catalog.relocationProposalPage(inLibrary: library.id)
        let group = try XCTUnwrap(page.groups.first)
        let candidate = try XCTUnwrap(group.proposals.first).candidate.photoID
        let preview = try XCTUnwrap(catalog.relocationAttachPreview(departureID: group.departure.id, candidatePhotoID: candidate))
        XCTAssertEqual(preview.mergedCollectionNames, ["À imprimer"], "la collection à restituer est toujours là")
        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: group.departure.id, candidatePhotoID: candidate, keeping: nil, expecting: preview.fingerprint
            ),
            .applied(relocationID: group.departure.id)
        )
        let summary = try XCTUnwrap(catalog.manualCollectionSummaries(inLibrary: library.id).first { $0.id == collection.id })
        XCTAssertEqual(summary.presentCount, 1, "l'appartenance a été restituée au fichier retrouvé")
        XCTAssertEqual(summary.missingCount, 0)
    }

    // MARK: - Historique et photos mises à part

    func testTheOverviewTotalsAreExactAndEveryDepartureIsReachableAcrossThePageBoundary() throws {
        let count = RelocationPaging.setAside + 3
        let items = try makeDecidedPhotos(count)
        try reconcile(seen: [])

        let first = try catalog.relocationOverview(
            inLibrary: library.id, entryLimit: RelocationPaging.entries, setAsideLimit: RelocationPaging.setAside
        )
        XCTAssertEqual(first.setAside.count, RelocationPaging.setAside)
        XCTAssertEqual(first.setAsideTotal, count, "le total n'est pas la taille de la page")
        XCTAssertTrue(first.hasMoreSetAside)
        XCTAssertFalse(first.isEmpty)

        var limit = RelocationPaging.setAside
        var overview = first
        while overview.hasMoreSetAside {
            limit += RelocationPaging.setAside
            overview = try catalog.relocationOverview(
                inLibrary: library.id, entryLimit: RelocationPaging.entries, setAsideLimit: limit
            )
        }
        XCTAssertEqual(overview.setAside.count, count)
        XCTAssertEqual(Set(overview.setAside.map(\.photoID)), Set(items.map(\.id)), "aucune photo n'est restée inaccessible")
        XCTAssertEqual(Array(overview.setAside.prefix(first.setAside.count)), first.setAside, "la page suivante prolonge la première")

        let nothing = try catalog.relocationOverview(inLibrary: library.id, entryLimit: 0, setAsideLimit: 0)
        XCTAssertTrue(nothing.setAside.isEmpty)
        XCTAssertEqual(nothing.setAsideTotal, count)
    }

    func testTheHistoryTotalsAreExactAndEveryEntryIsReachableAcrossThePageBoundary() throws {
        let count = RelocationPaging.entries + 2
        let items = try makeDecidedPhotos(count)
        try addCopies(of: items)
        try reconcile(seen: Set(try catalog.photos(inLibrary: library.id).map(\.relativePath).filter { $0.hasPrefix("c/") }))

        let page = try catalog.relocationProposalPage(inLibrary: library.id, groupLimit: count)
        XCTAssertEqual(page.groups.count, count)
        for (index, group) in page.groups.enumerated() {
            let candidate = try XCTUnwrap(group.proposals.first).candidate.photoID
            let preview = try XCTUnwrap(catalog.relocationAttachPreview(departureID: group.departure.id, candidatePhotoID: candidate))
            XCTAssertEqual(
                try catalog.confirmRelocation(
                    departureID: group.departure.id, candidatePhotoID: candidate, keeping: nil,
                    expecting: preview.fingerprint, at: Date(timeIntervalSince1970: 6_000 + Double(index))
                ),
                .applied(relocationID: group.departure.id)
            )
        }

        let first = try catalog.relocationOverview(
            inLibrary: library.id, entryLimit: RelocationPaging.entries, setAsideLimit: RelocationPaging.setAside
        )
        XCTAssertEqual(first.entries.count, RelocationPaging.entries)
        XCTAssertEqual(first.historyTotal, count)
        XCTAssertEqual(first.appliedTotal, count, "le compteur d'appliqués est le total, pas la page")
        XCTAssertEqual(first.appliedCount, count)
        XCTAssertTrue(first.hasMoreEntries)
        XCTAssertEqual(first.setAsideTotal, 0)

        var limit = RelocationPaging.entries
        var overview = first
        while overview.hasMoreEntries {
            limit += RelocationPaging.entries
            overview = try catalog.relocationOverview(
                inLibrary: library.id, entryLimit: limit, setAsideLimit: RelocationPaging.setAside
            )
        }
        XCTAssertEqual(overview.entries.count, count)
        XCTAssertEqual(Set(overview.entries.map(\.photoID)), Set(items.map(\.id)))
        XCTAssertEqual(Array(overview.entries.prefix(first.entries.count)), first.entries)

        // Défaire une entrée garde l'historique entier et fait baisser le seul compteur des appliqués.
        let latest = try XCTUnwrap(overview.entries.first { $0.isLatestForPhoto })
        XCTAssertEqual(try catalog.undoRelocation(id: latest.id), .undone)
        let undone = try catalog.relocationOverview(inLibrary: library.id, entryLimit: 1, setAsideLimit: 1)
        XCTAssertEqual(undone.historyTotal, count)
        XCTAssertEqual(undone.appliedTotal, count - 1)
        XCTAssertEqual(undone.setAsideTotal, 1)
    }

    // MARK: - Propositions

    func testTheProposalTotalIsExactAndEveryGroupIsReachableAcrossThePageBoundary() throws {
        let count = RelocationPaging.proposalGroups + 5
        let items = try makeDecidedPhotos(count)
        let withCopy = Array(items.dropLast(3))
        let copies = try addCopies(of: withCopy)
        try reconcile(seen: copies)

        let first = try catalog.relocationProposalPage(inLibrary: library.id)
        XCTAssertEqual(first.groups.count, RelocationPaging.proposalGroups)
        XCTAssertEqual(first.total, withCopy.count, "seules les photos qui ont un candidat comptent")
        XCTAssertEqual(first.proposedDepartureIDs.count, withCopy.count, "même pour celles que la page ne charge pas")
        XCTAssertTrue(first.hasMore)
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).setAsideTotal, count)

        var limit = RelocationPaging.proposalGroups
        var page = first
        while page.hasMore {
            limit += RelocationPaging.proposalGroups
            page = try catalog.relocationProposalPage(inLibrary: library.id, groupLimit: limit)
        }
        XCTAssertEqual(page.groups.count, withCopy.count)
        XCTAssertEqual(Set(page.groups.map(\.departure.photoID)), Set(withCopy.map(\.id)))
        XCTAssertEqual(Array(page.groups.prefix(first.groups.count)), first.groups)
        let unproposed = Set(items.suffix(3).map(\.id))
        XCTAssertTrue(page.groups.allSatisfy { !unproposed.contains($0.departure.photoID) })
        // L'ancienne fonction garde son comportement (200 groupes, sans total).
        XCTAssertEqual(try catalog.relocationProposals(inLibrary: library.id).count, withCopy.count)
    }

    func testTheCandidatesOfOnePhotoAreReachableAcrossThePageBoundary() throws {
        let item = try makeDecidedPhotos(1)[0]
        let total = RelocationPaging.candidates + 3
        let copies = try addCopies(of: [item], perItem: total)
        try reconcile(seen: copies)

        let first = try catalog.relocationProposalPage(inLibrary: library.id)
        let group = try XCTUnwrap(first.groups.first)
        XCTAssertEqual(group.proposals.count, RelocationPaging.candidates)
        XCTAssertEqual(group.hiddenProposals, 3, "le nombre de candidats non montrés est exact")

        var limit = RelocationPaging.candidates
        var shown = group
        while shown.hiddenProposals > 0 {
            limit += RelocationPaging.candidates
            let page = try catalog.relocationProposalPage(inLibrary: library.id, candidateLimits: [group.departure.id: limit])
            shown = try XCTUnwrap(page.groups.first)
        }
        XCTAssertEqual(shown.proposals.count, total)
        XCTAssertEqual(Set(shown.proposals.map(\.candidate.path)), copies, "aucun candidat n'est resté inaccessible")
        XCTAssertEqual(Array(shown.proposals.prefix(group.proposals.count)), group.proposals)
    }

    // MARK: - Recherche de rattachement

    func testTheSearchTotalIsExactAndEveryMatchIsReachableAcrossThePageBoundary() throws {
        let count = RelocationPaging.search + 3
        var expected: [String] = []
        for index in 0 ..< count {
            let path = "s/match_\(String(format: "%03d", index)).jpg"
            expected.append(path)
            try catalog.upsertPhotos([photo(path, size: 100)], inLibrary: library.id)
        }
        // Ni l'un ni l'autre ne correspond : `_` et `%` sont des caractères, pas des jokers.
        try catalog.upsertPhotos([photo("s/matchX001.jpg", size: 100), photo("o/autre.jpg", size: 100)], inLibrary: library.id)

        let first = try catalog.relocationAttachSearch(inLibrary: library.id, matching: "match_")
        XCTAssertEqual(first.results.count, RelocationPaging.search)
        XCTAssertEqual(first.total, count)
        XCTAssertTrue(first.hasMore)

        var limit = RelocationPaging.search
        var page = first
        while page.hasMore {
            limit += RelocationPaging.search
            page = try catalog.relocationAttachSearch(inLibrary: library.id, matching: "match_", limit: limit)
        }
        XCTAssertEqual(page.results.map(\.path), expected, "toutes les correspondances, dans l'ordre")
        XCTAssertEqual(Array(page.results.prefix(first.results.count)), first.results)

        let empty = try catalog.relocationAttachSearch(inLibrary: library.id, matching: "   ")
        XCTAssertEqual(empty, RelocationSearchPage(results: [], total: 0))
        XCTAssertEqual(try catalog.relocationAttachSearch(inLibrary: library.id, matching: "%").total, 0, "« % » n'est pas un joker")
        XCTAssertEqual(try catalog.relocationAttachCandidates(inLibrary: library.id, matching: "match_").count, RelocationPaging.search)
    }

    func testNothingAtAllIsReportedAsEmptyWithZeroTotals() throws {
        let overview = try catalog.relocationOverview(inLibrary: library.id, entryLimit: 50, setAsideLimit: 50)
        XCTAssertTrue(overview.isEmpty)
        XCTAssertEqual([overview.appliedTotal, overview.historyTotal, overview.setAsideTotal], [0, 0, 0])
        XCTAssertEqual(try catalog.relocationProposalPage(inLibrary: library.id), .empty)
    }
}
