import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Bibliothèque temporaire de huit photos (périodes et vrac) et une seconde bibliothèque de deux photos.
/// Indexeur de mots-clés au repos : les tests de sélection n'attendent pas une lecture.
@MainActor
final class SelectionTestHost {
    let support: URL
    let library: TemporaryLibrary
    let other: TemporaryLibrary
    let preferencesName: String
    private(set) var model: AppModel!
    private var opened = false

    var databaseURL: URL {
        support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
    }

    static let paths = [
        "2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg", "2024/04/d.jpg",
        "vrac/e.jpg", "vrac/f.jpg", "vrac/g.jpg", "vrac/h.jpg",
    ]

    init() throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-selection-\(UUID().uuidString)")
        preferencesName = "culling-test-selection-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-selection-lib")
        other = try TemporaryLibrary(prefix: "culling-selection-other")
        for (index, path) in Self.paths.enumerated() {
            try library.addImage(path, shade: 0.15 + Double(index) * 0.08)
        }
        try other.addImage("z1.jpg", shade: 0.2)
        try other.addImage("z2.jpg", shade: 0.4)
    }

    func open() async {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == Self.paths.count && self.model.libraryRun.activeRun == nil }
        opened = true
    }

    /// Ferme le modèle et en ouvre un autre sur le même catalogue temporaire.
    func reopen() async {
        model.shutDown()
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
    }

    func close() {
        if opened { model.shutDown() }
        library.remove()
        other.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition(), "condition non atteinte")
    }

    func photo(_ path: String) throws -> Photo {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path)
    }

    func id(_ path: String) throws -> Int64 { try photo(path).id }

    /// Sélection dans l'ordre donné. La principale est la dernière.
    func select(_ paths: [String]) throws {
        let ids = try paths.map { try id($0) }
        model.applySelection(SelectionState(order: ids, anchor: ids.first))
    }

    func decisions() throws -> [[String]] { try SelectionFixtures.decisionDump(at: databaseURL) }
    func members() throws -> [[String]] { try SelectionFixtures.memberDump(at: databaseURL) }
}
