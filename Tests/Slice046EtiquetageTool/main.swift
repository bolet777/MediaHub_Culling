import CullingTestSupport
import Foundation

@main
enum Slice046EtiquetageTool {
    static func main() async {
        do {
            try await run()
        } catch {
            fputs("Slice046EtiquetageTool: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func run() async throws {
        let options = try parseArguments()
        let result = try await Slice046EtiquetageRunner.run(
            libraryRoot: options.libraryRoot,
            packageRoot: options.packageRoot,
            queriesFile: options.queriesFile,
            outputDirectory: options.outputDirectory
        )
        print("Planche : \(result.pageURL.path)")
        print("E/T=\(result.eligible)/\(result.entriesInView)")
    }

    private struct CLIOptions {
        var libraryRoot: URL
        var packageRoot: URL
        var queriesFile: URL?
        var outputDirectory: URL
    }

    private static func parseArguments() throws -> CLIOptions {
        var library: String?
        var package: String?
        var queries: String?
        var output: String?
        var args = Array(CommandLine.arguments.dropFirst())
        while let head = args.first {
            args.removeFirst()
            switch head {
            case "--library":
                library = args.isEmpty ? nil : args.removeFirst()
            case "--model", "--package":
                package = args.isEmpty ? nil : args.removeFirst()
            case "--queries":
                queries = args.isEmpty ? nil : args.removeFirst()
            case "--output":
                output = args.isEmpty ? nil : args.removeFirst()
            case "-h", "--help":
                printUsage()
                exit(0)
            default:
                fputs("argument inconnu : \(head)\n", stderr)
                printUsage()
                exit(2)
            }
        }
        guard let libraryRaw = library else {
            fputs("--library requis\n", stderr)
            printUsage()
            exit(2)
        }
        let libraryRoot = URL(fileURLWithPath: libraryRaw, isDirectory: true)
        guard FileManager.default.isReadableFile(atPath: libraryRoot.path) else {
            throw NSError(domain: "Slice046", code: 1, userInfo: [NSLocalizedDescriptionKey: "bibliothèque illisible"])
        }
        let packageRoot: URL
        if let package {
            packageRoot = URL(fileURLWithPath: package, isDirectory: true)
        } else if let env = Slice046EtiquetageRunner.defaultPackageRoot() {
            packageRoot = env
        } else {
            throw NSError(
                domain: "Slice046", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "paquet modèle introuvable (--model ou MEDIAHUB_SEMANTIC_MODEL_ROOT)"]
            )
        }
        let outDir = output.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Slice046EtiquetageRunner.defaultOutputDirectory()
        return CLIOptions(
            libraryRoot: libraryRoot,
            packageRoot: packageRoot,
            queriesFile: queries.map { URL(fileURLWithPath: $0) },
            outputDirectory: outDir
        )
    }

    private static func printUsage() {
        print(
            """
            Usage:
              swift run Slice046EtiquetageTool --library <racine> [--model <paquet-v2>] \\
                [--queries <fichier.txt>] [--output <dossier>]

            Défaut sortie : .build/slice046-etiquetage/index.html
            Variables : MEDIAHUB_SEMANTIC_MODEL_ROOT, MEDIAHUB_CULLING_CATALOG_DIRECTORY
            """
        )
    }
}