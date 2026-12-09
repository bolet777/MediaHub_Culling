import CullingMedia
import XCTest

final class ContentSearchNoNetworkSourceTests: XCTestCase {
    private static let slice042Sources = [
        "CullingCore/SemanticSearchTypes.swift",
        "CullingCore/SemanticSearchCorpus.swift",
        "CullingMedia/MSigLIPTokenizer.swift",
        "CullingMedia/SemanticTextBundle.swift",
        "CullingMedia/SemanticTextEncoding.swift",
        "CullingMedia/CoreMLSemanticTextEncoder.swift",
        "CullingMedia/SemanticModelStore.swift",
        "CullingMedia/SemanticModelLaunch.swift",
        "CullingMedia/ExactScan.swift",
        "CullingMedia/ContentRanking.swift",
        "MediaHubCulling/ContentSearchController.swift",
        "MediaHubCulling/ContentSearchText.swift",
        "MediaHubCulling/ContentSearchFieldMode.swift",
        "MediaHubCulling/ContentSearchQueryTokenizer.swift",
        "MediaHubCulling/ContentSearchProduction.swift",
        "MediaHubCulling/SemanticModelFolderPicker.swift",
        "MediaHubCulling/ContentSearchPanelPresentation.swift",
        "MediaHubCulling/ContentSearchStatePanel.swift",
        "MediaHubCulling/ContentSearchSettingsRow.swift",
        "MediaHubCulling/AppModel+ContentSearchModel.swift",
    ]

    private static let forbidden = [
        "URLSession", "NWConnection", "NWPathMonitor", "URLRequest",
    ]

    func testSlice042SourcesDeclareNoNetworkAPIs() throws {
        let root = try repositorySourcesRoot()
        for relative in Self.slice042Sources {
            let url = root.appendingPathComponent(relative)
            let text = try String(contentsOf: url, encoding: .utf8)
            for token in Self.forbidden {
                XCTAssertFalse(text.contains(token), "\(relative) contient \(token)")
            }
        }
    }

    func testEntitlementsStillHaveNoNetworkClient() throws {
        let source = URL(fileURLWithPath: #filePath)
        let url = try XCTUnwrap(SemanticEntitlementAudit.repositoryEntitlementsURL(near: source))
        let text = try XCTUnwrap(SemanticEntitlementAudit.text(of: url))
        XCTAssertTrue(SemanticEntitlementAudit.declaresAppSandbox(text))
        XCTAssertFalse(SemanticEntitlementAudit.declaresClientNetwork(text))
    }

    private func repositorySourcesRoot() throws -> URL {
        let file = URL(fileURLWithPath: #filePath)
        return file.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
    }
}