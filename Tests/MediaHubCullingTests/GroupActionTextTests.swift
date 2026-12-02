import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Libellés exacts de `contracts/selection-groupee.md`. Le singulier vaut pour 1.
final class GroupActionTextTests: XCTestCase {
    func testDecisionMessagesUseTheContractWording() {
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .reject, total: 12, changed: 12, already: 0, missing: 0),
            "12 photos rejetées."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .keep, total: 1, changed: 1, already: 0, missing: 0),
            "1 photo conservée."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .maybe, total: 4, changed: 4, already: 0, missing: 0),
            "4 photos à revoir."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .clear, total: 12, changed: 12, already: 0, missing: 0),
            "Décision retirée de 12 photos."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .clear, total: 1, changed: 1, already: 0, missing: 0),
            "Décision retirée de 1 photo."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .reject, total: 12, changed: 9, already: 3, missing: 0),
            "9 photos rejetées. 3 l'étaient déjà."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .reject, total: 4, changed: 3, already: 1, missing: 0),
            "3 photos rejetées. 1 l'était déjà."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .reject, total: 12, changed: 0, already: 12, missing: 0),
            "Rien à changer : les 12 photos étaient déjà rejetées."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .clear, total: 12, changed: 0, already: 12, missing: 0),
            "Rien à changer : les 12 photos n'avaient déjà aucune décision."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .reject, total: 12, changed: 10, already: 0, missing: 2),
            "10 photos rejetées. 2 photos n'existent plus : ignorées."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .maybe, total: 3, changed: 2, already: 0, missing: 1),
            "2 photos à revoir. 1 photo n'existe plus : ignorée."
        )
        XCTAssertEqual(
            GroupActionText.decisionResult(action: .reject, total: 12, changed: 0, already: 0, missing: 12),
            "Aucune des 12 photos n'existe plus. Rien n'a été modifié."
        )
        XCTAssertEqual(
            GroupActionText.decisionError(cause: "disque plein", count: 12),
            "Les décisions n'ont pas pu être enregistrées : disque plein. Aucune des 12 photos n'a été modifiée."
        )
    }

    func testCollectionAndUndoMessages() {
        XCTAssertEqual(
            GroupActionText.addResult(name: "Lieux", total: 12, added: 12, already: 0, missing: 0),
            "12 photos ajoutées à « Lieux »."
        )
        XCTAssertEqual(
            GroupActionText.addResult(name: "Lieux", total: 5, added: 4, already: 1, missing: 0),
            "4 photos ajoutées à « Lieux ». 1 y était déjà."
        )
        XCTAssertEqual(
            GroupActionText.addResult(name: "Lieux", total: 12, added: 9, already: 3, missing: 0),
            "9 photos ajoutées à « Lieux ». 3 y étaient déjà."
        )
        XCTAssertEqual(
            GroupActionText.addResult(name: "Lieux", total: 12, added: 0, already: 12, missing: 0),
            "Rien à ajouter : les 12 photos sont déjà dans « Lieux »."
        )
        XCTAssertEqual(
            GroupActionText.addError(cause: "Cette collection n'existe plus."),
            "Les photos n'ont pas pu être ajoutées à la collection : Cette collection n'existe plus. Rien n'a été ajouté."
        )
        XCTAssertEqual(GroupActionText.restored(count: 12, missing: 0), "Décisions précédentes rétablies pour 12 photos.")
        XCTAssertEqual(
            GroupActionText.restored(count: 11, missing: 1),
            "Décisions précédentes rétablies pour 11 photos. 1 photo n'existe plus : ignorée."
        )
        XCTAssertEqual(GroupActionText.undoActionName(action: .reject, count: 12), "Rejeter 12 photos")
    }

    func testTheCounterTheMixedStateAndTheForbiddenWords() {
        XCTAssertEqual(GroupActionText.counter(selected: 12, displayed: 240), "12 photos sélectionnées sur 240 affichées")
        XCTAssertEqual(GroupActionText.counterValue(selected: 12, displayed: 240), "12 photos sélectionnées sur 240")
        XCTAssertEqual(GroupActionText.panelTitle(count: 12), "12 photos sélectionnées")
        XCTAssertEqual(GroupActionText.primaryTitle(fileName: "vue-05.jpg"), "Photo principale : vue-05.jpg")
        let mixed = GroupDecisionSummary.make(
            ids: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
            decisions: [1: .keep, 2: .keep, 3: .keep, 4: .keep, 5: .keep, 6: .maybe, 7: .maybe]
        )
        XCTAssertEqual(
            GroupActionText.groupState(mixed),
            "Décisions variées : conservées 5 · à revoir 2 · sans décision 3"
        )
        XCTAssertEqual(
            GroupActionText.groupState(GroupDecisionSummary.make(ids: [1, 2], decisions: [1: .keep, 2: .keep])),
            "Toutes : conservées"
        )
        let blob = [
            GroupActionText.counter(selected: 2, displayed: 4),
            GroupActionText.groupState(mixed),
            GroupActionText.noAdvance,
            GroupActionText.removeNeedsOnePhoto,
            GroupActionText.decisionError(cause: "base", count: 2),
        ].joined(separator: " ")
        for word in ["transaction", "SQL", "asset_id", "sélection multiple", "batch"] {
            XCTAssertFalse(blob.localizedCaseInsensitiveContains(word), word)
        }
    }
}
