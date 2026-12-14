import XCTest

/// Copie du catalogue via `embed-localization-bundle.sh` (profil fast, sans run-app.sh).
final class EmbedLocalizationBundleScriptTests: XCTestCase {
    private static var cachedDebugBin: URL?

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func debugProductsBin() throws -> URL {
        if let cached = Self.cachedDebugBin { return cached }
        let root = repositoryRoot()
        if let url = try existingProductsBin(root: root, configuration: "debug") {
            Self.cachedDebugBin = url
            return url
        }
        throw XCTSkip("bundle Debug absent ; lancer swift build --product MediaHubCulling")
    }

    private func existingProductsBin(root: URL, configuration: String) throws -> URL? {
        let swiftPM = root.appendingPathComponent(".build/out/Products/\(configuration.capitalized)")
        let bundle = swiftPM.appendingPathComponent("MediaHubCulling_MediaHubCulling.bundle")
        if FileManager.default.fileExists(atPath: bundle.path) { return swiftPM }
        let legacy = root.appendingPathComponent(".build/\(configuration)")
        let legacyBundle = legacy.appendingPathComponent("MediaHubCulling_MediaHubCulling.bundle")
        if FileManager.default.fileExists(atPath: legacyBundle.path) { return legacy }
        return nil
    }

    func testEmbedCopiesResourceBundleIntoStagedApp() throws {
        let root = repositoryRoot()
        let embed = root.appendingPathComponent("Scripts/embed-localization-bundle.sh")
        guard FileManager.default.isExecutableFile(atPath: embed.path) else {
            throw XCTSkip("embed-localization-bundle.sh absent")
        }

        let bin = try debugProductsBin()
        let sourceBundle = bin.appendingPathComponent("MediaHubCulling_MediaHubCulling.bundle")
        guard FileManager.default.fileExists(atPath: sourceBundle.path) else {
            XCTFail("bundle SwiftPM absent dans \(bin.path)")
            return
        }

        let stage = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-embed-\(UUID().uuidString)")
        let app = stage.appendingPathComponent("MediaHubCulling.app")
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true
        )

        let process = Process()
        process.executableURL = embed
        process.arguments = [app.path]
        process.currentDirectoryURL = root
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CULLING_BUILD_BIN": bin.path,
        ]) { _, new in new }
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)

        let dest = app.appendingPathComponent("Contents/Resources/MediaHubCulling_MediaHubCulling.bundle")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dest.path))
        try assertInfoPlistStringsEmbedded(in: app)

        try? FileManager.default.removeItem(at: stage)
    }

    func testReleaseProductsBundleCanBeEmbeddedWhenBuilt() throws {
        let root = repositoryRoot()
        guard let releaseBin = try existingProductsBin(root: root, configuration: "release") else {
            throw XCTSkip("bundle Release absent ; lancer swift build -c release --product MediaHubCulling")
        }
        let sourceBundle = releaseBin.appendingPathComponent("MediaHubCulling_MediaHubCulling.bundle")

        let embed = root.appendingPathComponent("Scripts/embed-localization-bundle.sh")
        let stage = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-embed-release-\(UUID().uuidString)")
        let app = stage.appendingPathComponent("MediaHubCulling.app")
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true
        )

        let process = Process()
        process.executableURL = embed
        process.arguments = [app.path]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CULLING_BUILD_BIN": releaseBin.path,
        ]) { _, new in new }
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: app.appendingPathComponent("Contents/Resources/MediaHubCulling_MediaHubCulling.bundle").path
            )
        )
        try assertInfoPlistStringsEmbedded(in: app)
        try? FileManager.default.removeItem(at: stage)
    }

    private func assertInfoPlistStringsEmbedded(in app: URL) throws {
        let resources = app.appendingPathComponent("Contents/Resources")
        var parsed: [String: [String: String]] = [:]
        for lang in ["fr", "en"] {
            let file = resources.appendingPathComponent("\(lang).lproj/InfoPlist.strings")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), lang)
            parsed[lang] = try infoPlistPairs(at: file)
        }
        let french = try XCTUnwrap(parsed["fr"])
        let english = try XCTUnwrap(parsed["en"])
        XCTAssertEqual(Set(french.keys), Set(english.keys))
        XCTAssertEqual(french["CFBundleDisplayName"], "MediaHub Culling")
        XCTAssertEqual(english["CFBundleDisplayName"], "MediaHub Culling")
        for key in french.keys where key.contains("UsageDescription") {
            let fr = try XCTUnwrap(french[key])
            let en = try XCTUnwrap(english[key])
            XCTAssertFalse(fr.isEmpty, key)
            XCTAssertFalse(en.isEmpty, key)
        }
    }

    private func infoPlistPairs(at file: URL) throws -> [String: String] {
        let text = try String(contentsOf: file, encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: #""([^"]+)"\s*=\s*"([^"]*)"\s*;"#)
        var pairs: [String: String] = [:]
        let range = NSRange(text.startIndex..., in: text)
        pattern.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match,
                  let keyRange = Range(match.range(at: 1), in: text),
                  let valueRange = Range(match.range(at: 2), in: text) else { return }
            pairs[String(text[keyRange])] = String(text[valueRange])
        }
        return pairs
    }
}