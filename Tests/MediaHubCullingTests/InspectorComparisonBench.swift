import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Banc commun à la mesure de hauteur et aux captures « avant / après » de la slice 040
/// (`specs/040-inspecteur-droit-simplifie/baseline.md`). Il ne dépend que de `PhotoPreview`, du modèle et des
/// marqueurs de disposition qui existent avant comme après la slice : le même fichier s'exécute sur l'ancien
/// inspecteur et sur le nouveau, avec les mêmes fichiers temporaires, la même largeur, la même sélection,
/// le même contenu et le même état de dépliage.
@MainActor
final class InspectorComparisonBench {
    /// Conditions de mesure de SC-001 : une photo JPEG seule, sections fermées, sans décision, note vide.
    static let panelWidth: CGFloat = 340
    /// Panneau étroit : 280 pt, soit 240 pt de contenu. La fenêtre réelle garde 340 pt ; ce cas vérifie qu'une
    /// largeur de référence ne devient pas une largeur fixe.
    static let narrowWidth: CGFloat = 280

    static let longName = "nom-tres-long-" + String(repeating: "abcdefghij", count: 9) + ".jpg"

    let support: URL
    let library: TemporaryLibrary
    let preferencesName: String
    let model: AppModel
    private var window: NSWindow?

    static func make() async throws -> InspectorComparisonBench {
        _ = NSApplication.shared
        let library = try TemporaryLibrary(prefix: "culling-inspector-bench")
        try library.addImage("portrait.jpg", width: 480, height: 720, shade: 0.30)
        try library.addImage("paysage.jpg", width: 720, height: 480, shade: 0.45)
        try library.addImage(longName, width: 720, height: 480, shade: 0.55)
        try library.addImage("IMG_2001.jpg", width: 720, height: 480, shade: 0.35)
        try library.addFile("IMG_2001.dng", contents: "pas un DNG d'appareil")
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.40), to: "conflit.jpg", in: library)
        return try await InspectorComparisonBench(library: library, files: 6)
    }

    private init(library: TemporaryLibrary, files: Int) async throws {
        self.library = library
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-inspector-bench-\(UUID().uuidString)")
        preferencesName = "culling-inspector-bench-\(UUID().uuidString)"
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil },
            // Aucune boîte de dialogue, aucune écriture dans un fichier, aucune sauvegarde hors du dossier temporaire.
            chooseWriteFolder: { nil },
            chooseNotesActivation: { _ in false },
            chooseDecisionsActivation: { _ in false },
            chooseKeywordsActivation: { _ in false },
            fileWriteBackups: support.appendingPathComponent("backups")
        )
        await model.start()?.value
        await model.add(folder: library.root)
        try await Self.wait("découverte") {
            self.model.photos.count == files && self.model.activeRun == nil
                && self.model.keywordIndexing == .idle && self.model.discovery == .idle
                && self.model.browseEntries.contains { $0.kind == .couple }
        }
    }

    func close() {
        window?.orderOut(nil)
        model.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    static func wait(_ what: String, timeout: TimeInterval = 20, _ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(condition(), "condition non atteinte : \(what)")
    }

    func id(_ path: String) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    /// Sélection dans l'ordre donné ; la principale est la dernière.
    func select(_ paths: [String]) async throws {
        let ids = try paths.map { try id($0) }
        model.applySelection(SelectionState(order: ids, anchor: ids.first))
        // Sans fenêtre montée, rien ne charge l'aperçu : `mount` attend alors que l'aperçu soit prêt.
        guard window != nil else { return }
        try await Self.wait("aperçu de la sélection \(paths)") {
            guard let shown = self.model.consultedFile(forEntry: self.model.selectedPhotoID ?? -1) else { return false }
            if case .image = self.model.preview.phase, self.model.preview.photoID == shown.id { return true }
            if case .failed = self.model.preview.phase, self.model.preview.photoID == shown.id { return true }
            return false
        }
    }

    /// Une note locale de 2 contre une note de fichier de 5 : « Notes différentes ».
    func makeNoteConflict(path: String) async throws {
        let photoID = try id(path)
        try await select([path])
        model.rate(PhotoRating(2))
        let read = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, sidecars: [], keywords: [],
            fileRating: FileRatingRead(
                imageToken: .stars(5), imageFailed: false, sidecarToken: nil, sidecarFailed: false
            )
        )
        XCTAssertEqual(try model.catalog?.writeKeywordRead(read, forPhoto: photoID), .written)
        try await Self.wait("notes différentes publiées") { self.model.displayedRatingKey(photoID) != nil }
        try await Task.sleep(nanoseconds: 300_000_000)
    }

    /// Slice 071 : l'alerte d'exemple est un échec d'écriture (un conflit n'est plus montré).
    func makeWriteFailure(path: String) async throws {
        let photoID = try id(path)
        try await select([path])
        model.rate(PhotoRating(2))
        try await Self.wait("note posée") { self.model.ratings[photoID]?.value == 2 }
        try await Task.sleep(nanoseconds: 200_000_000)
        try model.catalog?.recordFileWrite(
            assetID: photoID, kind: .failed, failure: .locked, stars: 2, requestedClear: false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil, adoption: nil, imageToken: nil
        )
        try await Self.wait("échec publié") { self.model.fileWrites[photoID]?.kind == .failed }
        try await Task.sleep(nanoseconds: 300_000_000)
    }

    // MARK: - Montage

    /// État de dépliage tenu par le banc : il survit à un nouveau montage (changement de hauteur de fenêtre).
    final class FoldHolder: ObservableObject {
        @Published var fold = EtatDepliage()
    }

    let foldHolder = FoldHolder()

    private struct Mounted: View {
        @ObservedObject var model: AppModel
        @ObservedObject var holder: FoldHolder

        var body: some View {
            if let library = model.selectedLibrary {
                PhotoPreview(model: model, library: library, fold: $holder.fold)
                    .background(Theme.panel)
            }
        }
    }

    /// Hauteur idéale de l'inspecteur à la largeur donnée, sans défilement : contenu **et pied** compris.
    /// Mesurée dans une fenêtre très haute, d'après les cadres de deux repères qui existent avant comme après la
    /// slice : `preview-effective-state` (tout le contenu, marges comprises) et `inspector-footer` (le pied, s'il
    /// existe ; il n'existe pas dans l'ancien inspecteur, où les réglages sont dans le contenu).
    func naturalHeight(width: CGFloat) async throws -> CGFloat {
        let (_, host) = try await mount(width: width, height: 3000)
        guard let content = Self.markers("preview-effective-state", in: host).first.map(Self.frame) else { return 0 }
        let footer = Self.markers("inspector-footer", in: host).first.map(Self.frame)
        return content.height + (footer.map { $0.height + 1 } ?? 0)
    }

    /// Fenêtre hors écran à la hauteur voulue, avec l'inspecteur seul.
    func mount(width: CGFloat, height: CGFloat) async throws -> (NSWindow, NSHostingView<AnyView>) {
        let host = NSHostingView(rootView: AnyView(
            Mounted(model: model, holder: foldHolder).frame(width: width, height: height).preferredColorScheme(.dark)
        ))
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        window.setContentSize(NSSize(width: width, height: height))
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 400_000_000)
        // Meilleur effort, sans échec : l'aperçu de la sélection courante est chargé ou a échoué.
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, let shown = model.selectedPhotoID.flatMap({ model.consultedFile(forEntry: $0) }) {
            if case .loading = model.preview.phase { try await Task.sleep(nanoseconds: 50_000_000); continue }
            if model.preview.photoID == shown.id { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        host.layoutSubtreeIfNeeded()
        self.window?.orderOut(nil)
        self.window = window
        return (window, host)
    }

    // MARK: - Lecture de la hiérarchie

    static func markers(_ name: String, in root: NSView) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found.append(marker)
            }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    static func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    // MARK: - Capture

    static func writePNG(of view: NSView, to url: URL) throws {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            XCTFail("représentation absente")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("PNG absent")
            return
        }
        try png.write(to: url)
    }

    /// Dernière ligne de pixels qui diffère du fond, en points : contrôle indépendant de `fittingSize`.
    static func inkBottom(of view: NSView) -> CGFloat {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return 0 }
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = CGFloat(rep.pixelsHigh) / view.bounds.height
        guard let background = rep.colorAt(x: 2, y: rep.pixelsHigh - 2) else { return 0 }
        func differs(_ a: NSColor, _ b: NSColor) -> Bool {
            guard let a = a.usingColorSpace(.deviceRGB), let b = b.usingColorSpace(.deviceRGB) else { return false }
            return abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent)
                + abs(a.blueComponent - b.blueComponent) > 0.06
        }
        var row = rep.pixelsHigh - 1
        while row > 0 {
            for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                if let color = rep.colorAt(x: x, y: row), differs(color, background) {
                    return CGFloat(row + 1) / scale
                }
            }
            row -= 1
        }
        return 0
    }
}
