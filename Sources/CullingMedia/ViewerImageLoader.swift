import Foundation

/// Image **ajustée** : décodée à la taille de la zone d'affichage (en pixels physiques), orientation appliquée,
/// jamais l'aperçu embarqué du fichier (slice 009, FR-007).
public struct ViewerFitImage: @unchecked Sendable {
    public let image: LoadedImage
    public let header: ImageHeader
    /// Grand côté demandé à ImageIO.
    public let requestedMaxPixel: Int

    public var orientedWidth: Int { header.orientedWidth }
    public var orientedHeight: Int { header.orientedHeight }

    /// Décodée **sans réduction** : tous les pixels de l'original, donc elle peut être montrée à 100 % si elle l'est.
    public var isUnreduced: Bool {
        image.width >= header.orientedWidth && image.height >= header.orientedHeight
    }
}

/// **Pleine résolution** : tous les pixels de l'original, orientation appliquée. Seule source du mode « 100 % ».
public struct ViewerFullImage: @unchecked Sendable {
    public let image: LoadedImage
    public let header: ImageHeader
}

public enum ViewerLoadError: Error, Equatable {
    case unreadable
    /// Le fichier n'existe plus.
    case missing
    /// Image trop grande pour la pleine résolution : `pixels` pondérés au-delà de `limit`. **Rien n'a été décodé.**
    case tooLarge(pixels: Int, limit: Int)
}

/// Les deux appels d'ImageIO de la vue agrandie, injectables pour les tests (retards, journal, compteur).
public struct ViewerDecoders: Sendable {
    public var header: @Sendable (URL) throws -> ImageHeader
    public var decode: @Sendable (URL, Int) throws -> LoadedImage

    public init(
        header: @escaping @Sendable (URL) throws -> ImageHeader,
        decode: @escaping @Sendable (URL, Int) throws -> LoadedImage
    ) {
        self.header = header
        self.decode = decode
    }

    public static let system = ViewerDecoders(
        header: { try ImageDecoder.header(of: $0) },
        decode: { try ImageDecoder.thumbnail(of: $0, maxPixel: $1) }
    )
}

/// Décodage de la vue agrandie, hors du thread d'interface. Deux voies, calquées sur `PreviewCoordinator` :
///
/// - **ajustée** : une demande nouvelle **annule** la précédente ; le décodage a la taille de la zone ;
/// - **pleine résolution** : idem, **plafond avant décodage** (lecture d'en-tête, aucun pixel décodé si l'image
///   dépasse le plafond) et **un seul décodage à la fois** (limiteur à 1).
///
/// **ImageIO n'est pas interruptible** : un décodage commencé et annulé va jusqu'au bout en arrière-plan et son
/// résultat est jeté ; le limiteur empêche ces décodages de s'empiler, mais une pleine résolution demandée juste après
/// l'annulation d'une autre **attend** la fin de celle-ci (`research.md`, section 5).
///
/// L'acteur ne retient **aucune image** une fois les demandes terminées : ni résultat, ni tâche.
public actor ViewerImageLoader {
    /// Plafond par défaut de la pleine résolution, en pixels pondérés (16 bits = ×2). Hypothèse de
    /// `research.md`, section 5, confirmée par la mesure de `ViewerDecodeMeasureTests`.
    public static let defaultPixelLimit = 100_000_000

    public let pixelLimit: Int
    private let decoders: ViewerDecoders
    private let fullLimiter = ConcurrencyLimiter(limit: 1)
    private var fitTask: Task<ViewerFitImage, Error>?
    private var fullTask: Task<ViewerFullImage, Error>?
    private var fitToken = 0
    private var fullToken = 0

    public init(pixelLimit: Int = ViewerImageLoader.defaultPixelLimit, decoders: ViewerDecoders = .system) {
        self.pixelLimit = pixelLimit
        self.decoders = decoders
    }

    /// Image ajustée à `zone`. Lève `CancellationError` si la demande est remplacée ou annulée,
    /// `ViewerLoadError.missing` ou `.unreadable` sinon.
    public func fitted(fileURL: URL, zone: ViewerZone) async throws -> ViewerFitImage {
        fitTask?.cancel()
        fitToken &+= 1
        let token = fitToken
        let decoders = self.decoders
        let task = Task.detached(priority: .userInitiated) { () throws -> ViewerFitImage in
            try Task.checkCancellation()
            let header = try Self.readHeader(fileURL, decoders)
            let maxPixel = ViewerGeometry.fitDecodeMaxPixel(
                imageWidth: header.orientedWidth, imageHeight: header.orientedHeight, zone: zone
            )
            try Task.checkCancellation()
            let image = try Self.decode(fileURL, maxPixel, decoders)
            try Task.checkCancellation()
            return ViewerFitImage(image: image, header: header, requestedMaxPixel: maxPixel)
        }
        fitTask = task
        defer { if token == fitToken { fitTask = nil } }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    /// Pleine résolution. Lève `ViewerLoadError.tooLarge` **avant tout décodage** si l'image dépasse le plafond.
    public func full(fileURL: URL) async throws -> ViewerFullImage {
        fullTask?.cancel()
        fullToken &+= 1
        let token = fullToken
        let decoders = self.decoders
        let limit = pixelLimit
        let limiter = fullLimiter
        let task = Task.detached(priority: .userInitiated) { () throws -> ViewerFullImage in
            try Task.checkCancellation()
            let header = try Self.readHeader(fileURL, decoders)
            guard header.weightedPixels <= limit else {
                throw ViewerLoadError.tooLarge(pixels: header.weightedPixels, limit: limit)
            }
            // Un seul gros décodage à la fois : attendre la fin de l'éventuel décodage annulé.
            await limiter.acquire()
            defer { Task { await limiter.release() } }
            try Task.checkCancellation()
            let image = try Self.decode(fileURL, max(header.orientedWidth, header.orientedHeight), decoders)
            try Task.checkCancellation()
            return ViewerFullImage(image: image, header: header)
        }
        fullTask = task
        defer { if token == fullToken { fullTask = nil } }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    /// Annule les deux demandes en cours ; l'acteur ne garde rien.
    public func cancelAll() {
        fitTask?.cancel()
        fullTask?.cancel()
        fitTask = nil
        fullTask = nil
        fitToken &+= 1
        fullToken &+= 1
    }

    private static func readHeader(_ url: URL, _ decoders: ViewerDecoders) throws -> ImageHeader {
        do {
            return try decoders.header(url)
        } catch let error as ImageDecodingError {
            throw error == .missing ? ViewerLoadError.missing : ViewerLoadError.unreadable
        }
    }

    private static func decode(_ url: URL, _ maxPixel: Int, _ decoders: ViewerDecoders) throws -> LoadedImage {
        do {
            return try decoders.decode(url, maxPixel)
        } catch let error as ImageDecodingError {
            throw error == .missing ? ViewerLoadError.missing : ViewerLoadError.unreadable
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ViewerLoadError.unreadable
        }
    }
}
