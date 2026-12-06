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

/// État de la vue agrandie : quelle image est montrée, à quel niveau, et pourquoi (slice 009, `data-model.md`).
///
/// **Invariant I1** : un résultat n'est publié que si la photo **et** la demande de sa voie sont encore celles
/// d'aujourd'hui ; sinon il est jeté. **I3/I4** : au plus une pleine résolution vivante ; à la fermeture ou au
/// changement de photo, plus aucune image ni demande. **I5** : aucune écriture, ni du catalogue ni d'un fichier.
@MainActor
final class ViewerController: ObservableObject {
    enum Failure: Equatable {
        case unreadable
        case gone
        case unavailable(denied: Bool)
    }

    enum FitStatus: Equatable {
        case idle
        case loading
        case ready
        case failed(Failure)
    }

    enum FullStatus: Equatable {
        case notRequested
        case loading
        case ready
        case refused(pixels: Int, limit: Int)
        /// Slice 010 : budget partagé dépassé ; rien n'a été décodé.
        case refusedBudget(requested: Int, others: Int, total: Int)
        case failed
    }

    /// Une image publiée : pour les tests (SC-003), jamais pour l'interface.
    struct Publication: Equatable {
        enum Lane: Equatable { case fit, full }
        let photoID: Int64
        let lane: Lane
    }

    @Published private(set) var photoID: Int64?
    @Published private(set) var provisional: LoadedImage?
    @Published private(set) var cachedThumbnail: LoadedImage?
    @Published private(set) var fit: ViewerFitImage?
    @Published private(set) var full: ViewerFullImage?
    @Published private(set) var fitStatus: FitStatus = .idle
    @Published private(set) var fullStatus: FullStatus = .notRequested
    @Published private(set) var isActualRequested = false
    @Published private(set) var aim = ViewerPoint(x: 0.5, y: 0.5)
    /// Incrémenté à chaque entrée en mode 100 % et à chaque nouvelle photo : la vue recentre l'image.
    @Published private(set) var recenterToken = 0
    /// Zoom affiché (ajusté…100 %). Réinitialisé au changement de photo.
    @Published private(set) var displayZoom: Double = 1
    /// Message passager de Z (« déjà à 100 % », « pas de pleine résolution »), effacé au prochain geste.
    @Published private(set) var notice: String?

    /// Zone d'affichage connue. Mémorisée d'une ouverture à l'autre ; la vue la met à jour dès sa disposition.
    private(set) var zone = ViewerZone(width: 1280, height: 800, scale: 2)
    /// Journal des images publiées, pour les tests.
    private(set) var publications: [Publication] = []
    var onPublish: ((Publication) -> Void)?

    private let loader: ViewerImageLoader
    private let thumbnails: ThumbnailLoader
    private var signature: String?
    /// Rechargement du même fichier : le zoom et le point visé restent.
    private var preserveView = false
    private var fitTask: Task<Void, Never>?
    private var fullTask: Task<Void, Never>?
    private var thumbnailTask: Task<Void, Never>?
    /// Génération de la demande ajustée / pleine résolution en cours (lisible pour les tests de résultats périmés).
    private(set) var fitToken = 0
    private(set) var fullToken = 0
    private var fitFile: URL?
    private var fitRequestedZone: ViewerZone?

    init(loader: ViewerImageLoader, thumbnails: ThumbnailLoader) {
        self.loader = loader
        self.thumbnails = thumbnails
    }

    // MARK: Ouverture, changement de photo, fermeture

    /// Montre `photo`. Sans effet si la photo, son état, le dossier, la taille et la date sont les mêmes.
    /// Un fichier remplacé recharge l'image. Le zoom et le point visé restent ; ils sont réappliqués si la taille ou l'orientation change.
    func show(photo: Photo?, library: Bibliotheque?, root: URL?) {
        guard let photo, let library else {
            close()
            return
        }
        let state = PreviewController.effectiveState(of: photo, in: library)
        let key = "\(photo.id)|\(state.rawValue)|\(library.state.rawValue)|\(root?.path ?? "")|\(photo.byteSize)|\(photo.modifiedAt.timeIntervalSince1970)"
        guard key != signature else { return }
        let reload = photoID == photo.id && state == .present && signature != nil
        if reload {
            fitTask?.cancel()
            fullTask?.cancel()
            thumbnailTask?.cancel()
            fitTask = nil
            fullTask = nil
            thumbnailTask = nil
            notice = nil
        } else {
            resetWork()
            aim = ViewerPoint(x: 0.5, y: 0.5)
            recenterToken &+= 1
            isActualRequested = false
            displayZoom = 1
            notice = nil
        }
        preserveView = reload
        signature = key
        photoID = photo.id
        let id = photo.id

        switch state {
        case .unreadable:
            fitStatus = .failed(.unreadable)
        case .present:
            guard let root else {
                fitStatus = .failed(.gone)
                return
            }
            let file = root.appendingPathComponent(photo.relativePath)
            if !reload {
                // Vignette déjà **en mémoire** seulement : jamais de lecture disque pour le provisoire.
                provisional = thumbnails.memoryImage(for: thumbnailRequest(photo, library, file))
                fitStatus = .loading
            }
            startFit(file: file, id: id)
            if reload, isActualRequested { requestFull() }
        case .unavailable:
            fitStatus = .failed(.unavailable(denied: library.state == .inaccessible))
            let request = thumbnailRequest(
                photo, library, URL(fileURLWithPath: library.lastPath).appendingPathComponent(photo.relativePath)
            )
            // Vignette gardée en cache, si elle existe : jamais l'original.
            thumbnailTask = Task { [thumbnails] in
                let cached = await thumbnails.load(request, allowDecoding: false)
                guard !Task.isCancelled, self.photoID == id else { return }
                self.cachedThumbnail = cached
            }
        }
    }

    private func thumbnailRequest(_ photo: Photo, _ library: Bibliotheque, _ file: URL) -> ThumbnailRequest {
        ThumbnailRequest(
            libraryId: library.id, relativePath: photo.relativePath, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt, fileURL: file
        )
    }

    /// Ferme : demandes annulées, images libérées (I4).
    func close() {
        resetWork()
        signature = nil
        photoID = nil
        preserveView = false
        isActualRequested = false
        displayZoom = 1
        notice = nil
        Task { [loader] in await loader.cancelAll() }
    }

    /// Annule toute demande et libère toutes les images.
    private func resetWork() {
        fitToken &+= 1
        fullToken &+= 1
        fitTask?.cancel()
        fullTask?.cancel()
        thumbnailTask?.cancel()
        fitTask = nil
        fullTask = nil
        thumbnailTask = nil
        fitFile = nil
        fitRequestedZone = nil
        provisional = nil
        cachedThumbnail = nil
        fit = nil
        dropFull()
        fitStatus = .idle
        fullStatus = .notRequested
    }

    // MARK: Zone

    /// La vue annonce sa taille (en points) et l'échelle de son écran. Une image ajustée trop petite pour la
    /// nouvelle zone est redemandée ; une zone plus petite ne redemande rien.
    func updateZone(_ newZone: ViewerZone) {
        guard newZone != zone, newZone.width > 0, newZone.height > 0 else { return }
        zone = newZone
        if let fit {
            let limits = ViewerGeometry.zoomLimits(
                imageWidth: fit.orientedWidth, imageHeight: fit.orientedHeight, zone: newZone
            )
            displayZoom = ViewerGeometry.clampedZoom(displayZoom, limits: limits)
        }
        guard photoID != nil, let file = fitFile, let id = photoID else { return }
        if let fit {
            if fit.isUnreduced { return }
            let needed = ViewerGeometry.fitDecodeMaxPixel(
                imageWidth: fit.orientedWidth, imageHeight: fit.orientedHeight, zone: newZone
            )
            if needed > fit.requestedMaxPixel { startFit(file: file, id: id) }
        } else if fitStatus == .loading, let requested = fitRequestedZone,
                  newZone.pixelWidth > requested.pixelWidth || newZone.pixelHeight > requested.pixelHeight {
            startFit(file: file, id: id)
        }
    }

    // MARK: Image ajustée

    private func startFit(file: URL, id: Int64) {
        fitFile = file
        fitRequestedZone = zone
        fitToken &+= 1
        let token = fitToken
        let requestedZone = zone
        fitTask?.cancel()
        fitTask = Task { [loader] in
            do {
                let result = try await loader.fitted(fileURL: file, zone: requestedZone)
                self.publishFit(result, id: id, token: token)
            } catch is CancellationError {
                return
            } catch ViewerLoadError.missing {
                self.failFit(.gone, id: id, token: token)
            } catch {
                self.failFit(.unreadable, id: id, token: token)
            }
        }
    }

    /// Publie un résultat **s'il est encore celui demandé** : même photo, même génération. Interne pour que les
    /// tests puissent présenter un résultat périmé directement.
    func publishFit(_ result: ViewerFitImage, id: Int64, token: Int) {
        guard !Task.isCancelled, photoID == id, fitToken == token else { return }
        let previous = fit?.header
        fit = result
        fitStatus = .ready
        if !preserveView {
            displayZoom = ViewerGeometry.fitZoom(
                imageWidth: result.orientedWidth, imageHeight: result.orientedHeight, zone: zone
            )
        } else if isActualRequested {
            displayZoom = max(
                displayZoom,
                ViewerGeometry.fitZoom(
                    imageWidth: result.orientedWidth, imageHeight: result.orientedHeight, zone: zone
                )
            )
        }
        if preserveView, !isActualRequested || full == nil {
            adaptView(from: previous, to: result.header)
        }
        record(.init(photoID: id, lane: .fit))
        // Image décodée sans réduction : elle sert de source au 100 % ; une pleine résolution en cours devient inutile.
        if isActualRequested, result.isUnreduced, fullStatus == .loading {
            fullToken &+= 1
            fullTask?.cancel()
            fullTask = nil
            fullStatus = .notRequested
        }
        // La zone a grandi pendant le décodage.
        if !result.isUnreduced, let file = fitFile {
            let needed = ViewerGeometry.fitDecodeMaxPixel(
                imageWidth: result.orientedWidth, imageHeight: result.orientedHeight, zone: zone
            )
            if needed > result.requestedMaxPixel { startFit(file: file, id: id) }
        }
    }

    private func failFit(_ failure: Failure, id: Int64, token: Int) {
        guard !Task.isCancelled, photoID == id, fitToken == token else { return }
        fitStatus = .failed(failure)
        // Plus rien à agrandir : une pleine résolution en cours n'a plus d'objet.
        if isActualRequested { cancelFull() }
    }

    // MARK: 100 %

    /// Bascule ajusté ↔ 100 %. Depuis un zoom intermédiaire, Z passe à 100 % ; depuis 100 %, Z revient à l'ajusté.
    /// `aim` : point de l'image à placer au centre (double-clic) ; centre par défaut.
    func toggleActual(aim newAim: ViewerPoint? = nil) {
        notice = nil
        guard photoID != nil else { return }
        if isActualRequested {
            cancelFull()
            isActualRequested = false
            displayZoom = fitZoom ?? 1
            return
        }
        if let message = ViewerText.zoomNotice(for: level) {
            notice = message
            return
        }
        if let fit, fit.isUnreduced,
           ViewerGeometry.fitZoom(imageWidth: fit.orientedWidth, imageHeight: fit.orientedHeight, zone: zone) == 1,
           displayZoom >= 1 - 1e-9 {
            notice = ViewerText.alreadyActual
            return
        }
        aim = newAim ?? ViewerPoint(x: 0.5, y: 0.5)
        recenterToken &+= 1
        displayZoom = 1
        isActualRequested = true
        if let fit, fit.isUnreduced {
            fullStatus = .notRequested // l'image ajustée est déjà entière : 100 % immédiat
        } else {
            requestFull()
        }
    }

    /// Pincement ou ⌘ + défilement : la vue calcule l'origine ; le contrôleur enregistre le zoom et la pleine résolution.
    func commitDisplayZoom(_ newZoom: Double) {
        notice = nil
        guard let fit, continuousZoomAllowed else { return }
        let limits = ViewerGeometry.zoomLimits(
            imageWidth: fit.orientedWidth, imageHeight: fit.orientedHeight, zone: zone
        )
        let zoom = ViewerGeometry.clampedZoom(newZoom, limits: limits)
        guard abs(zoom - displayZoom) > 1e-12 || (zoom >= 1 - 1e-9 && !isActualRequested) else { return }
        displayZoom = zoom
        if zoom >= 1 - 1e-9 {
            if !isActualRequested {
                isActualRequested = true
                if fit.isUnreduced {
                    fullStatus = .notRequested
                } else {
                    requestFull()
                }
            }
        } else if isActualRequested {
            isActualRequested = false
            cancelFull()
        }
    }

    /// Le zoom continu par geste est autorisé (vue agrandie seule, pas les états d'échec).
    var continuousZoomAllowed: Bool {
        guard fit != nil else { return false }
        switch fitStatus {
        case .ready: break
        default: return false
        }
        switch level {
        case .unreadable, .unavailable, .gone, .provisional, .loading, .loadingFull: return false
        case .actualRefused, .actualRefusedBudget, .actualFailed: return false
        default: return true
        }
    }

    private func requestFull() {
        guard let file = fitFile, let id = photoID else { return }
        fullToken &+= 1
        let token = fullToken
        fullStatus = .loading
        fullTask?.cancel()
        fullTask = Task { [loader] in
            do {
                let result = try await loader.full(fileURL: file)
                self.publishFull(result, id: id, token: token)
            } catch is CancellationError {
                return
            } catch let ViewerLoadError.tooLarge(pixels, limit) {
                self.finishFull(.refused(pixels: pixels, limit: limit), id: id, token: token)
            } catch let ViewerLoadError.budgetRefused(requested, others, total) {
                self.finishFull(.refusedBudget(requested: requested, others: others, total: total), id: id, token: token)
            } catch {
                self.finishFull(.failed, id: id, token: token)
            }
        }
    }

    /// Idem pour la pleine résolution (demandée, même photo, même génération).
    func publishFull(_ result: ViewerFullImage, id: Int64, token: Int) {
        guard !Task.isCancelled, photoID == id, fullToken == token, isActualRequested else {
            // Résultat périmé : il n'est jamais retenu, donc son billet du budget partagé est rendu tout de suite.
            loader.release(result.reservation)
            return
        }
        let previous = full?.header
        dropFull()
        full = result
        fullStatus = .ready
        if preserveView, isActualRequested {
            adaptView(from: previous, to: result.header)
        }
        record(.init(photoID: id, lane: .full))
    }

    /// Le point visé reste. La vue le réapplique seulement si la taille ou l'orientation change.
    private func adaptView(from previous: ImageHeader?, to next: ImageHeader) {
        guard let previous else { return }
        if previous.orientedWidth != next.orientedWidth || previous.orientedHeight != next.orientedHeight
            || previous.orientation != next.orientation {
            recenterToken &+= 1
        }
    }

    private func finishFull(_ status: FullStatus, id: Int64, token: Int) {
        guard !Task.isCancelled, photoID == id, fullToken == token, isActualRequested else { return }
        fullStatus = status
    }

    private func cancelFull() {
        fullToken &+= 1
        fullTask?.cancel()
        fullTask = nil
        dropFull()
        fullStatus = .notRequested
    }

    /// Lâche la pleine résolution et rend son billet du budget partagé (slice 010 ; sans effet hors comparaison).
    private func dropFull() {
        if let ticket = full?.reservation { loader.release(ticket) }
        full = nil
    }

    private func record(_ publication: Publication) {
        publications.append(publication)
        if publications.count > 500 { publications.removeFirst(publications.count - 500) }
        onPublish?(publication)
    }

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
