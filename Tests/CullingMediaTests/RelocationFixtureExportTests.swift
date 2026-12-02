import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Fabrique ou modifie, **à la demande seulement**, le dossier de démonstration de la slice 008. Sans variable
/// d'environnement, ces tests sont sautés et n'écrivent rien. Ils ne sont lancés que par
/// `Scripts/demo-library.sh --relocation` et `--relocation-move`, qui ont fait leurs propres vérifications avant.
///
///     CULLING_EXPORT_RELOCATION=/tmp/culling-demo-relocation swift test --filter RelocationFixtureExportTests
///     CULLING_RELOCATION_MOVE=/tmp/culling-demo-relocation CULLING_RELOCATION_STEP=rangement swift test --filter RelocationFixtureExportTests
///
/// Tout est synthétique : aucune photo réelle n'est copiée ni lue.
final class RelocationFixtureExportTests: XCTestCase {
    func testExportRelocationFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_RELOCATION"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_RELOCATION n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        try RelocationLibraryFixtures.populate(library)
        try KeywordFixtures.writeDemoMarker(in: library)
        print("Fixtures écrites dans \(library.root.path) (\(RelocationLibraryFixtures.photoCount) photos)")
    }

    func testMoveRelocationFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_RELOCATION_MOVE"], !path.isEmpty else {
            throw XCTSkip("CULLING_RELOCATION_MOVE n'est pas défini : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        switch ProcessInfo.processInfo.environment["CULLING_RELOCATION_STEP"] {
        case "rangement":
            try RelocationLibraryFixtures.tidy(library)
            print("Fixtures modifiées dans \(library.root.path) :")
            RelocationLibraryFixtures.tidyChanges.forEach { print(" - \($0)") }
        case "remplacement":
            try RelocationLibraryFixtures.replace(library)
            print("Fixtures modifiées dans \(library.root.path) :")
            RelocationLibraryFixtures.replaceChanges.forEach { print(" - \($0)") }
        case "copie":
            try RelocationLibraryFixtures.copy(library)
            print("Fixtures modifiées dans \(library.root.path) :")
            RelocationLibraryFixtures.copyChanges.forEach { print(" - \($0)") }
        case "retouche":
            try RelocationLibraryFixtures.retouch(library)
            print("Fixtures modifiées dans \(library.root.path) :")
            RelocationLibraryFixtures.retouchChanges.forEach { print(" - \($0)") }
        default:
            XCTFail("CULLING_RELOCATION_STEP doit valoir « rangement », « remplacement », « copie » ou « retouche ».")
        }
    }

    /// Démonstration racontée, **sans fenêtre** : catalogue et dossier temporaires, vraie découverte. Sautée sans
    /// `CULLING_RELOCATION_STORY`. Affiche ce que le catalogue contient avant et après chaque étape.
    func testTellTheRelocationStoryWhenAskedTo() async throws {
        guard ProcessInfo.processInfo.environment["CULLING_RELOCATION_STORY"] != nil else {
            throw XCTSkip("CULLING_RELOCATION_STORY n'est pas défini : rien n'est affiché.")
        }
        let folder = try TemporaryLibrary(prefix: "culling-relocation-story")
        let store = try TestCatalog()
        defer { folder.remove(); store.remove() }
        try RelocationLibraryFixtures.populate(folder)
        try KeywordFixtures.writeDemoMarker(in: folder)
        let library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
        let catalog = store.catalog
        func discover(_ label: String) async throws {
            let report = await LibraryDiscovery(catalog: catalog).runReporting(library: library, root: folder.root) { _ in }
            print("— \(label) : \(report.outcome) · \(report.relocation)")
        }
        func show(_ paths: [String]) throws {
            let photos = try catalog.photos(inLibrary: library.id)
            let decisions = try catalog.decisions(inLibrary: library.id)
            for path in paths {
                let photo = photos.first { $0.relativePath == path }
                let decision = photo.flatMap { decisions[$0.id] }.map { "\($0)" } ?? "sans décision"
                print("    \(path) → photo \(photo.map { "\($0.id)" } ?? "absente") · \(decision)")
            }
        }
        try await discover("1. première découverte (référence des fichiers)")
        let all = try catalog.photos(inLibrary: library.id)
        func photo(_ path: String) throws -> Photo { try XCTUnwrap(all.first { $0.relativePath == path }) }
        try catalog.setDecision(.keep, forPhoto: photo(RelocationLibraryFixtures.renamedFrom).id)
        try catalog.setDecision(.keep, forPhoto: photo(RelocationLibraryFixtures.swapA).id)
        try catalog.setDecision(.reject, forPhoto: photo(RelocationLibraryFixtures.swapB).id)
        try catalog.setDecision(.maybe, forPhoto: photo(RelocationLibraryFixtures.movedFrom).id)
        try catalog.setDecision(.reject, forPhoto: photo(RelocationLibraryFixtures.replaced).id)
        print("— 2. décisions posées")
        try show([RelocationLibraryFixtures.renamedFrom, RelocationLibraryFixtures.swapA, RelocationLibraryFixtures.swapB, RelocationLibraryFixtures.movedFrom, RelocationLibraryFixtures.replaced])
        try RelocationLibraryFixtures.tidy(folder)
        try RelocationLibraryFixtures.replace(folder)
        try await discover("3. après « rangement » et « remplacement », découverte complète")
        try show([RelocationLibraryFixtures.renamedTo, RelocationLibraryFixtures.swapA, RelocationLibraryFixtures.swapB, RelocationLibraryFixtures.movedTo, RelocationLibraryFixtures.replaced])
        let overview = try catalog.relocationOverview(inLibrary: library.id)
        print("— 4. Rapprochements : \(overview.entries.count) retrouvée(s), \(overview.setAside.count) mise(s) à part")
        for entry in overview.entries { print("    \(entry.fromPath) → \(entry.toPath)") }
        for aside in overview.setAside { print("    à part : \(aside.path) (\(aside.cause)), décision conservée : \(aside.hasDecision)") }
        if let first = overview.entries.first {
            print("— 5. Défaire le rapprochement de \(first.fromPath) → \(try catalog.undoRelocation(id: first.id))")
            let second = try XCTUnwrap(try catalog.relocationOverview(inLibrary: library.id).entries.first { $0.state == .applied })
            try catalog.setDecision(.reject, forPhoto: second.photoID, at: Date().addingTimeInterval(5))
            print("    puis, la décision de \(second.toPath) ayant été changée depuis, défaire \(second.fromPath) → \(try catalog.undoRelocation(id: second.id))")
        }
    }
}
