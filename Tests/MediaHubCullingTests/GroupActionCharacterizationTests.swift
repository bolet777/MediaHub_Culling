import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, W6 : comportements du résultat d'une action groupée et de son annulation gardés pendant
/// l'extraction de leur type.
@MainActor
final class GroupActionCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = host.model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testAGroupDecisionIsUndoneByTheManagerAndTheBannerCloses() async throws {
        let model = host.model!
        let paths = ["vrac/e.jpg", "vrac/f.jpg", "vrac/g.jpg"]
        let ids = try paths.map { try host.id($0) }
        var hooked = 0
        model.groupActions.beforeGroupWrite = { hooked += 1 }
        try host.select(paths)
        let decided = changes { model.decide(.keep) }
        await host.waitUntil { ids.allSatisfy { model.decisionState.decisions[$0] == .keep } }
        XCTAssertEqual(hooked, 1, "le point d'accroche précède l'écriture, une fois")
        XCTAssertEqual(model.groupActions.groupResult?.undoAvailable, true)
        XCTAssertFalse(model.groupActions.groupResult?.text.isEmpty ?? true)
        XCTAssertTrue(model.groupActions.undoManager.canUndo)

        let undone = changes { model.groupActions.undoManager.undo() }
        await host.waitUntil { ids.allSatisfy { model.decisionState.decisions[$0] == nil } }
        XCTAssertEqual(model.groupActions.groupResult?.undoAvailable, false, "le message dit la restauration")
        XCTAssertFalse(model.groupActions.undoManager.canUndo)

        let dismissed = changes { model.dismissGroupResult() }
        XCTAssertNil(model.groupActions.groupResult)
        XCTAssertEqual([decided, undone, dismissed], [7, 5, 2])
    }

    func testASingleDecisionAfterTheGroupExpiresItsUndo() async throws {
        let model = host.model!
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select(paths)
        model.decide(.reject)
        await host.waitUntil { ids.allSatisfy { model.decisionState.decisions[$0] == .reject } }
        let text = try XCTUnwrap(model.groupActions.groupResult?.text)

        try host.select(["2024/04/d.jpg"])
        let single = changes { model.decide(.maybe) }
        XCTAssertEqual(model.groupActions.groupResult, GroupResult(text: text, undoAvailable: false), "le message reste, sans annulation")
        XCTAssertFalse(model.groupActions.undoManager.canUndo)
        model.performGroupUndo()
        XCTAssertEqual(model.decisionState.decisions[ids[0]], .reject, "rien n'est restauré")
        XCTAssertEqual([single], [5])
    }

    func testAGroupRatingIsUndoneAndAnEmptyGroupLeavesNoUndo() async throws {
        let model = host.model!
        let paths = ["2024/03/b.jpg", "2024/03/c.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select(paths)
        let rated = changes { model.rate(PhotoRating(3)) }
        await host.waitUntil { ids.allSatisfy { model.notes.ratings[$0]?.value == 3 } }
        XCTAssertEqual(model.groupActions.groupResult?.undoAvailable, true)
        XCTAssertTrue(model.groupActions.undoManager.canUndo)

        model.groupActions.undoManager.undo()
        await host.waitUntil { ids.allSatisfy { model.notes.ratings[$0] == nil } }
        XCTAssertEqual(model.groupActions.groupResult?.undoAvailable, false)

        let cleared = changes { model.decide(.clear) }
        XCTAssertEqual(model.groupActions.groupResult?.undoAvailable, false, "rien n'a changé : pas d'annulation")
        XCTAssertFalse(model.groupActions.undoManager.canUndo)
        XCTAssertEqual([rated, cleared], [6, 5])
    }

    func testAWriteFailureIsAppendedToTheGroupMessageAndKeepsItsUndo() async throws {
        let box = try BalanceBox()
        defer { box.close() }
        let locked = box.library.url("verrou.jpg")
        try KeywordFixtures.jpeg(shade: 0.3).write(to: locked)
        try KeywordFixtures.jpeg(shade: 0.6).write(to: box.library.url("libre.jpg"))
        try await box.open()
        let model = box.model
        let lockedID = try XCTUnwrap(model.photos.first { $0.relativePath == "verrou.jpg" }).id
        let freeID = try XCTUnwrap(model.photos.first { $0.relativePath == "libre.jpg" }).id
        XCTAssertTrue(locked.path.hasPrefix(box.library.root.path), "fichier de la bibliothèque de test")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked.path) }
        model.applySelection(SelectionState(order: [lockedID, freeID], anchor: lockedID))
        model.rate(PhotoRating(3))
        let gesture = RatingText.groupResult(stars: PhotoRating(3), total: 2, changed: 2, already: 0, missing: 0)
        let deadline = Date().addingTimeInterval(8)
        while model.notes.fileWrites[lockedID]?.kind != .failed || model.notes.fileWrites[freeID]?.kind != .verified
            || model.noteWriting.fileWriteInFlight, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        let result = try XCTUnwrap(model.groupActions.groupResult)
        XCTAssertTrue(result.text.hasPrefix(gesture + " "), "le bilan suit le message du geste : \(result.text)")
        XCTAssertTrue(result.text.contains("verrou.jpg"), result.text)
        XCTAssertFalse(result.text.contains("libre.jpg"), result.text)
        XCTAssertTrue(result.undoAvailable, "le bilan garde l'annulation du geste")
        XCTAssertTrue(result.retryFileWrite, "un fichier verrouillé se relance")
    }
}

/// Bibliothèque et catalogue temporaires, notes accordées : écritures réelles dans des copies jetables.
@MainActor
private final class BalanceBox {
    let model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let support: URL
    let preferencesName: String

    init() throws {
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-balance-\(UUID().uuidString)")
        preferencesName = "culling-balance-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-balance-lib")
        backups = try TemporaryLibrary(prefix: "culling-balance-bak")
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
    }

    func open() async throws {
        await model.start()?.value
        await model.add(folder: library.root)
        var deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setNotesWriteEnabled(true, forLibrary: listed.id)
        deadline = Date().addingTimeInterval(8)
        while model.selectedLibrary?.writeBookmark == nil
            || model.selectedLibrary?.notesWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(model.selectedLibrary?.notesWriteEnabled, true)
    }

    func close() {
        model.shutDown()
        library.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }
}
