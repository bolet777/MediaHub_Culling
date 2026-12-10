import Foundation

/// Décision de migration 045 : un import 042 à côté du modèle embarqué.
///
/// Cette valeur ne modifie pas l'index. Les vecteurs déjà calculés restent en place ;
/// aucun appelant ne doit les invalider uniquement parce que la source active devient l'embarqué.
public enum EmbeddedSemanticMigration {
    public enum Notice: Equatable, Sendable {
        /// Même identité de modèle : la copie importée est redondante et peut être retirée.
        case redundantImport
        /// Autre identité, même espace d'image : l'import reste sur le disque, les vecteurs restent servis.
        case importedPackageLeftInPlace
        /// Import couplé à l'ancienne recette d'image.
        case reimportRequired
    }

    public struct Assessment: Equatable, Sendable {
        public var notice: Notice?
        /// Toujours vrai : la migration ne demande ni effacement ni réindexation.
        public var preservesExistingVectors: Bool
        public var redundantCopyRemovable: Bool

        public init(notice: Notice?, preservesExistingVectors: Bool, redundantCopyRemovable: Bool) {
            self.notice = notice
            self.preservesExistingVectors = preservesExistingVectors
            self.redundantCopyRemovable = redundantCopyRemovable
        }
    }

    public static func assess(
        importedPackageID: String?,
        importedPairedImageVectorSpaceID: String?,
        embeddedPackageID: String?
    ) -> Assessment {
        guard let importedPackageID else {
            return Assessment(notice: nil, preservesExistingVectors: true, redundantCopyRemovable: false)
        }
        if importedPairedImageVectorSpaceID == SemanticVectorSpace.msiglipImageFP16V1.id {
            return Assessment(notice: .reimportRequired, preservesExistingVectors: true, redundantCopyRemovable: false)
        }
        guard let embeddedPackageID else {
            return Assessment(notice: nil, preservesExistingVectors: true, redundantCopyRemovable: false)
        }
        if importedPackageID == embeddedPackageID {
            return Assessment(notice: .redundantImport, preservesExistingVectors: true, redundantCopyRemovable: true)
        }
        return Assessment(
            notice: .importedPackageLeftInPlace,
            preservesExistingVectors: true,
            redundantCopyRemovable: false
        )
    }
}
