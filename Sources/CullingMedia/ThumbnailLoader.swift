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
/// Les chargeurs du même dossier partagent les plafonds de `ThumbnailCacheBudget`.
public final class ThumbnailLoader: @unchecked Sendable {
    public let cacheDirectory: URL
    public let maxPixel: Int
    let store: ThumbnailDiskIndex

    public init(
        cacheDirectory: URL,
        maxPixel: Int = 512,
        concurrentDecodes: Int = 4,
        budget: ThumbnailCacheBudget = .initial
    ) {
        self.cacheDirectory = cacheDirectory
        self.maxPixel = maxPixel
        self.store = ThumbnailDiskIndex.shared(
            directory: cacheDirectory, budget: budget, concurrentDecodes: concurrentDecodes
        )
    }

    deinit { store.releaseUser() }

    public static func defaultCacheDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return base.appendingPathComponent("MediaHubCulling/thumbnails", isDirectory: true)
    }

    /// Octets des tampons décodés encore retenus par le magasin partagé.
    /// Ce n'est pas la résidence du processus.
    public var accountedDecodedBytes: Int { store.accountedDecodedBytes }

    /// Vignette déjà en mémoire, sans aucune lecture disque. Utilisable depuis l'interface.
    public func memoryImage(for request: ThumbnailRequest) -> LoadedImage? {
        store.memoryImage(forKey: request.cacheKey(maxPixel: maxPixel))
    }

    /// Lâche les tampons décodés. Les fichiers du dossier restent.
    func discardDecodedImages() {
        store.discardMemory()
    }

    func finishMaintenance() async {
        await store.finishMaintenance()
    }

    /// Charge une vignette : mémoire, puis cache disque, puis décodage de
    /// l'original si `allowDecoding`. Renvoie nil si l'image n'est pas
    /// décodable, ou si la demande est annulée. Ne lit jamais l'original
    /// quand `allowDecoding` est faux (photo indisponible).
    /// Une image trop grande pour `MemoryBudget` est rendue et n'est pas retenue.
    public func load(_ request: ThumbnailRequest, allowDecoding: Bool = true) async -> LoadedImage? {
        GalleryTrace.count(.loadRequest)
        let key = request.cacheKey(maxPixel: maxPixel)
        if let hit = store.memoryImage(forKey: key) {
            GalleryTrace.count(.loadMemoryHit)
            return hit
        }

        let queued = GalleryTrace.begin(.loadQueueWait)
        await store.acquireDecoder()
        GalleryTrace.end(queued)
        defer { Task { await store.releaseDecoder() } }
        if Task.isCancelled {
            GalleryTrace.count(.loadCancelledInQueue)
            return nil
        }
        if let hit = store.memoryImage(forKey: key) {
            GalleryTrace.count(.loadMemoryHit)
            return hit
        }

        store.ensureAdopted()
        let diskRead = GalleryTrace.begin(.loadDiskHit)
        if let image = readCachedJPEG(key: key) {
            GalleryTrace.end(diskRead)
            _ = store.retain(key: key, image: image)
            return image
        }
        GalleryTrace.discard(diskRead)
        guard allowDecoding, !Task.isCancelled else {
            GalleryTrace.count(.loadNoImage)
            return nil
        }
        let decoding = GalleryTrace.begin(.loadOriginalDecode)
        guard let image = try? ImageDecoder.thumbnail(of: request.fileURL, maxPixel: maxPixel) else {
            GalleryTrace.discard(decoding)
            GalleryTrace.count(.loadNoImage)
            return nil
        }
        GalleryTrace.end(decoding)
        if Task.isCancelled {
            GalleryTrace.count(.loadNoImage)
            return nil
        }
        _ = store.retain(key: key, image: image)
        let storing = GalleryTrace.begin(.loadStore)
        if let data = Self.jpegData(from: image) {
            store.storeJPEG(key: key, data: data)
        }
        GalleryTrace.end(storing)
        return image
    }

    private func readCachedJPEG(key: String) -> LoadedImage? {
        guard let url = store.beginDiskRead(key: key) else { return nil }
        defer {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
            store.endDiskRead(key: key, fileBytes: size)
        }
        return try? ImageDecoder.thumbnail(of: url, maxPixel: maxPixel)
    }

    private static func jpegData(from image: LoadedImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image.cgImage, [
            kCGImageDestinationLossyCompressionQuality: 0.8,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
