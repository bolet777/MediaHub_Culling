import CullingCore
import CullingMedia
import CullingTestSupport
import AppKit
import Foundation
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 089 : **mesure**, jamais assertion de durée. Clic sur une étoile dans une grande bibliothèque,
/// écriture dans les fichiers activée. Une vraie photo (JPEG 24 Mpx fabriqué) est notée ; N photos
/// synthétiques, sans fichier, donnent au catalogue la taille de Librairie (81 102) ou de
/// Librairie_Amateur (12 374), avec une note lue dans l'image une fois sur 600.
/// Par clic : fil principal bloqué par `rate`, délai jusqu'à l'étoile affichée dans le modèle,
/// délai jusqu'à l'écriture vérifiée, et plus long blocage du fil principal entre le clic et
/// l'écriture vérifiée. `MEDIAHUB_MEASURE_STAR_N=…` remplace les deux tailles par une seule.
/// Seul `CULLING_MEASURE_TESTS=1` l'exécute.
@MainActor
final class StarClickMeasureTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        guard ProcessInfo.processInfo.environment["CULLING_MEASURE_TESTS"] == "1" else {
            throw XCTSkip("CULLING_MEASURE_TESTS=1 pour exécuter cette mesure.")
        }
    }

    func testStarClickInALargeLibraryWithFileWrites() async throws {
        let sizes = ProcessInfo.processInfo.environment["MEDIAHUB_MEASURE_STAR_N"].flatMap(Int.init).map { [$0] }
            ?? [81_102, 12_374]
        for size in sizes { try await measureClicks(syntheticPhotos: size) }
    }

    private func measureClicks(syntheticPhotos count: Int) async throws {
        let library = try TemporaryLibrary(prefix: "culling-089-measure-lib")
        let backups = try TemporaryLibrary(prefix: "culling-089-measure-bak")
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-089-measure-\(UUID().uuidString)")
        let preferences = "culling-089-measure-\(UUID().uuidString)"
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        let jpeg = library.url("measure.jpg")
        try NoteWriteMeasureTests.noisyJPEG(width: 6_000, height: 4_000).write(to: jpeg)

        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: StarMeasureGrantsAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitFor(seconds: 60) { !model.photos.isEmpty && model.libraryRun.activeRun == nil }
        let id = try XCTUnwrap(model.photos.first).id
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)

        let synthetic = (0..<count).map { index in
            DiscoveredPhoto(
                relativePath: "bench/\(index / 1_000)/p\(index).jpg", fileExtension: "jpg", byteSize: 4_000_000,
                modifiedAt: Date(timeIntervalSince1970: 1_600_000_000 + Double(index)), state: .present
            )
        }
        _ = try catalog.upsertPhotos(synthetic, inLibrary: libraryID)
        try await waitFor(seconds: 300) { model.photos.count == count + 1 }
        var reads: [Int64: FileRatingRead] = [:]
        for (index, photo) in model.photos.enumerated() where photo.id != id {
            reads[photo.id] = FileRatingRead(imageToken: index % 600 == 0 ? .stars(3) : .absent, imageFailed: false)
        }
        try catalog.recordReadRatings(reads)
        try await waitFor(seconds: 300) { model.notes.fileRatings.count >= count }

        var keysMs: [Double] = [], countsMs: [Double] = []
        for _ in 0..<5 {
            var start = DispatchTime.now().uptimeNanoseconds
            _ = model.displayedRatingKeys
            keysMs.append(Self.ms(since: start))
            start = DispatchTime.now().uptimeNanoseconds
            _ = model.noteFilterCounts
            countsMs.append(Self.ms(since: start))
        }
        print(String(
            format: "[089-measure] n=%d : displayedRatingKeys méd %.0f ms ; noteFilterCounts méd %.0f ms (par évaluation)",
            count, Self.median(keysMs), Self.median(countsMs)
        ))

        model.applySelection(SelectionState(order: [id], anchor: id))
        model.performNotesWriteMenu()
        XCTAssertEqual(model.selectedLibrary?.notesWriteEnabled, true)
        // MEDIAHUB_MEASURE_STAR_WINDOW=1 : la fenêtre de l'application est affichée ; le clic compte alors
        // aussi le premier dessin qu'il provoque (corps SwiftUI, grille, inspecteur).
        let window = ProcessInfo.processInfo.environment["MEDIAHUB_MEASURE_STAR_WINDOW"] == "1"
            ? Self.hostWindow(model) : nil
        defer { window?.orderOut(nil) }
        try await Task.sleep(nanoseconds: window == nil ? 500_000_000 : 3_000_000_000)

        if let marker = ProcessInfo.processInfo.environment["MEDIAHUB_MEASURE_STAR_MARKER"] {
            try? "\(getpid())".write(toFile: marker, atomically: true, encoding: .utf8)
        }
        var busy: [Double] = [], blocked: [Double] = [], shown: [Double] = [], written: [Double] = [], stalls: [Double] = []
        for stars in [1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5] {
            let target = PhotoRating(stars)
            let ticker = MainStallTicker()
            ticker.start()
            try await Task.sleep(nanoseconds: 20_000_000)
            let start = DispatchTime.now().uptimeNanoseconds
            model.rate(target)
            if let window {
                window.contentView?.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
            }
            blocked.append(Self.ms(since: start))
            try await waitFor(seconds: 30, poll: 250_000) { model.selectedStarValue == target }
            shown.append(Self.ms(since: start))
            try await waitFor(seconds: 60, poll: 1_000_000) {
                model.noteWriting.fileWriteInFlight == false && model.notes.fileWrites[id]?.kind == .verified
                    && model.notes.fileWrites[id]?.stars == stars
            }
            written.append(Self.ms(since: start))
            try await Task.sleep(nanoseconds: 300_000_000)
            stalls.append(ticker.stop())
            busy.append(ticker.busyMs)
            XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(stars))
        }
        print(String(
            format: "[089-measure] n=%d" + (window == nil ? "" : " fenêtre") + " : bloqué méd %.0f / p90 %.0f ms ; étoile méd %.0f / p90 %.0f ms ; "
                + "écrite méd %.0f ms ; plus long blocage méd %.0f / max %.0f ms ; occupé méd %.0f ms",
            count, Self.median(blocked), Self.p90(blocked), Self.median(shown), Self.p90(shown),
            Self.median(written), Self.median(stalls), stalls.max() ?? 0, Self.median(busy)
        ))
        print("[089-measure] n=\(count) étoile par clic : " + shown.map { String(format: "%.0f", $0) }.joined(separator: ","))
    }

    private static func hostWindow(_ model: AppModel) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 80, y: 60, width: 1_500, height: 950),
            styleMask: [.titled, .resizable, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = NSHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.makeKeyAndOrderFront(nil)
        return window
    }

    private func waitFor(
        seconds: Double, poll: UInt64 = 10_000_000, _ condition: @MainActor () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: poll) }
        XCTAssertTrue(condition(), "condition non atteinte en \(seconds) s")
    }

    private static func ms(since start: UInt64) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    }

    private static func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
    private static func p90(_ values: [Double]) -> Double {
        values.sorted()[Int(Double(values.count - 1) * 0.9)]
    }
}

/// Plus long intervalle entre deux réveils d'une tâche du fil principal qui dort 1 ms.
@MainActor
private final class MainStallTicker {
    private var task: Task<Void, Never>?
    private var longest: Double = 0
    private var busy: Double = 0
    /// Temps occupé du fil principal : somme des retards au-delà de la milliseconde attendue.
    var busyMs: Double { busy }

    func start() {
        task = Task { @MainActor [weak self] in
            var last = DispatchTime.now().uptimeNanoseconds
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000)
                let now = DispatchTime.now().uptimeNanoseconds
                if let self {
                    let gap = Double(now - last) / 1e6
                    self.longest = max(self.longest, gap)
                    self.busy += max(0, gap - 1.2)
                }
                last = now
            }
        }
    }

    func stop() -> Double {
        task?.cancel()
        task = nil
        return longest
    }
}

private struct StarMeasureGrantsAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant {
        let path = PathNormalization.canonicalPath(of: url)
        return BookmarkGrant(
            bookmark: Data("lecture:".utf8) + Data(path.utf8), volumeUUID: nil,
            canonicalPath: path, name: url.lastPathComponent
        )
    }

    func makeInitialWriteGrant(for url: URL) throws -> BookmarkGrant {
        try OpenFolderAccess().makeWriteGrant(for: url)
    }

    func makeWriteGrant(for url: URL) throws -> BookmarkGrant {
        try makeInitialWriteGrant(for: url)
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }

    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        OpenFolderAccess().openWrite(library)
    }
}
