import CoreGraphics
import Foundation

/// Photos transportées d'un glissement vers une collection manuelle.
/// Le calcul est pur : il ne lit ni la souris, ni le catalogue, ni les fichiers.
public enum PhotoDrag {
    /// Déplacement, en points, à partir duquel un appui devient un glissement.
    public static let movementThreshold: CGFloat = 4

    /// Photos emportées, dans l'ordre de la grille affichée. `libraryID` est celui de cette grille.
    public struct Payload: Equatable, Sendable {
        public var libraryID: Int64
        public var photoIDs: [Int64]

        public init(libraryID: Int64, photoIDs: [Int64]) {
            self.libraryID = libraryID
            self.photoIDs = photoIDs
        }

        public var count: Int { photoIDs.count }
    }

    /// Photos transportées en glissant `photoID`.
    ///
    /// Une photo déjà sélectionnée emporte toute la sélection **encore affichée**, y compris hors écran.
    /// Une photo non sélectionnée n'emporte qu'elle-même. Une photo absente du résultat affiché
    /// (filtre, recherche, autre vue) n'est jamais incluse. `nil` si la photo glissée n'est pas affichée.
    public static func payload(
        dragging photoID: Int64, libraryID: Int64, selection: SelectionState, displayed: [Int64]
    ) -> Payload? {
        guard displayed.contains(photoID) else { return nil }
        let ids = selection.ids.contains(photoID)
            ? SelectionRules.target(selection, displayed: displayed)
            : [photoID]
        guard !ids.isEmpty else { return nil }
        return Payload(libraryID: libraryID, photoIDs: ids)
    }

    /// Sélection au départ du glissement. Une photo déjà sélectionnée laisse la sélection intacte.
    /// Une photo affichée non sélectionnée devient la seule sélection. Une photo hors résultat ne change rien.
    public static func selectionAfterStart(
        dragging photoID: Int64, selection: SelectionState, displayed: [Int64]
    ) -> SelectionState {
        guard displayed.contains(photoID), !selection.ids.contains(photoID) else { return selection }
        return .single(photoID)
    }
}
