import CoreGraphics
import CullingCore
import CullingMedia
import Foundation

/// Ce que la vue agrandie dessine, **dérivé** de l'état du contrôleur : jamais stocké.
struct ViewerPlan {
    enum Content {
        case none
        /// Vignette (provisoire, ou en cache d'une photo indisponible), mise à la taille de la zone.
        case thumbnail(CGImage, dimmed: Bool)
        /// Image ajustée : dessinée à la taille de l'image **originale** au zoom ajusté, jamais plus grande.
        case fit(CGImage, originalWidth: Int, originalHeight: Int)
        /// 100 % : image décodée sans réduction, zoom exactement 1.
        case actual(CGImage)
    }

    var content: Content
    /// Change à chaque nouvelle demande de 100 % ou de nouvelle photo : la vue recentre alors l'image.
    var recenterToken: Int
    var aim: ViewerPoint
    /// Facteur de zoom affiché entre le niveau ajusté et 100 % (slice 033).
    var displayZoom: Double = 1
}

extension ViewerController {
    // MARK: Dérivés

    /// Zoom de l'image ajustée dans la zone actuelle.
    var fitZoom: Double? {
        guard let fit else { return nil }
        return ViewerGeometry.fitZoom(imageWidth: fit.orientedWidth, imageHeight: fit.orientedHeight, zone: zone)
    }

    /// L'image qui peut être montrée à zoom 1 : la pleine résolution, ou l'image ajustée décodée sans réduction.
    var actualImage: LoadedImage? {
        if let full { return full.image }
        if let fit, fit.isUnreduced { return fit.image }
        return nil
    }

    /// Dimensions de l'image orientée, si connues.
    var orientedSize: (width: Int, height: Int)? {
        if let header = full?.header ?? fit?.header { return (header.orientedWidth, header.orientedHeight) }
        return nil
    }

    var imageFitsZone: Bool {
        guard let fit, fit.isUnreduced else { return false }
        return fitZoom == 1
    }

    var level: ViewerLevel {
        if case let .failed(failure) = fitStatus {
            switch failure {
            case .unreadable: return .unreadable
            case .gone: return .gone
            case let .unavailable(denied): return .unavailable(denied: denied)
            }
        }
        if isActualRequested {
            switch fullStatus {
            case .loading: return .loadingFull
            case let .refused(pixels, limit): return .actualRefused(pixels: pixels, limit: limit)
            case let .refusedBudget(requested, others, total):
                return .actualRefusedBudget(requested: requested, others: others, total: total)
            case .failed: return .actualFailed
            case .ready: return .actual
            case .notRequested: return actualImage != nil ? .actual : .loadingFull
            }
        }
        if let fit, let minZoom = fitZoom {
            let percent = ViewerGeometry.percent(zoom: displayZoom)
            if minZoom >= 1 - 1e-12 && fit.isUnreduced && displayZoom >= 1 - 1e-9 { return .actual }
            if abs(displayZoom - minZoom) < 1e-9 {
                return minZoom == 1 && fit.isUnreduced ? .actual : .fitted(percent: percent)
            }
            return .scaled(percent: percent)
        }
        return provisional != nil ? .provisional : .loading
    }

    /// Ce que la vue dessine maintenant. Le 100 % n'est dessiné **que** pour une image décodée sans réduction.
    var plan: ViewerPlan {
        let content: ViewerPlan.Content
        if isActualRequested, let image = actualImage,
           fullStatus == .ready || fullStatus == .notRequested || (fullStatus == .loading && full != nil) {
            content = .actual(image.cgImage)
        } else if let fit {
            content = .fit(fit.image.cgImage, originalWidth: fit.orientedWidth, originalHeight: fit.orientedHeight)
        } else if let cachedThumbnail {
            content = .thumbnail(cachedThumbnail.cgImage, dimmed: true)
        } else if let provisional {
            content = .thumbnail(provisional.cgImage, dimmed: false)
        } else {
            content = .none
        }
        return ViewerPlan(content: content, recenterToken: recenterToken, aim: aim, displayZoom: displayZoom)
    }
}
