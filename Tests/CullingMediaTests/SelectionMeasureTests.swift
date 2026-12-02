import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Mesures T004, seulement si `CULLING_SELECTION_MEASURE=1`. Aucune assertion de durée.
/// Seuil documenté : 100 ms pour garder l'écriture synchrone.
final class SelectionMeasureTests: XCTestCase {
    func testMeasureSelectionAtTwentyThousandWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["CULLING_SELECTION_MEASURE"] == "1" else {
            throw XCTSkip("CULLING_SELECTION_MEASURE=1 pour mesurer 20 000 photos. Rien n'est asserté.")
        }
        let ids = Array(1...20_000).map(Int64.init)
        let state = SelectionState(order: [ids[2]], anchor: ids[2])
        let rulesStart = Date()
        _ = SelectionRules.apply(.selectAll, to: state, displayed: ids)
        let rules = Date().timeIntervalSince(rulesStart)
        var decisions: [Int64: PhotoDecision] = [:]
        for (index, id) in ids.enumerated() where index % 4 != 3 {
            decisions[id] = index % 4 == 0 ? .keep : (index % 4 == 1 ? .maybe : .reject)
        }
        let summaryStart = Date()
        _ = GroupDecisionSummary.make(ids: ids, decisions: decisions)
        let summary = Date().timeIntervalSince(summaryStart)
        print("M1 selectAll \(rules) s, résumé \(summary) s")

        let prepared = try SelectionFixtures.makeCatalog(count: 20_000)
        defer { prepared.remove() }
        let changes = prepared.photos.map { DecisionChange(photoID: $0.id, decision: .reject) }
        let writeStart = Date()
        _ = try prepared.store.catalog.setDecisions(changes)
        let write = Date().timeIntervalSince(writeStart)
        let collection = try prepared.store.catalog.createManualCollection(
            libraryID: prepared.library.id, name: "Mesure"
        )
        let addStart = Date()
        _ = try prepared.store.catalog.addPhotos(prepared.photos.map(\.id), toCollection: collection.id)
        let add = Date().timeIntervalSince(addStart)
        print("M2 setDecisions \(write) s, addPhotos \(add) s")
    }
}
