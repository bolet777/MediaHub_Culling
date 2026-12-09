import Foundation

public enum SemanticFixturePaths {
    public static func packageRoot(fromTestFile: URL) -> URL {
        fromTestFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    public static func bundleManifestURL(fromTestFile: URL) -> URL {
        packageRoot(fromTestFile: fromTestFile)
            .appendingPathComponent("specs/041-indexation-semantique-locale-persistante/fixtures/msiglip-image-fp16-bundle-manifest.json")
    }

    public static var bundleManifestURL: URL {
        bundleManifestURL(fromTestFile: URL(fileURLWithPath: #filePath))
    }

    public static var referenceVectorsURL: URL {
        packageRoot(fromTestFile: URL(fileURLWithPath: #filePath))
            .appendingPathComponent("specs/041-indexation-semantique-locale-persistante/fixtures/msiglip-image-reference-vectors-fp16.json")
    }

    public static func tokenizerGoldenURL(fromTestFile: URL) -> URL {
        packageRoot(fromTestFile: fromTestFile)
            .appendingPathComponent("specs/042-recherche-par-contenu/fixtures/tokenizer-golden.json")
    }

    public static var tokenizerGoldenURL: URL {
        tokenizerGoldenURL(fromTestFile: URL(fileURLWithPath: #filePath))
    }

    public static var contentSearchRanks32ReferenceURL: URL {
        packageRoot(fromTestFile: URL(fileURLWithPath: #filePath))
            .appendingPathComponent("specs/042-recherche-par-contenu/fixtures/content-search-ranks-32-reference.json")
    }

    public static func stageImageBundle(linkingCompiledModelFrom compileRoot: URL) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-staged-bundle-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifestName = "msiglip-image-fp16-bundle-manifest.json"
        try FileManager.default.copyItem(at: bundleManifestURL, to: root.appendingPathComponent(manifestName))
        let stagedCompiled = root.appendingPathComponent("image-fp16.mlmodelc")
        let target = compileRoot.appendingPathComponent("image-fp16.mlmodelc")
        // Copie locale (pas de symlink) : le manifeste exige des artefacts confinés sous `root`.
        try FileManager.default.copyItem(at: target, to: stagedCompiled)
        return root
    }
}