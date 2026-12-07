import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Bibliothèque temporaire pour les couples. Les fichiers sont ajoutés avant `open`.
@MainActor
final class CapturePairTestHost {
    let support: URL
    let library: TemporaryLibrary
    let other: TemporaryLibrary
    let backups: TemporaryLibrary
    let preferencesName: String
    private(set) var model: AppModel!
    var grantWrite = false
    private var opened = false

    init() throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-pair-\(UUID().uuidString)")
        preferencesName = "culling-pair-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-pair-lib")
        other = try TemporaryLibrary(prefix: "culling-pair-other")
        backups = try TemporaryLibrary(prefix: "culling-pair-bak")
    }

    func open(photos: Int, displayed: Int? = nil) async {
        model = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil {
            self.model.photos.count == photos && self.model.activeRun == nil
                && (displayed == nil || self.model.displayedPhotos.count == displayed!)
        }
        opened = true
    }

    func reopen(photos: Int) async {
        model.shutDown()
        model = makeModel()
        await model.start()?.value
        await waitUntil { self.model.photos.count == photos && self.model.activeRun == nil }
    }

    func close() {
        if opened { model.shutDown() }
        library.remove()
        other.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition(), "condition non atteinte — aperçu « \(model.memberWriteReport ?? "") »")
    }

    func id(_ path: String) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    private func makeModel() -> AppModel {
        AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { [weak self] in
                guard let self, self.grantWrite else { return nil }
                return self.library.root
            },
            chooseNotesActivation: { _ in true },
            chooseDecisionsActivation: { _ in true },
            chooseKeywordsActivation: { _ in true },
            fileWriteBackups: backups.root
        )
    }
}
