import CullingCore
import CullingTestSupport
@testable import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class PickWriteModelTests: XCTestCase {
    func testADecisionWritesOnlyThePickLabelAndUndoRestoresIt() async throws {
        _ = NSApplication.shared
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-pick-model-\(UUID().uuidString)")
        let preferencesName = "culling-pick-model-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-pick-model-lib")
        let backups = try TemporaryLibrary(prefix: "culling-pick-model-bak")
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        let rated = try KeywordFixtures.jpeg(xmp: XMPFields(
            dcSubject: ["Architecture"], extra: "<xmp:Rating>4</xmp:Rating>"
        ))
        try KeywordFixtures.write(rated, to: "a.jpg", in: library)
        try KeywordFixtures.write(rated, to: "b.jpg", in: library)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 2 || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(model.photos.count, 2)
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setDecisionsWriteEnabled(true, forLibrary: listed.id)
        while model.selectedLibrary?.writeBookmark == nil || model.selectedLibrary?.decisionsWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotEqual(model.selectedLibrary?.notesWriteEnabled, true)
        let ids = model.photos.map(\.id)
        model.applySelection(SelectionState(order: ids, anchor: ids[0]))
        model.decide(.keep)
        try await waitUntil {
            self.label(at: library.url("a.jpg")) == .keep && self.label(at: library.url("b.jpg")) == .keep
        }
        for name in ["a.jpg", "b.jpg"] {
            let data = try Data(contentsOf: library.url(name))
            XCTAssertNotNil(data.range(of: Data("<xmp:Rating>4</xmp:Rating>".utf8)))
            XCTAssertNotNil(data.range(of: Data("Architecture".utf8)))
            XCTAssertNotNil(data.range(of: Data("<digiKam:PickLabel>3</digiKam:PickLabel>".utf8)))
            XCTAssertNil(data.range(of: Data("<xmp:Rating>3</xmp:Rating>".utf8)))
            XCTAssertEqual(PickJPEG.scan(rated), PickJPEG.scan(data))
        }
        model.groupActions.undoManager.undo()
        try await waitUntil {
            self.label(at: library.url("a.jpg")) == .none && self.label(at: library.url("b.jpg")) == .none
        }
        XCTAssertNil(model.decisionState.decisions[ids[0]])
        XCTAssertNil(model.decisionState.decisions[ids[1]])
    }

    /// Slice 076 : plusieurs décisions rapides sur une photo. Chaque geste avance l'époque et remplace le travail en
    /// attente ; le fichier finit avec la dernière décision, l'autre photo n'est pas touchée.
    func testRapidDecisionsOnOnePhotoLeaveTheLastOneInTheFile() async throws {
        _ = NSApplication.shared
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-pick-rapid-\(UUID().uuidString)")
        let preferencesName = "culling-pick-rapid-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-pick-rapid-lib")
        let backups = try TemporaryLibrary(prefix: "culling-pick-rapid-bak")
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        let image = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]))
        try KeywordFixtures.write(image, to: "a.jpg", in: library)
        try KeywordFixtures.write(image, to: "b.jpg", in: library)
        let untouched = try Data(contentsOf: library.url("b.jpg"))
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 2 || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setDecisionsWriteEnabled(true, forLibrary: listed.id)
        while model.selectedLibrary?.writeBookmark == nil || model.selectedLibrary?.decisionsWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let a = try XCTUnwrap(model.photos.first { $0.relativePath == "a.jpg" }).id
        model.applySelection(SelectionState(order: [a], anchor: a))
        model.decide(.keep)
        model.decide(.reject)
        model.decide(.maybe)
        try await waitUntil { self.label(at: library.url("a.jpg")) == .review }
        XCTAssertEqual(model.decisionState.decisions[a], .maybe)
        // La file se vide : aucun travail plus ancien ne repasse après la dernière décision.
        try await waitUntil { (try? model.catalog?.photosAwaitingPickWrite(inLibrary: listed.id))?.isEmpty == true }
        XCTAssertEqual(label(at: library.url("a.jpg")), .review)
        XCTAssertEqual(try Data(contentsOf: library.url("b.jpg")), untouched)
    }

    /// 078 : le fichier écrit n'a pas pu être observé, le catalogue garde l'ancienne taille et l'ancienne date.
    /// La décision suivante reconnaît le fichier que la file vient elle-même d'écrire et l'écrit, au lieu
    /// de le prendre pour une modification externe.
    func testNextDecisionFollowsTheFileThisQueueWroteWhenItCouldNotBeObserved() async throws {
        _ = NSApplication.shared
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-pick-own-\(UUID().uuidString)")
        let preferencesName = "culling-pick-own-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-pick-own-lib")
        let backups = try TemporaryLibrary(prefix: "culling-pick-own-bak")
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        try KeywordFixtures.write(try KeywordFixtures.jpeg(), to: "a.jpg", in: library)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setDecisionsWriteEnabled(true, forLibrary: listed.id)
        while model.selectedLibrary?.writeBookmark == nil || model.selectedLibrary?.decisionsWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        model.fileObserver = BlindFileObserver()
        let a = try XCTUnwrap(model.photos.first).id
        let before = try XCTUnwrap(model.catalog?.photo(id: a))
        model.applySelection(SelectionState(order: [a], anchor: a))
        model.decide(.keep)
        try await waitUntil { self.label(at: library.url("a.jpg")) == .keep }
        try await waitUntil { (try? model.catalog?.photosAwaitingPickWrite(inLibrary: listed.id))?.isEmpty == true }
        let stale = try XCTUnwrap(model.catalog?.photo(id: a))
        XCTAssertEqual(stale.byteSize, before.byteSize, "le catalogue n'a pas adopté le fichier écrit")
        XCTAssertEqual(stale.modifiedAt, before.modifiedAt)
        model.decide(.reject)
        try await waitUntil { self.label(at: library.url("a.jpg")) == .reject }
        try await waitUntil { (try? model.catalog?.photosAwaitingPickWrite(inLibrary: listed.id))?.isEmpty == true }
        XCTAssertNil(model.decisionState.pickNotice, "aucune modification externe annoncée")
    }

    /// Slice 092 : le fichier a été changé ailleurs avant l'écriture du geste suivant. Rien n'est écrit,
    /// la valeur du fichier devient la décision de Culling, sans avis ni écriture en attente.
    func testAFileChangedElsewhereBeforeTheWriteIsAdoptedWithoutANotice() async throws {
        _ = NSApplication.shared
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-pick-newer-\(UUID().uuidString)")
        let preferencesName = "culling-pick-newer-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-pick-newer-lib")
        let backups = try TemporaryLibrary(prefix: "culling-pick-newer-bak")
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        try KeywordFixtures.write(try KeywordFixtures.jpeg(), to: "a.jpg", in: library)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setDecisionsWriteEnabled(true, forLibrary: listed.id)
        while model.selectedLibrary?.writeBookmark == nil || model.selectedLibrary?.decisionsWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let a = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [a], anchor: a))
        model.decide(.keep)
        try await waitUntil { self.label(at: library.url("a.jpg")) == .keep }
        try await waitUntil { (try? model.catalog?.photosAwaitingPickWrite(inLibrary: listed.id))?.isEmpty == true }

        // digiKam passe la photo à « à revoir » (2). Taille différente : le fichier n'est plus celui que Culling connaît.
        let elsewhere = try KeywordFixtures.jpeg(xmp: XMPFields(
            dcSubject: ["Ailleurs"], extra: "<digiKam:PickLabel>2</digiKam:PickLabel>"
        ))
        try KeywordFixtures.write(elsewhere, to: "a.jpg", in: library)
        model.decide(.reject)
        try await waitUntil { model.decisionState.decisions[a] == .maybe }
        try await waitUntil { (try? model.catalog?.photosAwaitingPickWrite(inLibrary: listed.id))?.isEmpty == true }
        XCTAssertEqual(try Data(contentsOf: library.url("a.jpg")), elsewhere, "le fichier changé ailleurs n'est pas réécrit")
        XCTAssertEqual(try model.catalog?.pickStatus(forPhoto: a)?.relation, .synced)
        XCTAssertNil(model.decisionState.pickNotice, "aucun avis : la valeur du fichier est adoptée sans choix")
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(8)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(condition())
    }

    private func label(at url: URL) -> PickFileLabel {
        if case let .label(label) = PickLabelFile.readHeader(at: url).kind { return label }
        return .invalid
    }
}

/// Le système ne rend aucune observation du fichier écrit : le catalogue ne peut pas adopter sa nouvelle identité.
private struct BlindFileObserver: FileObserving {
    func rootIdentity(of root: URL) -> RootIdentity { SystemFileObserver().rootIdentity(of: root) }
    func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? { nil }
}
