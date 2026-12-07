import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionVeilTests: XCTestCase {
    private func jpegImage() -> CGImage {
        let data = try! KeywordFixtures.jpeg(shade: 0.5)
        return NSImage(data: data)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    private func presentPhoto() -> Photo {
        Photo(
            id: 1, libraryId: 1, relativePath: "x.jpg", fileExtension: "jpg", byteSize: 20,
            modifiedAt: .distantPast, state: .present
        )
    }

    func testRejectVeilOnlyOnImageLayerAndTransitions() {
        let photo = presentPhoto()
        let item = PhotoItem()
        _ = item.view
        item.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.view.layoutSubtreeIfNeeded()
        item.applyThumbnailForTesting(jpegImage())
        item.updateDecision(.reject)

        XCTAssertEqual(item.photoVeilOpacityForTesting, DecisionMarkStyle.rejectVeilOpacity, accuracy: 0.001)
        XCTAssertEqual(item.view.alphaValue, 1)

        item.updateDecision(.keep)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        item.updateDecision(nil)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
    }

    func testUnavailableUnreadableAndMissingImageStayAtFullOpacity() {
        let item = PhotoItem()
        _ = item.view
        let states: [PhotoState] = [.unavailable, .unreadable]
        for state in states {
            let photo = Photo(
                id: 2, libraryId: 1, relativePath: "y.jpg", fileExtension: "jpg", byteSize: 20,
                modifiedAt: .distantPast, state: state
            )
            item.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
            XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        }
        item.configure(photo: presentPhoto(), libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001, "pas d'image : pas de voile")
    }

    func testReuseResetsVeilAndDecodedImageIsUnchanged() {
        let image = jpegImage()
        let item = PhotoItem()
        _ = item.view
        item.configure(photo: presentPhoto(), libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject)
        item.applyThumbnailForTesting(image)
        item.updateDecision(.reject)
        let before = image.dataProvider?.data as Data?

        item.prepareForReuse()
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)

        var kept = presentPhoto()
        kept.relativePath = "z.jpg"
        item.configure(photo: kept, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .keep)
        item.applyThumbnailForTesting(image)
        XCTAssertEqual(item.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        let after = image.dataProvider?.data as Data?
        XCTAssertEqual(before, after)
    }

    func testListModeVeilAndModeSwitchReuse() {
        let photo = presentPhoto()
        let list = PhotoListItem()
        _ = list.view
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .reject, noteKey: 0)
        list.applyThumbnailForTesting(jpegImage())
        list.updateDecision(.reject)
        XCTAssertEqual(list.photoVeilOpacityForTesting, DecisionMarkStyle.rejectVeilOpacity, accuracy: 0.001)

        list.prepareForReuse()
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: nil, noteKey: 0)
        XCTAssertEqual(list.photoVeilOpacityForTesting, 1, accuracy: 0.001)
        XCTAssertNil(list.decisionIndicator)
    }

    func testViewerAndComparisonDoNotApplyPhotoVeil() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sources = [
            root.appendingPathComponent("Sources/MediaHubCulling/PhotoViewer.swift"),
            root.appendingPathComponent("Sources/MediaHubCulling/PhotoComparison.swift"),
            root.appendingPathComponent("Sources/MediaHubCulling/PhotoPreview.swift"),
        ]
        for path in sources {
            let text = try String(contentsOf: path, encoding: .utf8)
            XCTAssertFalse(text.contains("DecisionMarkStyle.photoVeilOpacity"))
            XCTAssertFalse(text.contains("setPhotoVeil"))
        }
    }
}