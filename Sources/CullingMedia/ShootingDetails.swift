import CullingCore
import Foundation
import ImageIO

// Slice 102 : date, heure et réglages de prise de vue d'une ligne de la liste. Lecture seule de l'EXIF rendu par
// ImageIO, à la demande, pour les lignes affichées. Rien n'est écrit : ni catalogue, ni fichier, ni cache disque.

/// Instant de prise de vue **tel qu'écrit** dans l'EXIF, sans décalage horaire appliqué.
public struct CaptureMoment: Sendable, Equatable {
    public var year: Int
    public var month: Int
    public var day: Int
    public var hour: Int
    public var minute: Int

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int) {
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
    }

    /// Valeur EXIF `AAAA:MM:JJ HH:MM:SS[...]`, validée comme pour le jour de prise de vue (slice 080).
    public static func parse(exif raw: String) -> CaptureMoment? {
        guard CaptureInstantParser.parse(raw) != nil else { return nil }
        let chars = Array(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        func field(_ start: Int, _ length: Int) -> Int? { Int(String(chars[start ..< start + length])) }
        guard let year = field(0, 4), let month = field(5, 2), let day = field(8, 2),
              let hour = field(11, 2), let minute = field(14, 2)
        else { return nil }
        return CaptureMoment(year: year, month: month, day: day, hour: hour, minute: minute)
    }
}

/// Ce que la liste montre d'une image. Chaque champ absent n'a pas été trouvé (ou n'est pas plausible).
public struct ShootingDetails: Sendable, Equatable {
    public var captured: CaptureMoment?
    /// Millimètres.
    public var focalLength: Double?
    /// Nombre d'ouverture (f).
    public var aperture: Double?
    /// Secondes.
    public var exposureTime: Double?
    public var iso: Int?

    public init(
        captured: CaptureMoment? = nil, focalLength: Double? = nil, aperture: Double? = nil,
        exposureTime: Double? = nil, iso: Int? = nil
    ) {
        self.captured = captured
        self.focalLength = focalLength
        self.aperture = aperture
        self.exposureTime = exposureTime
        self.iso = iso
    }

    public static let empty = ShootingDetails()

    /// Lecture des propriétés de la première image. Fichier illisible : `empty`.
    public static func read(at url: URL) -> ShootingDetails {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return .empty }
        return parse(properties: properties)
    }

    /// `DateTimeOriginal`, sinon `DateTimeDigitized` ; focale, ouverture, vitesse et ISO de l'EXIF. Une valeur
    /// nulle ou négative est ignorée.
    public static func parse(properties: [CFString: Any]) -> ShootingDetails {
        guard let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return .empty }
        let original = (exif[kCGImagePropertyExifDateTimeOriginal] as? String).flatMap(CaptureMoment.parse(exif:))
        let digitized = (exif[kCGImagePropertyExifDateTimeDigitized] as? String).flatMap(CaptureMoment.parse(exif:))
        let isoValues = exif[kCGImagePropertyExifISOSpeedRatings] as? [Any]
        return ShootingDetails(
            captured: original ?? digitized,
            focalLength: positive(exif[kCGImagePropertyExifFocalLength]),
            aperture: positive(exif[kCGImagePropertyExifFNumber]),
            exposureTime: positive(exif[kCGImagePropertyExifExposureTime]),
            iso: positive(isoValues?.first).map { Int($0.rounded()) }
        )
    }

    private static func positive(_ value: Any?) -> Double? {
        guard let number = (value as? NSNumber)?.doubleValue, number.isFinite, number > 0 else { return nil }
        return number
    }
}

/// Lit les détails des lignes affichées, hors du fil principal, deux fichiers à la fois au plus. Le résultat est
/// gardé en mémoire par fichier (chemin, taille, date de modification) : une ligne qui revient ne relit rien.
public final class ShootingDetailsLoader: @unchecked Sendable {
    private let lock = NSLock()
    private var cache: [ThumbnailRequest: ShootingDetails] = [:]
    private var order: [ThumbnailRequest] = []
    private let capacity: Int
    private let queue: OperationQueue
    private let reader: @Sendable (URL) -> ShootingDetails
    private var readCount = 0

    /// Lectures de fichier réellement faites. Lu par les tests.
    public var fileReads: Int {
        lock.lock()
        defer { lock.unlock() }
        return readCount
    }

    public init(
        capacity: Int = 20_000, concurrentReads: Int = 2,
        reader: @escaping @Sendable (URL) -> ShootingDetails = { ShootingDetails.read(at: $0) }
    ) {
        self.capacity = max(1, capacity)
        self.reader = reader
        queue = OperationQueue()
        queue.maxConcurrentOperationCount = max(1, concurrentReads)
        queue.qualityOfService = .utility
        queue.name = "culling.list-details"
    }

    public func cached(_ request: ThumbnailRequest) -> ShootingDetails? {
        lock.lock()
        defer { lock.unlock() }
        return cache[request]
    }

    /// `nil` si la tâche est annulée avant la lecture.
    public func load(_ request: ThumbnailRequest) async -> ShootingDetails? {
        if let hit = cached(request) { return hit }
        let ticket = ReadTicket()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<ShootingDetails?, Never>) in
                // Le bloc s'exécute toujours (l'opération n'est jamais annulée) : la suite reprend une seule fois.
                queue.addOperation { [self] in
                    if ticket.isCancelled { continuation.resume(returning: nil); return }
                    if let hit = cached(request) { continuation.resume(returning: hit); return }
                    let details = reader(request.fileURL)
                    store(details, for: request)
                    continuation.resume(returning: details)
                }
            }
        } onCancel: {
            ticket.cancel()
        }
    }

    private func store(_ details: ShootingDetails, for request: ThumbnailRequest) {
        lock.lock()
        defer { lock.unlock() }
        readCount += 1
        if cache.updateValue(details, forKey: request) == nil { order.append(request) }
        if order.count > capacity {
            let overflow = order.count - capacity
            for key in order.prefix(overflow) { cache[key] = nil }
            order.removeFirst(overflow)
        }
    }
}

private final class ReadTicket: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}
