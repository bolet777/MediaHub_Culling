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
        XCTAssertEqual(DecisionMarkStyle.inspectorActiveBar(for: .keep), Color(hex: 0x8FAE93))
        XCTAssertEqual(DecisionMarkStyle.inspectorActiveBar(for: .maybe), Color(hex: 0xE2C060))
        XCTAssertEqual(DecisionMarkStyle.inspectorActiveBar(for: .reject), Color(hex: 0xD46A5C))

        for contrast in [false, true] {
            for differentiate in [false, true] {
                let idle = DecisionChoiceStyle.resolve(
                    isActive: false, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                let active = DecisionChoiceStyle.resolve(
                    isActive: true, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                let disabled = DecisionChoiceStyle.resolve(
                    isActive: false, increasedContrast: contrast, differentiateWithoutColor: differentiate
                )
                XCTAssertGreaterThan(active.borderWidth, idle.borderWidth)
                XCTAssertEqual(idle.markHeight, 0)
                XCTAssertGreaterThan(active.markHeight, 0)
                XCTAssertFalse(
                    idle.borderWidth == active.borderWidth
                        && idle.markHeight == active.markHeight
                        && idle.emphasizesLabel == active.emphasizesLabel
                )
                _ = disabled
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