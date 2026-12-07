import AppKit
import CullingCore
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionAccessibilityTests: XCTestCase {
    private func photo() -> Photo {
        Photo(
            id: 1, libraryId: 1, relativePath: "lane.jpg", fileExtension: "jpg", byteSize: 12,
            modifiedAt: .distantPast, state: .present
        )
    }

    func testAccessibleFactsInGridAndList() {
        let grid = PhotoItem()
        _ = grid.view
        let list = PhotoListItem()
        _ = list.view
        let cases: [(PhotoDecision?, Bool, SelectionRole, Bool, String, String)] = [
            (nil, false, .none, false, "Décision : Sans décision", "Sélection : non sélectionnée"),
            (.reject, false, .none, false, "Décision : Rejetée", "Sélection : non sélectionnée"),
            (.keep, true, .primary, false, "Décision : Conservée", "Sélection : sélectionnée, photo principale"),
            (.maybe, true, .selected, true, "Décision : À revoir", "Sélection : sélectionnée"),
        ]
        for (decision, selected, role, grouped, decisionText, selectionText) in cases {
            grid.configure(
                photo: photo(), libraryID: 1, rootURL: nil, thumbnails: nil,
                decision: decision, role: role, grouped: grouped
            )
            grid.isSelected = selected
            grid.setSelectionRole(role, grouped: grouped)
            list.configure(
                photo: photo(), libraryID: 1, rootURL: nil, thumbnails: nil,
                decision: decision, noteKey: 2, role: role, grouped: grouped
            )
            list.isSelected = selected
            list.setSelectionRole(role, grouped: grouped)

            for spoken in [grid.view.accessibilityLabel() ?? "", list.view.accessibilityLabel() ?? ""] {
                XCTAssertTrue(spoken.contains(decisionText), spoken)
                XCTAssertTrue(spoken.contains(selectionText), spoken)
                XCTAssertTrue(spoken.contains("lane.jpg"))
            }
        }
    }

    func testDecisionTextsMatchDataModel() {
        XCTAssertEqual(DecisionMarkStyle.decisionText(.keep), "Décision : Conservée")
        XCTAssertEqual(DecisionMarkStyle.decisionText(.maybe), "Décision : À revoir")
        XCTAssertEqual(DecisionMarkStyle.decisionText(.reject), "Décision : Rejetée")
        XCTAssertEqual(DecisionMarkStyle.decisionText(nil), "Décision : Sans décision")
        XCTAssertEqual(DecisionMarkStyle.selectionText(isSelected: false, role: .none, grouped: false),
                       "Sélection : non sélectionnée")
        XCTAssertEqual(DecisionMarkStyle.selectionText(isSelected: true, role: .primary, grouped: true),
                       "Sélection : sélectionnée, photo principale")
        XCTAssertEqual(DecisionMarkStyle.selectionText(isSelected: true, role: .selected, grouped: true),
                       "Sélection : sélectionnée")
    }
}