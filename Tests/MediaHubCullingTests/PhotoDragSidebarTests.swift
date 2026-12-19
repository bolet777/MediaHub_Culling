import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Barre latérale réelle : surbrillance, refus, dépôt et défilement pendant le glissement.
@MainActor
final class PhotoDragSidebarTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-drag-sidebar-\(UUID().uuidString)")
        preferencesName = "culling-test-drag-sidebar-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-drag-sidebar")
        for (index, path) in ["a.jpg", "b.jpg", "c.jpg"].enumerated() {
            try library.addImage(path, shade: 0.2 + Double(index) * 0.2)
        }
    }

    override func tearDown() async throws {
        model?.shutDown()
        window?.orderOut(nil)
        window = nil
        model = nil
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func testTheSidebarAcceptsAManualCollectionAndRefusesASmartOne() async throws {
        try await mount(collections: 2)
        let manual = try XCTUnwrap(model.collectionLists.manualCollections.first { $0.collection.name == "Cible" })
        let smart = try XCTUnwrap(model.collectionLists.collections.first { $0.collection.name == "Intelligente" })
        let surface = try dragSurface()
        let photo = try XCTUnwrap(model.photos.first { $0.relativePath == "b.jpg" })
        let manualPoint = try windowPoint(name: "sidebar-manual-row", label: "Cible")
        XCTAssertFalse(hit(manualPoint) is SidebarDragView, "sans glissement, les clics traversent la surface")
        model.beginPhotoDrag(PhotoDrag.Payload(libraryID: model.selectedLibraryID!, photoIDs: [photo.id]))
        XCTAssertTrue(hit(manualPoint) is SidebarDragView, "pendant le glissement, la surface reçoit le dépôt")
        XCTAssertEqual(surface.applyDrag(at: manualPoint), .copy)
        XCTAssertEqual(model.photoDrag.cue, .accept(manual.id))
        await settle()
        XCTAssertEqual(try marker("sidebar-drop-state", label: "Cible").accessibilityValue() as? String, "accept")

        let smartPoint = try windowPoint(name: "sidebar-smart-row", label: "Intelligente")
        XCTAssertEqual(surface.applyDrag(at: smartPoint), [])
        XCTAssertEqual(model.photoDrag.cue, .refuseSmart(smart.id))
        await settle()
        XCTAssertEqual(try marker("sidebar-drop-state", label: "Intelligente").accessibilityValue() as? String, "refuse")

        let libraryPoint = try windowPoint(name: "sidebar-library-row", label: model.selectedLibrary?.name ?? "")
        XCTAssertEqual(surface.applyDrag(at: libraryPoint), [])
        XCTAssertEqual(model.photoDrag.cue, .refuseIncompatible)
        await settle()
        XCTAssertNotNil(markerOrNil("sidebar-drop-banner"))

        let before = try members()
        XCTAssertFalse(surface.performDrop(at: smartPoint))
        XCTAssertEqual(model.groupActions.groupResult?.text, PhotoDragText.smartRefusal)
        XCTAssertEqual(try members(), before)

        model.beginPhotoDrag(PhotoDrag.Payload(libraryID: model.selectedLibraryID!, photoIDs: [photo.id]))
        XCTAssertTrue(surface.performDrop(at: manualPoint))
        XCTAssertEqual(model.collectionLists.manualCollections.first { $0.id == manual.id }?.presentCount, 1)
        XCTAssertEqual(model.groupActions.groupResult?.text, "1 photo ajoutée à « Cible ».")
        XCTAssertNil(model.photoDrag.count)
        let afterHit = hit(manualPoint)
        XCTAssertFalse(afterHit is SidebarDragView, "sans glissement, la ligne reçoit de nouveau le clic")
    }

    func testTheSidebarScrollsWhileDraggingTowardAnOffscreenCollection() async throws {
        try await mount(collections: 24)
        let surface = try dragSurface()
        let row = try marker("sidebar-manual-row", label: "Cible")
        var chain: [String] = []
        var ancestor: NSView? = row
        while let current = ancestor {
            chain.append(String(describing: type(of: current)))
            ancestor = current.superview
        }
        let scroll = try XCTUnwrap(surface.sidebarScrollView(), "chaîne : \(chain.joined(separator: " > "))")
        let grid = first(PhotoGridView.self)
        let gridOrigin = grid?.contentView.bounds.origin.y
        let clip = scroll.contentView
        let before = clip.bounds.origin.y
        XCTAssertGreaterThan((scroll.documentView?.bounds.height ?? 0), clip.bounds.height + 40, "une collection est hors écran")
        model.beginPhotoDrag(PhotoDrag.Payload(libraryID: model.selectedLibraryID!, photoIDs: [model.photos[0].id]))
        let bottom = NSPoint(x: clip.bounds.midX, y: clip.isFlipped ? clip.bounds.height - 2 : 2)
        let windowBottom = clip.convert(bottom, to: nil)
        for _ in 0..<16 { surface.scrollSidebar(at: windowBottom) }
        XCTAssertNotEqual(clip.bounds.origin.y, before, "le bord bas fait défiler la barre")
        let moved = clip.bounds.origin.y
        let top = NSPoint(x: clip.bounds.midX, y: clip.isFlipped ? 2 : clip.bounds.height - 2)
        let windowTop = clip.convert(top, to: nil)
        for _ in 0..<16 { surface.scrollSidebar(at: windowTop) }
        XCTAssertLessThan(clip.bounds.origin.y, moved, "le bord haut remonte")
        if let grid, let gridOrigin {
            XCTAssertEqual(grid.contentView.bounds.origin.y, gridOrigin, "la grille ne défile pas")
        }
        model.photoDrag.finish()
        XCTAssertEqual(try members().count, 0)
    }

    private func mount(collections: Int) async throws {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == 3 && self.model.libraryRun.activeRun == nil }
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        _ = try model.catalog?.createSmartCollection(libraryID: libraryID, name: "Intelligente", components: ["Aucun"])
        for index in 0..<collections {
            let name = index == 0 ? "Cible" : String(format: "Lot %02d", index)
            model.beginCreatingManualCollection(addingSelectedPhoto: false)
            model.setCollectionDraftName(name)
            model.submitCollectionDraft()
        }
        await waitUntil { self.model.collectionLists.collections.contains { $0.collection.name == "Intelligente" } }
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 420),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(width: 1020, height: 420).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        await settle()
    }

    private func dragSurface() throws -> SidebarDragView {
        try XCTUnwrap(first(SidebarDragView.self))
    }

    private func windowPoint(name: String, label: String) throws -> NSPoint {
        let marker = try marker(name, label: label)
        return marker.convert(NSPoint(x: marker.bounds.midX, y: marker.bounds.midY), to: nil)
    }

    private func marker(_ name: String, label: String) throws -> LayoutMarker.MarkerView {
        try XCTUnwrap(markers(name).first { $0.accessibilityLabel() == label }, "\(name) \(label)")
    }

    private func markerOrNil(_ name: String) -> LayoutMarker.MarkerView? {
        markers(name).first
    }

    private func markers(_ name: String) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found.append(marker)
            }
            view.subviews.forEach(walk)
        }
        if let content = window.contentView { walk(content) }
        return found
    }

    private func first<T: NSView>(_ type: T.Type) -> T? {
        func walk(_ view: NSView) -> T? {
            if let found = view as? T { return found }
            for subview in view.subviews {
                if let found = walk(subview) { return found }
            }
            return nil
        }
        guard let content = window.contentView else { return nil }
        return walk(content)
    }

    private func hit(_ windowPoint: NSPoint) -> NSView? {
        guard let content = window.contentView else { return nil }
        return content.hitTest(content.convert(windowPoint, from: nil))
    }

    private func members() throws -> [[String]] {
        let url = support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        return try SelectionFixtures.memberDump(at: url)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition())
    }

    private func settle() async {
        await Task.yield()
        let deadline = Date().addingTimeInterval(0.15)
        while Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
            await Task.yield()
        }
    }
}
