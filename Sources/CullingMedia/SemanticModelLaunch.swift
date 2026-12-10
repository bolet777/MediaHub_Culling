import CullingCore
import Foundation

/// Disponibilité du modèle pour la recherche par contenu (mémoire, non persistée).
public enum ContentSearchModelAvailability: Equatable, Sendable {
    case absent
    /// Première vérification d'intégrité du modèle fourni avec l'application.
    case verifying
    case importing(step: String)
    case invalid(message: String)
    case ready
}

public enum SemanticModelActiveSource: Equatable, Sendable {
    case none
    case embedded
    case userReplacement
    case developmentOverride
}

public enum SemanticModelLaunchOutcome: Equatable, Sendable {
    case noPackage
    case ready(root: URL, source: SemanticModelActiveSource, migration: EmbeddedSemanticMigration.Notice?)
    case damaged(message: String)
    /// Remplacement explicite encore couplé à l'espace v1, et aucun modèle embarqué utilisable.
    case reimportRequired(message: String)
}

public enum SemanticModelLaunch {
    public static let damagedUserMessage =
        "Le modèle remplaçant est endommagé. Ouvrez Réglages pour le remplacer. Vos photos déjà analysées sont conservées."
    /// Mots simples, sans les mots interdits de la recherche (042).
    public static let reimportUserMessage =
        "Ce modèle est à réimporter. Il a été préparé pour une ancienne recette d’image. Importez la version mise à jour du modèle."

    /// Relance : nettoie les `.staging-*`, résout la source active, vérifie empreintes sans charger Core ML texte.
    ///
    /// `trustInjectedEmbeddedRoot` est réservé aux tests : une racine injectée déjà préparée est acceptée
    /// sans l'empreinte de production. Le chemin réel laisse ce drapeau à `false`.
    public static func refresh(
        store: SemanticModelStore,
        applicationSupport: URL,
        bundle: Bundle = .main,
        developmentRoot: URL? = SemanticModelBundleLocator.bundleRootFromEnvironment(),
        embeddedRootOverride: URL? = nil,
        trustInjectedEmbeddedRoot: Bool = false
    ) throws -> SemanticModelLaunchOutcome {
        let pairedImageSpace = store.pairedImageSpace
        try store.cleanupStagingOnLaunch()
        if let developmentRoot {
            return try verifiedOutcome(
                at: developmentRoot,
                pairedImageSpace: pairedImageSpace,
                source: .developmentOverride,
                damagedMessage: damagedUserMessage,
                migration: nil
            )
        }

        let embedded = embeddedRootOverride ?? SemanticModelBundleLocator.embeddedBundleRootURL(bundle: bundle)
        let trustEmbedded = trustInjectedEmbeddedRoot && embeddedRootOverride != nil

        if let replacement = try store.activeUserReplacementPackage() {
            switch try verifyPackage(
                at: replacement.rootURL,
                pairedImageSpace: pairedImageSpace,
                damagedMessage: damagedUserMessage
            ) {
            case let .ready(root):
                return .ready(root: root, source: .userReplacement, migration: nil)
            case .reimportRequired:
                if let embedded {
                    return try resolveEmbedded(
                        at: embedded,
                        store: store,
                        applicationSupport: applicationSupport,
                        bundle: bundle,
                        pairedImageSpace: pairedImageSpace,
                        trustInjected: trustEmbedded,
                        migrationOverride: .reimportRequired
                    )
                }
                return .reimportRequired(message: reimportUserMessage)
            case .damaged:
                if let embedded {
                    return try resolveEmbedded(
                        at: embedded,
                        store: store,
                        applicationSupport: applicationSupport,
                        bundle: bundle,
                        pairedImageSpace: pairedImageSpace,
                        trustInjected: trustEmbedded,
                        migrationOverride: nil
                    )
                }
                return .damaged(message: damagedUserMessage)
            }
        }

        if let embedded {
            return try resolveEmbedded(
                at: embedded,
                store: store,
                applicationSupport: applicationSupport,
                bundle: bundle,
                pairedImageSpace: pairedImageSpace,
                trustInjected: trustEmbedded,
                migrationOverride: nil
            )
        }
        return .noPackage
    }

    private static func resolveEmbedded(
        at embedded: URL,
        store: SemanticModelStore,
        applicationSupport: URL,
        bundle: Bundle,
        pairedImageSpace: SemanticVectorSpace,
        trustInjected: Bool,
        migrationOverride: EmbeddedSemanticMigration.Notice?
    ) throws -> SemanticModelLaunchOutcome {
        let migration = migrationOverride ?? migrationNotice(store: store, embedded: embedded)
        if trustInjected {
            return .ready(root: embedded, source: .embedded, migration: migration)
        }
        let buildRef = CullingBuildReference.from(bundle: bundle)
        switch EmbeddedSemanticPackageGuard.verifyEmbeddedPackage(
            at: embedded,
            applicationSupport: applicationSupport,
            appBuildReference: buildRef,
            bundle: bundle
        ) {
        case .valid:
            return try verifiedOutcome(
                at: embedded,
                pairedImageSpace: pairedImageSpace,
                source: .embedded,
                damagedMessage: EmbeddedSemanticPackageGuard.embeddedDamagedUserMessage,
                migration: migration
            )
        case let .damaged(message):
            return .damaged(message: message)
        }
    }

    private static func migrationNotice(
        store: SemanticModelStore,
        embedded: URL
    ) -> EmbeddedSemanticMigration.Notice? {
        let imported = try? store.activePackage()
        let importedSpace = imported.flatMap { pairedImageVectorSpaceID(at: $0.rootURL) }
        let embeddedID = (try? SemanticPackageIntegrity.loadIntegrityMarker(at: embedded))?.packageID
            ?? SemanticPackageIntegrity.textManifestPackageID(at: embedded)
        return EmbeddedSemanticMigration.assess(
            importedPackageID: imported?.packageID,
            importedPairedImageVectorSpaceID: importedSpace,
            embeddedPackageID: embeddedID
        ).notice
    }

    private static func pairedImageVectorSpaceID(at root: URL) -> String? {
        let url = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(SemanticTextBundleManifest.self, from: data)
        else { return nil }
        return manifest.pairedImageVectorSpaceID
    }

    private enum VerifiedPackage {
        case ready(URL)
        case damaged(String)
        case reimportRequired
    }

    private static func verifiedOutcome(
        at root: URL,
        pairedImageSpace: SemanticVectorSpace,
        source: SemanticModelActiveSource,
        damagedMessage: String,
        migration: EmbeddedSemanticMigration.Notice?
    ) throws -> SemanticModelLaunchOutcome {
        switch try verifyPackage(at: root, pairedImageSpace: pairedImageSpace, damagedMessage: damagedMessage) {
        case let .ready(root):
            return .ready(root: root, source: source, migration: migration)
        case let .damaged(message):
            return .damaged(message: message)
        case .reimportRequired:
            return .reimportRequired(message: reimportUserMessage)
        }
    }

    private static func verifyPackage(
        at root: URL,
        pairedImageSpace: SemanticVectorSpace,
        damagedMessage: String
    ) throws -> VerifiedPackage {
        do {
            _ = try SemanticTextBundle.load(from: root, pairedImageSpace: pairedImageSpace)
            if pairedImageSpace.id == SemanticVectorSpace.msiglipImageFP16V2.id {
                _ = try SemanticModelBundle.loadProductionImageWeights(from: root)
            } else {
                _ = try SemanticModelBundle.load(from: root, expectedSpace: pairedImageSpace)
            }
            return .ready(root)
        } catch SemanticTextBundleError.legacyImageRecipe {
            return .reimportRequired
        } catch {
            return .damaged(damagedMessage)
        }
    }
}
