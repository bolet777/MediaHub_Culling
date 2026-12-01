import Foundation

public struct PreviewResult: Sendable {
    public let image: LoadedImage
    public let fileName: String
}

/// Produit l'aperçu de la photo sélectionnée. Une nouvelle demande annule la
/// précédente, et annuler l'appelant annule le décodage (FR-010).
public actor PreviewCoordinator {
    public typealias Decoder = @Sendable (URL, Int) throws -> LoadedImage

    private let maxPixel: Int
    private let decode: Decoder
    private var current: Task<PreviewResult, Error>?

    public init(
        maxPixel: Int = 1600,
        decode: @escaping Decoder = { try ImageDecoder.thumbnail(of: $0, maxPixel: $1) }
    ) {
        self.maxPixel = maxPixel
        self.decode = decode
    }

    /// Lève `CancellationError` si la demande est remplacée ou annulée, et
    /// `ImageDecodingError.unreadable` si le fichier n'est pas décodable.
    public func request(fileURL: URL) async throws -> PreviewResult {
        current?.cancel()
        let decode = self.decode
        let maxPixel = self.maxPixel
        let task = Task.detached(priority: .userInitiated) { () throws -> PreviewResult in
            try Task.checkCancellation()
            let image = try decode(fileURL, maxPixel)
            try Task.checkCancellation()
            return PreviewResult(image: image, fileName: fileURL.lastPathComponent)
        }
        current = task
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
