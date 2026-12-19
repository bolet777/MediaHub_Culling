import CoreGraphics
import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import ImageIO
@testable import MediaHubCulling
import XCTest

/// Slice 073 : **mesure**, jamais assertion de durée. Durée d'une écriture de note vue par l'application :
/// du clic sur une étoile à l'écriture vérifiée, sur un JPEG de 24 Mpx (6 000 × 4 000) fabriqué.
/// `MEDIAHUB_MEASURE_NOTE_JPEG=/chemin/photo.jpg` mesure sur une **copie** de cette photo, faite dans un
/// dossier temporaire ; l'original n'est jamais ouvert en écriture.
/// Seul `CULLING_MEASURE_TESTS=1` l'exécute : la passe complète ne s'allonge pas.
@MainActor
final class NoteWriteMeasureTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        guard ProcessInfo.processInfo.environment["CULLING_MEASURE_TESTS"] == "1" else {
            throw XCTSkip("CULLING_MEASURE_TESTS=1 pour exécuter cette mesure.")
        }
    }

    func testDurationFromStarClickToVerifiedWrite() async throws {
        let library = try TemporaryLibrary(prefix: "culling-073-measure-lib")
        let backups = try TemporaryLibrary(prefix: "culling-073-measure-bak")
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-073-measure-\(UUID().uuidString)")
        let preferences = "culling-073-measure-\(UUID().uuidString)"
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        let jpeg = library.url("measure.jpg")
        let source: String
        if let path = ProcessInfo.processInfo.environment["MEDIAHUB_MEASURE_NOTE_JPEG"] {
            try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: jpeg)
            source = "copie de \(URL(fileURLWithPath: path).lastPathComponent)"
        } else {
            try Self.noisyJPEG(width: 6_000, height: 4_000).write(to: jpeg)
            source = "JPEG fabriqué 6000×4000"
        }
        let bytes = (try FileManager.default.attributesOfItem(atPath: jpeg.path)[.size] as? NSNumber)?.intValue ?? 0

        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: MeasureGrantsAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(30)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.performNotesWriteMenu()
        XCTAssertEqual(model.selectedLibrary?.notesWriteEnabled, true)

        var durations: [Double] = []
        for (index, stars) in [3, 4, 2, 5, 1, 3, 4].enumerated() {
            let start = DispatchTime.now().uptimeNanoseconds
            model.rate(PhotoRating(stars))
            let end = Date().addingTimeInterval(60)
            while Date() < end {
                if model.noteWriting.fileWriteInFlight == false, model.notes.fileWrites[id]?.kind == .verified,
                   model.notes.fileWrites[id]?.stars == stars { break }
                try? await Task.sleep(nanoseconds: 1_000_000)
            }
            let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            XCTAssertEqual(model.notes.fileWrites[id]?.kind, .verified, "écriture \(index + 1)")
            XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(stars))
            if index > 0 { durations.append(seconds) }
        }
        let sorted = durations.sorted()
        let median = sorted[sorted.count / 2]
        let line = String(
            format: "[073-measure] %@, %d octets : médiane %.0f ms, min %.0f ms, max %.0f ms (%d écritures, la première écartée)",
            source, bytes, median * 1_000, sorted.first! * 1_000, sorted.last! * 1_000, durations.count
        )
        print(line)
        let kept = (try? FileManager.default.contentsOfDirectory(atPath: backups.root.path)) ?? []
        print("[073-measure] sauvegardes restantes : \(kept.count)")
    }

    /// Bruit pseudo-aléatoire : un JPEG proche, en taille, de celui d'un appareil.
    static func noisyJPEG(width: Int, height: Int) throws -> Data {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        for index in stride(from: 0, to: pixels.count, by: 4) {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let value = UInt8(truncatingIfNeeded: state >> 33)
            pixels[index] = value
            pixels[index + 1] = value &+ UInt8(truncatingIfNeeded: index / width)
            pixels[index + 2] = UInt8(truncatingIfNeeded: state >> 41)
            pixels[index + 3] = 255
        }
        let image = try pixels.withUnsafeMutableBytes { raw -> CGImage in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ), let image = context.makeImage() else { throw CocoaError(.featureUnsupported) }
            return image
        }
        return try ViewerFixtures.jpegData(image)
    }
}

private struct MeasureGrantsAccess: FolderAccessing {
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
