import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

@MainActor
final class SimilarPhotoSearchLayoutTests: XCTestCase {
    func testNeedsAnalysisLineStaysCompactAndKeepsItsActionLabel() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let controller = SimilarPhotoSearchController(
            dependencies: .init(
                resolveReference: { _ in .needsAnalysis(.notAnalyzed) },
                rank: { _ in
                    throw CancellationError()
                }
            )
        )
        host.model.similarPhotoSearchController = controller
        controller.start(
            reference: SimilarPhotoReferenceRequest(
                entryIdentity: 1,
                libraryID: libraryID,
                displayFileName: String(repeating: "long-name-", count: 8) + ".jpg"
            )
        )
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if case .referenceNeedsAnalysis = controller.state { break }
            await Task.yield()
        }

        let view = NSHostingView(
            rootView: SimilarPhotoSearchStatusLine(model: host.model)
                .frame(width: 520, alignment: .leading)
        )
        view.layoutSubtreeIfNeeded()

        XCTAssertLessThanOrEqual(view.fittingSize.height, 72)
        XCTAssertFalse(SimilarPhotoSearchText.openAnalysis.isEmpty)
        XCTAssertEqual(
            SimilarPhotoSearchText.openAnalysis,
            L10n.text("SimilarPhotoSearch.openAnalysis")
        )
    }
}
