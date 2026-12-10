import CullingMedia
import Foundation

enum ToolCommand: String {
    case verify
    case writeMarker = "write-marker"
    case digest
}

func printUsage() {
    let text = """
    usage:
      SemanticPackageTool verify <paquet-root>
      SemanticPackageTool write-marker <paquet-root> <app-build-reference>
      SemanticPackageTool digest <paquet-root>
    """
    fputs(text, stderr)
}

let args = Array(CommandLine.arguments.dropFirst())
guard let commandRaw = args.first, let command = ToolCommand(rawValue: commandRaw) else {
    printUsage()
    exit(2)
}

do {
    switch command {
    case .verify:
        guard args.count == 2 else { throw NSError(domain: "args", code: 1) }
        let root = URL(fileURLWithPath: args[1], isDirectory: true)
        _ = try SemanticPackageIntegrity.verifyManifestFingerprints(at: root)
        print("ok")
    case .writeMarker:
        guard args.count == 3 else { throw NSError(domain: "args", code: 1) }
        let root = URL(fileURLWithPath: args[1], isDirectory: true)
        let marker = try SemanticPackageIntegrity.makeIntegrityMarker(
            at: root,
            appBuildReference: args[2]
        )
        try SemanticPackageIntegrity.writeIntegrityMarker(marker, to: root)
        print(marker.artifactManifestDigest)
    case .digest:
        guard args.count == 2 else { throw NSError(domain: "args", code: 1) }
        let root = URL(fileURLWithPath: args[1], isDirectory: true)
        let verified = try SemanticPackageIntegrity.verifyManifestFingerprints(at: root)
        print(verified.artifactManifestDigest)
    }
} catch {
    fputs("SemanticPackageTool: \(error)\n", stderr)
    exit(1)
}