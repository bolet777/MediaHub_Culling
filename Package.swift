// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MediaHubCulling",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MediaHubCulling", targets: ["MediaHubCulling"]),
    ],
    dependencies: [
        // Catalogue SQLite privé (research.md, section 1). Licence MIT.
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        // Repli T009 (slice 042) : tokenizer hors ligne seulement, épinglé.
        .package(url: "https://github.com/huggingface/swift-transformers", exact: "1.4.0"),
    ],
    targets: [
        // Modèle, catalogue, accès aux dossiers choisis.
        .target(
            name: "CullingCore",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")]
        ),
        // Shim C : cblas_sgemv pour ExactScan (SwiftPM ne mélange pas Swift et C dans une cible).
        .target(
            name: "CullingMediaBlas",
            path: "Sources/CullingMediaBlas",
            publicHeadersPath: "include",
            linkerSettings: [.linkedFramework("Accelerate")]
        ),
        // Découverte, vignettes, aperçus. Aucune dépendance au-delà de ImageIO.
        .target(
            name: "CullingMedia",
            dependencies: [
                "CullingCore",
                "CullingMediaBlas",
                .product(name: "Tokenizers", package: "swift-transformers"),
                .product(name: "Hub", package: "swift-transformers"),
            ],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        // Application : SwiftUI pour la structure, AppKit pour la grille.
        .executableTarget(
            name: "MediaHubCulling",
            dependencies: ["CullingCore", "CullingMedia"],
            resources: [.process("Resources")]
        ),
        // Fabrique d'images et de dossiers temporaires, réservée aux tests.
        // Les deux JSON sont lus par chemin dans le dépôt (cliquet de localisation), pas comme ressources du paquet.
        .target(
            name: "CullingTestSupport",
            dependencies: ["CullingCore", "CullingMedia"],
            path: "Tests/Support",
            exclude: ["localization-literal-ceiling.json", "shipped-translation-identity-allowlist.json"]
        ),
        // Démarrage des bundles de test : un constructeur C inscrit l'observateur de langue de CullingTestSupport.
        .target(
            name: "CullingTestBootstrap",
            dependencies: ["CullingTestSupport"],
            path: "Tests/Bootstrap"
        ),
        .testTarget(
            name: "CullingCoreTests",
            dependencies: [
                "CullingCore", "CullingTestSupport", "CullingTestBootstrap", .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        // Comportement de l'application : clavier de la grille, aperçu, focus.
        .testTarget(
            name: "MediaHubCullingTests",
            dependencies: [
                "MediaHubCulling", "CullingMedia", "CullingCore", "CullingTestSupport", "CullingTestBootstrap",
                // Slice 012 : observateur de transactions du harnais de mesure.
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "CullingMediaTests",
            dependencies: ["CullingMedia", "CullingCore", "CullingTestSupport", "CullingTestBootstrap"]
        ),
        .executableTarget(
            name: "SemanticIndexCrashProbe",
            dependencies: ["CullingCore", .product(name: "GRDB", package: "GRDB.swift")],
            path: "Tests/SemanticIndexCrashProbe"
        ),
        .executableTarget(
            name: "SemanticPackageTool",
            dependencies: ["CullingMedia", "CullingCore"],
            path: "Sources/SemanticPackageTool"
        ),
        .executableTarget(
            name: "Slice046EtiquetageTool",
            dependencies: ["CullingMedia", "CullingCore", "CullingTestSupport"],
            path: "Tests/Slice046EtiquetageTool"
        ),
    ]
)
