import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 009 : **captures de la vraie fenêtre**, **sur demande seulement** (`CULLING_VIEWER_SNAPSHOT=<dossier>`).
/// Aucune assertion : les images sont écrites dans le dossier donné pour être **regardées** (essai graphique réel,
/// distinct des tests). La fenêtre est montée hors écran avec des fixtures synthétiques temporaires ; rien n'est
/// touché en dehors du dossier de sortie.
///
///     CULLING_VIEWER_SNAPSHOT=/tmp/culling-viewer-snapshots swift test --filter ViewerSnapshotTests
@MainActor
final class ViewerSnapshotTests: XCTestCase {
    func testWriteSnapshotsOfTheRealWindow() async throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_VIEWER_SNAPSHOT"] else {
            throw XCTSkip("CULLING_VIEWER_SNAPSHOT n'est pas défini : aucune capture.")
        }
        _ = NSApplication.shared
        let outputURL = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-snap-\(UUID().uuidString)")
        let preferencesName = "culling-test-viewer-snap-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-viewer-snap")
        try ViewerFixtures.populate(library, profile: .demo)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"), cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count >= ViewerFixtures.alwaysWrittenNames.count }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.titled, .resizable, .closable],
            backing: .buffered, defer: false
        )
        let host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(nanoseconds: 800_000_000)

        func snapshot(_ name: String) throws {
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: outputURL.appendingPathComponent("\(name).png"))
            print("CAPTURE \(name).png \(rep.pixelsWide)×\(rep.pixelsHigh)")
        }
        func open(_ name: String) async throws {
            let photo = try XCTUnwrap(model.photos.first { $0.fileName == name }, name)
            if model.viewerSession.isViewerOpen { model.closeViewer() }
            model.selectedPhotoID = photo.id
            model.openViewer()
            await waitUntil { model.viewer.photoID == photo.id && model.viewer.level != .loading }
            try await Task.sleep(nanoseconds: 400_000_000)
        }

        try snapshot("01-grille")
        try await open(ViewerFixtures.mire)
        try snapshot("02-mire-ajustee")
        model.viewer.toggleActual()
        await waitUntil { model.viewer.level == .actual }
        try await Task.sleep(nanoseconds: 400_000_000)
        try snapshot("03-mire-100pourcent")
        model.viewer.toggleActual()
        try await open(ViewerFixtures.empty)
        try snapshot("04-fichier-illisible")
        try await open(ViewerFixtures.tiny)
        try snapshot("05-minuscule")
        try await open(ViewerFixtures.orientationName(6))
        try snapshot("06-orientation-6")
        model.closeViewer()
        try await Task.sleep(nanoseconds: 400_000_000)
        try snapshot("07-retour-grille")
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 15) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }
}
