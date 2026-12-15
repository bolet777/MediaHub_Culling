import CullingCore
import CullingMedia
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 064 : la valeur appliquée à la grille. Pure ; aucune vue montée sauf pour le pont.
@MainActor
final class PhotoGridSnapshotTests: XCTestCase {
    private let thumbnails = ThumbnailLoader(
        cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("culling-snapshot-unused")
    )

    private func photo(_ id: Int64) -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: "p/IMG_\(id).jpg", fileExtension: "jpg",
            byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    func testWithoutAFullSelectionTheSelectionIsThePrimaryAlone() {
        let snapshot = PhotoGridSnapshot(
            photos: [photo(1), photo(2)], libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: 2, focusToken: 0
        )
        XCTAssertEqual(snapshot.selection, .single(2))
        let empty = PhotoGridSnapshot(
            photos: [], libraryID: 1, rootURL: nil, thumbnails: thumbnails, selectedID: nil, focusToken: 0
        )
        XCTAssertEqual(empty.selection, .empty)
    }

    func testAFullSelectionWinsOverThePrimaryAlone() {
        let group = SelectionState(order: [1, 3, 2], anchor: 1)
        let snapshot = PhotoGridSnapshot(
            photos: [photo(1), photo(2), photo(3)], libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: 3, selection: group, focusToken: 0
        )
        XCTAssertEqual(snapshot.selection, group)
    }

    func testDefaultsMatchTheFormerApplyDefaults() {
        let snapshot = PhotoGridSnapshot(
            photos: [], libraryID: 4, rootURL: nil, thumbnails: thumbnails, selectedID: nil, focusToken: 7
        )
        XCTAssertEqual(snapshot.decisions, [:])
        XCTAssertEqual(snapshot.noteKeys, [:])
        XCTAssertEqual(snapshot.coupleIdentities, [])
        XCTAssertEqual(snapshot.displayMode, .thumbnails)
        XCTAssertTrue(snapshot.showThumbnailFileNames)
        XCTAssertEqual(snapshot.revealToken, 0)
        XCTAssertEqual(snapshot.focusToken, 7)
    }

    func testFileNamesAffectTheLayoutOnlyInThumbnailMode() {
        func names(_ mode: LibraryDisplayMode, _ preference: Bool) -> Bool {
            PhotoGridSnapshot(
                photos: [], libraryID: 1, rootURL: nil, thumbnails: thumbnails, selectedID: nil, focusToken: 0,
                displayMode: mode, showThumbnailFileNames: preference
            ).layoutShowsFileNames
        }
        XCTAssertTrue(names(.thumbnails, true))
        XCTAssertFalse(names(.thumbnails, false))
        XCTAssertFalse(names(.list, true))
        XCTAssertFalse(names(.list, false))
    }

    func testTheBridgeCarriesEveryPropertyIntoTheSnapshot() {
        let group = SelectionState(order: [1, 2], anchor: 1)
        let root = URL(fileURLWithPath: "/tmp/culling-snapshot-root")
        let bridge = PhotoGrid(
            photos: [photo(1), photo(2)], libraryID: 9, rootURL: root, thumbnails: thumbnails, focusToken: 3,
            decisions: [1: .keep], noteKeys: [2: -1], selection: group, displayMode: .list,
            showThumbnailFileNames: false, revealToken: 5, selectedID: .constant(2), onDecision: { _ in },
            coupleIdentities: [2]
        )
        let snapshot = bridge.snapshot
        XCTAssertEqual(snapshot.photos.map(\.id), [1, 2])
        XCTAssertEqual(snapshot.libraryID, 9)
        XCTAssertEqual(snapshot.rootURL, root)
        XCTAssertTrue(snapshot.thumbnails === thumbnails)
        XCTAssertEqual(snapshot.selection, group)
        XCTAssertEqual(snapshot.focusToken, 3)
        XCTAssertEqual(snapshot.decisions, [1: .keep])
        XCTAssertEqual(snapshot.noteKeys, [2: -1])
        XCTAssertEqual(snapshot.coupleIdentities, [2])
        XCTAssertEqual(snapshot.displayMode, .list)
        XCTAssertFalse(snapshot.showThumbnailFileNames)
        XCTAssertEqual(snapshot.revealToken, 5)
    }
}
