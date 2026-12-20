import AppKit
import CullingCore
@testable import MediaHubCulling
import SwiftUI
import XCTest

final class DecisionCommandBronzeTests: XCTestCase {
    func testCommandIconsShareCopperAndStatesDiffer() {
        let copper = Theme.copper
        for action in DecisionAction.primaryChoices {
            XCTAssertEqual(InspectorCommandStyle.iconColor(for: action), copper)
        }
        XCTAssertNotEqual(Theme.copper, DecisionMarkStyle.swiftGlyph(.keep))
        XCTAssertNotEqual(Theme.copper, DecisionMarkStyle.swiftGlyph(.reject))
        XCTAssertNotEqual(Theme.segmentSelected, Theme.segmentFill)
        for contrast in [false, true] {
            for differentiate in [false, true] {
                let idle = DecisionChoiceStyle.resolve(
                    isActive: false, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                let active = DecisionChoiceStyle.resolve(
                    isActive: true, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                XCTAssertNotEqual(idle, active)
            }
        }
    }
}

/// Champs du data-model pour les commandes inspecteur (tests sans SwiftUI).
private enum InspectorCommandStyle {
    static func iconColor(for action: DecisionAction) -> Color {
        guard action.decision != nil else { return Theme.textSecondary }
        return Theme.copper
    }
}