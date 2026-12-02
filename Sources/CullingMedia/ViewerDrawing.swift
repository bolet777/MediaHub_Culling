import CoreGraphics
import Foundation

/// Dessin **pur** d'une image dans un `CGContext` (slice 009) : testable sur un bitmap, sans fenêtre.
///
/// Le contexte est exprimé en **points** ; son échelle (`scale`, facteur de la mémoire d'affichage) est déjà dans sa
/// matrice de transformation. L'image est dessinée à `origin` (coin haut gauche, en points) avec la taille donnée,
/// l'origine étant **alignée sur la grille des pixels physiques** : à zoom 1 (taille en points = pixels ÷ `scale`),
/// chaque pixel de l'image tombe sur exactement un pixel physique.
public enum ViewerDrawing {
    public enum Interpolation: Sendable {
        /// 100 % : aucun lissage, un pixel d'image = un pixel physique.
        case none
        /// Mode ajusté : image réduite, dessinée avec la meilleure qualité de réduction.
        case high
    }

    /// Dessine `image` à `origin` avec `size` (points, origine en haut à gauche).
    /// - Parameters:
    ///   - flipped: le contexte est celui d'une vue retournée (origine en haut à gauche, y vers le bas), comme
    ///     celui d'un `NSView` dont `isFlipped` est vrai.
    ///   - canvasHeight: hauteur de la zone dessinée en points, nécessaire seulement si `flipped` est faux (origine
    ///     en bas à gauche) pour placer le haut de l'image.
    public static func draw(
        _ image: CGImage, in context: CGContext, origin: ViewerPoint, size: ViewerSize, scale: Double,
        interpolation: Interpolation, flipped: Bool, canvasHeight: Double, alpha: Double = 1
    ) {
        let x = ViewerGeometry.alignedOrigin(origin.x, scale: scale)
        let y = ViewerGeometry.alignedOrigin(origin.y, scale: scale)
        context.saveGState()
        defer { context.restoreGState() }
        context.setAlpha(alpha)
        context.interpolationQuality = interpolation == .none ? .none : .high
        if flipped {
            // Contexte retourné : on retourne localement pour que l'image ne soit pas à l'envers.
            context.translateBy(x: x, y: y + size.height)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        } else {
            let bottom = ViewerGeometry.alignedOrigin(canvasHeight - y - size.height, scale: scale)
            context.draw(image, in: CGRect(x: x, y: bottom, width: size.width, height: size.height))
        }
    }
}
