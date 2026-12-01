import CryptoKit
import Foundation
import ImageIO

/// Ce qu'il faut pour retrouver ou produire la vignette d'une photo.
public struct ThumbnailRequest: Hashable, Sendable {
    public let libraryId: Int64
    public let relativePath: String
    public let byteSize: Int64
    public let modifiedAt: Date
    public let fileURL: URL

    public init(libraryId: Int64, relativePath: String, byteSize: Int64, modifiedAt: Date, fileURL: URL) {
        self.libraryId = libraryId
        self.relativePath = relativePath
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
        self.fileURL = fileURL
    }

    func cacheKey(maxPixel: Int) -> String {
        let source = "\(libraryId)|\(relativePath)|\(byteSize)|\(modifiedAt.timeIntervalSince1970)|\(maxPixel)"
        return SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Vignettes d'environ 512 px, avec cache mémoire et cache disque jetable.
/// Le cache disque est écrit dans le dossier de Culling (Caches), jamais à
/// côté des photos. Il peut être supprimé sans perdre le catalogue.
public final class ThumbnailLoader: @unchecked Sendable {
    private final class Box { let image: LoadedImage; init(_ image: LoadedImage) { self.image = image } }

    public let cacheDirectory: URL
    public let maxPixel: Int
    private let memory = NSCache<NSString, Box>()
    private let limiter: ConcurrencyLimiter

    public init(cacheDirectory: URL, maxPixel: Int = 512, concurrentDecodes: Int = 4) {
        self.cacheDirectory = cacheDirectory
        self.maxPixel = maxPixel
        self.limiter = ConcurrencyLimiter(limit: concurrentDecodes)
        memory.countLimit = 800
    }

    public static func defaultCacheDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return base.appendingPathComponent("MediaHubCulling/thumbnails", isDirectory: true)
    }

    /// Vignette déjà en mémoire, sans aucune lecture disque. Utilisable depuis l'interface.
    public func memoryImage(for request: ThumbnailRequest) -> LoadedImage? {
        memory.object(forKey: request.cacheKey(maxPixel: maxPixel) as NSString)?.image
    }

    /// Charge une vignette : mémoire, puis cache disque, puis décodage de
    /// l'original si `allowDecoding`. Renvoie nil si l'image n'est pas
    /// décodable, ou si la demande est annulée. Ne lit jamais l'original
    /// quand `allowDecoding` est faux (photo indisponible).
    public func load(_ request: ThumbnailRequest, allowDecoding: Bool = true) async -> LoadedImage? {
        let key = request.cacheKey(maxPixel: maxPixel)
        if let hit = memory.object(forKey: key as NSString) { return hit.image }

        await limiter.acquire()
        defer { Task { await limiter.release() } }
        if Task.isCancelled { return nil }

        let diskURL = cacheDirectory.appendingPathComponent(key + ".jpg")
        if let cached = try? ImageDecoder.thumbnail(of: diskURL, maxPixel: maxPixel) {
            memory.setObject(Box(cached), forKey: key as NSString)
            return cached
        }
        guard allowDecoding, !Task.isCancelled else { return nil }
        guard let image = try? ImageDecoder.thumbnail(of: request.fileURL, maxPixel: maxPixel) else {
            return nil
        }
        if Task.isCancelled { return nil }
        memory.setObject(Box(image), forKey: key as NSString)
        writeToDisk(image, at: diskURL)
        return image
    }

    private func writeToDisk(_ image: LoadedImage, at url: URL) {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image.cgImage, [
            kCGImageDestinationLossyCompressionQuality: 0.8,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? (data as Data).write(to: url, options: .atomic)
    }
}
