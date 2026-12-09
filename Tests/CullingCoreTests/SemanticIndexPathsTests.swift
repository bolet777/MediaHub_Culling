import CullingCore
import XCTest

final class SemanticIndexPathsTests: XCTestCase {
    func testCoordinationPathKeyStableBeforeAndAfterSemanticIndexDirectory() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("path-key-\(UUID().uuidString)", isDirectory: true)
        let instance = UUID()
        let databaseURL = SemanticIndexPaths.databaseURL(catalogInstanceID: instance, in: root)
        let keyBeforeAnyMKDir = SemanticIndexPaths.coordinationPathKey(for: databaseURL)

        let indexDir = SemanticIndexPaths.indexDirectory(beneath: root)
        try FileManager.default.createDirectory(at: indexDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let keyAfterSemanticIndexDir = SemanticIndexPaths.coordinationPathKey(for: databaseURL)
        XCTAssertEqual(keyBeforeAnyMKDir, keyAfterSemanticIndexDir)

        try Data("sqlite".utf8).write(to: databaseURL)
        let keyAfterFile = SemanticIndexPaths.coordinationPathKey(for: databaseURL)
        XCTAssertEqual(keyBeforeAnyMKDir, keyAfterFile)
    }

    func testCoordinationPathKeyStableAcrossMultipleNestedMissingDirectories() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("path-key-nested-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let leaf = root
            .appendingPathComponent("a", isDirectory: true)
            .appendingPathComponent("b", isDirectory: true)
            .appendingPathComponent("c", isDirectory: true)
        let databaseURL = leaf.appendingPathComponent("semantic-\(UUID().uuidString).sqlite")
        let stable = SemanticIndexPaths.coordinationPathKey(for: databaseURL)

        try FileManager.default.createDirectory(
            at: leaf.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        XCTAssertEqual(SemanticIndexPaths.coordinationPathKey(for: databaseURL), stable)

        try FileManager.default.createDirectory(at: leaf, withIntermediateDirectories: true)
        XCTAssertEqual(SemanticIndexPaths.coordinationPathKey(for: databaseURL), stable)

        try Data("x".utf8).write(to: databaseURL)
        XCTAssertEqual(SemanticIndexPaths.coordinationPathKey(for: databaseURL), stable)
    }

    func testCoordinationPathKeyNormalizesVarPrivateVarOnExistingAncestor() throws {
        let name = "semantic-path-key-\(UUID().uuidString)"
        let privatePath = "/private/var/tmp/\(name)"
        try FileManager.default.createDirectory(atPath: privatePath, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: privatePath) }

        let viaVar = URL(fileURLWithPath: "/var/tmp/\(name)")
        let viaPrivate = URL(fileURLWithPath: privatePath)
        XCTAssertEqual(
            viaVar.resolvingSymlinksInPath().path,
            viaPrivate.resolvingSymlinksInPath().path
        )

        let instance = UUID()
        let dbViaVar = SemanticIndexPaths.databaseURL(catalogInstanceID: instance, in: viaVar)
        let dbViaPrivate = SemanticIndexPaths.databaseURL(catalogInstanceID: instance, in: viaPrivate)
        XCTAssertEqual(
            SemanticIndexPaths.coordinationPathKey(for: dbViaVar),
            SemanticIndexPaths.coordinationPathKey(for: dbViaPrivate)
        )
    }

    func testCoordinationPathKeyMatchesAcrossDirectorySymlink() throws {
        let realRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("path-key-real-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: realRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: realRoot) }

        let aliasRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("path-key-alias-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: aliasRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: aliasRoot) }

        let realIndex = SemanticIndexPaths.indexDirectory(beneath: realRoot)
        try FileManager.default.createDirectory(at: realIndex, withIntermediateDirectories: true)
        let aliasIndex = aliasRoot.appendingPathComponent(SemanticIndexPaths.subdirectoryName, isDirectory: true)
        try FileManager.default.createSymbolicLink(at: aliasIndex, withDestinationURL: realIndex)

        let instance = UUID()
        let realDB = SemanticIndexPaths.databaseURL(catalogInstanceID: instance, in: realRoot)
        let aliasDB = SemanticIndexPaths.databaseURL(catalogInstanceID: instance, in: aliasRoot)
        XCTAssertEqual(
            SemanticIndexPaths.coordinationPathKey(for: realDB),
            SemanticIndexPaths.coordinationPathKey(for: aliasDB)
        )
    }
}