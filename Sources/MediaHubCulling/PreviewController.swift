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
    /// Date de prise de vue de `photoID`, lue hors du fil principal.
    @Published private(set) var capture: CaptureDateState = .absent

    private let coordinator: PreviewCoordinator
    private let thumbnails: ThumbnailLoader
    private var task: Task<Void, Never>?
    private var captureTask: Task<Void, Never>?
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

    func show(photo: Photo?, library: Bibliotheque?, root: URL?) {
        task?.cancel()
        task = nil
        captureTask?.cancel()
        captureTask = nil
        guard let photo, let library else {
            photoID = nil
            phase = .empty
            capture = .absent
            return
        }
        let id = photo.id
        let reloading = photoID == id
        photoID = id
        generation &+= 1
        let generation = generation
        if !reloading {
            phase = .loading
            capture = .pending
        }
        readCapture(of: photo, in: library, root: root, id: id, generation: generation)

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

    /// Bibliothèque hors ligne : le fichier n'est pas lu, la date du fichier est signalée.
    private func readCapture(of photo: Photo, in library: Bibliotheque, root: URL?, id: Int64, generation: Int) {
        guard library.state == .online, let root else {
            capture = .absent
            return
        }
        let file = root.appendingPathComponent(photo.relativePath)
        captureTask = Task { [weak self] in
            let instant = await Task.detached(priority: .userInitiated) {
                CaptureMetadata.facts(at: file).instant
            }.value
            guard let self, !Task.isCancelled, self.photoID == id, self.generation == generation else { return }
            self.capture = instant.map(CaptureDateState.instant) ?? .absent
        }
    }

    /// Publie si cette demande est encore la dernière pour cette photo.
    func publish(_ id: Int64, _ generation: Int, _ result: Phase) {
        guard !Task.isCancelled, photoID == id, self.generation == generation else { return }
        phase = result
    }
}
