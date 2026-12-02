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
    /// Billet du budget partagé que cette image occupe (slice 010) ; `nil` hors comparaison. Celui qui **garde**
    /// l'image doit le rendre (`ViewerImageLoader.release`) quand il la lâche, ou si le résultat est périmé.
    public let reservation: ViewerMemoryBudget.Ticket?

    public init(image: LoadedImage, header: ImageHeader, reservation: ViewerMemoryBudget.Ticket? = nil) {
        self.image = image
        self.header = header
        self.reservation = reservation
    }
}

public enum ViewerLoadError: Error, Equatable {
    case unreadable
    /// Le fichier n'existe plus.
    case missing
    /// Image trop grande pour la pleine résolution : `pixels` pondérés au-delà de `limit`. **Rien n'a été décodé.**
    case tooLarge(pixels: Int, limit: Int)
    /// Les deux pleines résolutions dépasseraient le budget **partagé** de la comparaison (slice 010) : `requested`
    /// pixels pondérés pour cette photo, `others` déjà réservés ailleurs, `total` disponibles. **Rien n'a été décodé.**
    case budgetRefused(requested: Int, others: Int, total: Int)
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
    /// Ressources partagées avec l'autre volet (slice 010) et volet auquel ce chargeur appartient. **Sans elles**
    /// (`nil`), le chargeur est exactement celui de la 009 : son propre limiteur, aucun billet, aucun plafond commun.
    private let shared: ViewerSharedResources?
    private let owner: ViewerPane
    private var fitTask: Task<ViewerFitImage, Error>?
    private var fullTask: Task<ViewerFullImage, Error>?
    private var fitToken = 0
    private var fullToken = 0

    public init(pixelLimit: Int = ViewerImageLoader.defaultPixelLimit, decoders: ViewerDecoders = .system) {
        self.pixelLimit = pixelLimit
        self.decoders = decoders
        shared = nil
        owner = .left
    }

    /// Chargeur d'un volet de la comparaison : limiteur de pleine résolution, budget et plafond d'images ajustées
    /// **communs** aux deux volets. Le plafond d'**une** photo reste `pixelLimit`.
    public init(
        pixelLimit: Int = ViewerImageLoader.defaultPixelLimit, decoders: ViewerDecoders = .system,
        shared: ViewerSharedResources, owner: ViewerPane
    ) {
        self.pixelLimit = pixelLimit
        self.decoders = decoders
        self.shared = shared
        self.owner = owner
    }

    /// Rend le billet d'une pleine résolution que le volet lâche (idempotent ; sans effet hors comparaison).
    /// Synchrone : le billet est rendu **avant** que le volet puisse en demander un autre.
    public nonisolated func release(_ reservation: ViewerMemoryBudget.Ticket?) {
        shared?.budget.release(reservation)
    }

    /// Image ajustée à `zone`. Lève `CancellationError` si la demande est remplacée ou annulée,
    /// `ViewerLoadError.missing` ou `.unreadable` sinon.
    public func fitted(fileURL: URL, zone: ViewerZone) async throws -> ViewerFitImage {
        fitTask?.cancel()
        fitToken &+= 1
        let token = fitToken
        let decoders = self.decoders
        let fitLimiter = shared?.fitLimiter
        let task = Task.detached(priority: .userInitiated) { () throws -> ViewerFitImage in
            try Task.checkCancellation()
            let header = try Self.readHeader(fileURL, decoders)
            let maxPixel = ViewerGeometry.fitDecodeMaxPixel(
                imageWidth: header.orientedWidth, imageHeight: header.orientedHeight, zone: zone
            )
            try Task.checkCancellation()
            // Plafond **commun** des décodages ajustés (slice 010) : le créneau est gardé jusqu'à la fin réelle du
            // décodage, même annulé. Une demande annulée en file passe sans décoder.
            if let fitLimiter { await fitLimiter.acquire() }
            defer { if let fitLimiter { Task { await fitLimiter.release() } } }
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
        let shared = self.shared
        let owner = self.owner
        let limiter = shared?.fullLimiter ?? fullLimiter
        let task = Task.detached(priority: .userInitiated) { () throws -> ViewerFullImage in
            try Task.checkCancellation()
            let header = try Self.readHeader(fileURL, decoders)
            guard header.weightedPixels <= limit else {
                throw ViewerLoadError.tooLarge(pixels: header.weightedPixels, limit: limit)
            }
            // Pré-contrôle du budget partagé, **avant** la file : un refus évident ne fait pas attendre le décodage
            // de l'autre volet. Rien n'est réservé ici.
            if let shared, let refusal = shared.budget.refusal(forWeight: header.weightedPixels, owner: owner) {
                throw ViewerLoadError.budgetRefused(requested: refusal.requested, others: refusal.others, total: refusal.total)
            }
            // Un seul gros décodage à la fois : attendre la fin de l'éventuel décodage annulé.
            await limiter.acquire()
            defer { Task { await limiter.release() } }
            try Task.checkCancellation()
            // Le billet est pris **quand le décodage commence** (une demande annulée en file n'a rien réservé) et
            // gardé jusqu'à sa fin réelle, annulé ou non. Rendu **avant** le limiteur : le suivant voit le vrai total.
            var ticket: ViewerMemoryBudget.Ticket?
            if let shared {
                switch shared.budget.reserve(header.weightedPixels, owner: owner) {
                case let .granted(granted):
                    ticket = granted
                case let .refused(requested, others, total):
                    throw ViewerLoadError.budgetRefused(requested: requested, others: others, total: total)
                }
            }
            var delivered = false
            defer { if !delivered { shared?.budget.release(ticket) } }
            let image = try Self.decode(fileURL, max(header.orientedWidth, header.orientedHeight), decoders)
            try Task.checkCancellation()
            if let ticket { shared?.budget.settle(ticket) }
            delivered = true
            return ViewerFullImage(image: image, header: header, reservation: ticket)
        }
        fullTask = task
        defer { if token == fullToken { fullTask = nil } }
        let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        // Comparaison : un appelant annulé n'a plus personne à qui livrer l'image ; elle ne doit pas rester réservée.
        if shared != nil, Task.isCancelled {
            shared?.budget.release(result.reservation)
            throw CancellationError()
        }
        return result
    }

    /// Annule les deux demandes en cours ; l'acteur ne garde rien.
    public func cancelAll() {
        fitTask?.cancel()
        fullTask?.cancel()
        fitTask = nil
        fullTask = nil
        fitToken &+= 1
        fullToken &+= 1
        shared?.budget.releaseSettled(owner: owner)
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
