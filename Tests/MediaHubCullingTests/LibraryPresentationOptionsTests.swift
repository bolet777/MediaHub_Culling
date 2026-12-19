import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Préférences du menu Présentation (slice 058) : défauts, persistance, sélection, liste.
@MainActor
final class LibraryPresentationOptionsTests: XCTestCase {
    func testBoolPreferencesDefaultToCurrentBehaviorWhenAbsent() {
        let read = LibraryPresentationPreference.read(
            sortStored: nil, modeStored: nil, thumbnailNamesStored: nil, inspectorStored: nil
        )
        XCTAssertTrue(read.showsThumbnailFileNames)
        XCTAssertTrue(read.keepInspectorVisible)
        XCTAssertEqual(
            LibraryPresentationPreference.boolPreference(stored: "yes", default: true),
            true,
            "un type inattendu garde le défaut"
        )
    }

    func testThumbnailNamesAndInspectorPersistAcrossANewModel() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }

        XCTAssertTrue(host.model.presentation.showThumbnailFileNames)
        XCTAssertTrue(host.model.presentation.keepInspectorVisible)

        host.model.presentation.setShowThumbnailFileNames(false)
        host.model.presentation.setKeepInspectorVisible(false)
        await host.reopen()
        XCTAssertFalse(host.model.presentation.showThumbnailFileNames)
        XCTAssertFalse(host.model.presentation.keepInspectorVisible)
    }

    func testKeepInspectorVisibleShowsThePaneEvenWithoutASelection() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        XCTAssertTrue(host.model.presentation.keepInspectorVisible)
        XCTAssertNil(host.model.selectedPhotoID)
    }

    func testUncheckedPreferenceHidesThePaneOnlyWithoutASelection() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        XCTAssertTrue(host.model.showsInspector, "coché : affiché sans sélection")
        try host.select(["vrac/h.jpg"])
        let primary = try host.id("vrac/h.jpg")

        host.model.presentation.setKeepInspectorVisible(false)
        XCTAssertEqual(host.model.selectedPhotoID, primary)
        XCTAssertTrue(host.model.showsInspector, "décoché : une sélection garde l'inspecteur")

        host.model.applySelection(.empty)
        XCTAssertFalse(host.model.showsInspector, "décoché : sans sélection, l'inspecteur se cache")

        host.model.presentation.setKeepInspectorVisible(true)
        XCTAssertTrue(host.model.showsInspector, "coché : affiché sans sélection")
    }

    func testListModeTogglingThumbnailNamesDoesNotScrollOrChangeSelection() {
        _ = NSApplication.shared
        let cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("presentation-list-\(UUID().uuidString)")
        let thumbnails = ThumbnailLoader(cacheDirectory: cache)
        defer { try? FileManager.default.removeItem(at: cache) }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 280),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        let grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 280))
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)

        let count = 400
        let photos = (0 ..< count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: String(format: "lot/%04d.jpg", index),
                fileExtension: "jpg", byteSize: 10,
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                state: .unavailable
            )
        }
        let focusIndex = 200
        let selection = SelectionState.single(photos[focusIndex].id)

        grid.apply(
            photos: photos, libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection.primary, selection: selection, focusToken: 0,
            displayMode: .list, showThumbnailFileNames: true
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let layout = grid.collectionView.collectionViewLayout
        guard let initialFrame = layout?.layoutAttributesForItem(at: IndexPath(item: focusIndex, section: 0))?.frame
        else { return XCTFail("pas de disposition initiale") }
        grid.contentView.scroll(to: NSPoint(x: 0, y: max(0, initialFrame.minY - 36)))
        grid.reflectScrolledClipView(grid.contentView)
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let focusFrame = layout?.layoutAttributesForItem(at: IndexPath(item: focusIndex, section: 0))?.frame
        let visible = grid.collectionView.visibleRect
        XCTAssertNotNil(focusFrame)
        XCTAssertTrue(
            visible.intersects(focusFrame!),
            "la photo sélectionnée doit être visible avant le basculement"
        )
        let offsetBefore = grid.contentView.bounds.origin.y
        let beforeStride = GridMetrics.rowStride(forWidth: grid.bounds.width, displayMode: .list)
        XCTAssertGreaterThan(
            abs(focusFrame!.midY - visible.midY), beforeStride * 0.25,
            "la sélection doit être visible mais pas centrée"
        )

        grid.apply(
            photos: photos, libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection.primary, selection: selection, focusToken: 0,
            displayMode: .list, showThumbnailFileNames: false
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertEqual(grid.selectedID, selection.primary)
        XCTAssertEqual(grid.contentView.bounds.origin.y, offsetBefore, accuracy: 0.5)
        let afterFrame = layout?.layoutAttributesForItem(at: IndexPath(item: focusIndex, section: 0))?.frame
        XCTAssertEqual(afterFrame?.minY ?? -1, focusFrame?.minY ?? -2, accuracy: 0.5)
    }
}