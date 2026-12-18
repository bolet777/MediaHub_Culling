import AppKit
import CullingCore
import CullingMedia
import Foundation

/// État de l'aperçu de la photo sélectionnée. Une seule demande compte : la
/// dernière. Un résultat qui arrive après un changement de sélection est
/// ignoré, donc l'image montrée est toujours celle de `photoID`.
@MainActor
final class PreviewController: ObservableObject {
    enum Phase {
        case empty
        case loading
        case image(LoadedImage)
        case failed
    }

    @Published private(set) var photoID: Int64?
    @Published private(set) var phase: Phase = .empty
    /// Slice 082 : lecture de la date de `photoID` rangée dans `src_capture` (`nil` : pas encore lue). Le fichier
    /// n'est jamais relu pour la date.
    @Published private(set) var capture: CaptureRead?
    /// Slice 085 : position de `photoID` rangée dans `src_location` (`nil` : pas encore lue), même modèle que la date.
    @Published private(set) var location: LocationRead?
    /// Ouvre une URL hors de l'app (Plans). Remplacé par une sonde dans les tests.
    var openURL: @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }

    private let coordinator: PreviewCoordinator
    private let thumbnails: ThumbnailLoader
    private var task: Task<Void, Never>?
    private var captureSubscription: CatalogSubscription?
    private var locationSubscription: CatalogSubscription?
    /// Génération de la demande en cours. Un résultat plus ancien est ignoré.
    private(set) var generation = 0

    init(coordinator: PreviewCoordinator, thumbnails: ThumbnailLoader) {
        self.coordinator = coordinator
        self.thumbnails = thumbnails
    }

    /// L'état de la bibliothèque prime sur celui, plus ancien, de la photo.
    static func effectiveState(of photo: Photo, in library: Bibliotheque) -> PhotoState {
        library.state == .online ? photo.state : .unavailable
    }

    func show(photo: Photo?, library: Bibliotheque?, root: URL?, catalog: Catalog? = nil) {
        task?.cancel()
        task = nil
        captureSubscription?.cancel()
        captureSubscription = nil
        locationSubscription?.cancel()
        locationSubscription = nil
        guard let photo, let library else {
            photoID = nil
            phase = .empty
            capture = nil
            location = nil
            return
        }
        let id = photo.id
        let reloading = photoID == id
        photoID = id
        generation &+= 1
        let generation = generation
        if !reloading {
            phase = .loading
            capture = nil
            location = nil
        }
        observeCapture(id: id, generation: generation, catalog: catalog)

        switch Self.effectiveState(of: photo, in: library) {
        case .unreadable:
            phase = .failed
        case .present:
            guard let root else {
                phase = .failed
                return
            }
            let file = root.appendingPathComponent(photo.relativePath)
            task = Task { [coordinator] in
                do {
                    let result = try await coordinator.request(fileURL: file)
                    publish(id, generation, .image(result.image))
                } catch is CancellationError {
                    return
                } catch {
                    publish(id, generation, .failed)
                }
            }
        case .unavailable:
            // Vignette gardée en cache, si elle existe : jamais l'original.
            let request = ThumbnailRequest(
                libraryId: library.id, relativePath: photo.relativePath, byteSize: photo.byteSize,
                modifiedAt: photo.modifiedAt,
                fileURL: URL(fileURLWithPath: library.lastPath).appendingPathComponent(photo.relativePath)
            )
            task = Task { [thumbnails] in
                let cached = await thumbnails.load(request, allowDecoding: false)
                publish(id, generation, cached.map(Phase.image) ?? .failed)
            }
        }
    }

    /// Suit la ligne `src_capture` de la photo montrée, hors ligne comprise : la date arrive seule quand la lecture
    /// la range. Une livraison pour une demande plus ancienne est ignorée.
    private func observeCapture(id: Int64, generation: Int, catalog: Catalog?) {
        guard let catalog else {
            capture = nil
            location = nil
            return
        }
        captureSubscription = catalog.observeCaptureRead(forPhoto: id) { [weak self] read in
            guard let self, self.photoID == id, self.generation == generation else { return }
            self.capture = read
        }
        locationSubscription = catalog.observeLocationRead(forPhoto: id) { [weak self] read in
            guard let self, self.photoID == id, self.generation == generation else { return }
            self.location = read
        }
    }

    /// Ouvre Plans sur la position de la photo montrée. Sans position : rien.
    func openInMaps() {
        guard let line = PreviewLocationLine(location) else { return }
        openURL(line.mapsURL)
    }

    /// Publie si cette demande est encore la dernière pour cette photo.
    func publish(_ id: Int64, _ generation: Int, _ result: Phase) {
        guard !Task.isCancelled, photoID == id, self.generation == generation else { return }
        phase = result
    }
}
