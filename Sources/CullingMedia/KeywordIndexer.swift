import CullingCore
import Foundation

public enum KeywordIndexOutcome: Sendable, Equatable {
    /// `read` : photos lues et rangées ; `failedPhotos` : photos dont un fichier n'a pas pu être lu (elles sont rangées « non lues ») ;
    /// `notReread` : photos à relire dont le fichier n'était plus accessible au moment de la lecture (disparu depuis la découverte) :
    /// rien n'est écrit pour elles, leurs mots-clés enregistrés, s'il y en a, datent de la lecture précédente.
    case completed(read: Int, failedPhotos: Int, notReread: Int = 0)
    /// Arrêtée : les photos déjà rangées restent, aucune n'est à moitié écrite.
    case cancelled(read: Int)
    /// Le catalogue n'a pas pu écrire ; la lecture s'arrête, les photos déjà rangées restent.
    case catalogFailed(read: Int, message: String)
}

/// Seconde phase de lecture, après la découverte et hors de l'acteur principal.
public protocol KeywordIndexing: Sendable {
    /// `progress(done, total)` : photos dont l'issue est définitive (rangées ou écartées) sur photos à lire.
    func run(
        library: Bibliotheque,
        root: URL,
        sidecarFiles: [SidecarFile],
        retryUnreadable: Bool,
        progress: @Sendable (Int, Int) -> Void
    ) async -> KeywordIndexOutcome
}

/// Lit les mots-clés des photos d'une bibliothèque `online` et les range **par lots** : une transaction par lot,
/// un point de sauvegarde par photo (slice 012 ; `specs/012-large-library-performance/contracts/ecritures-par-lots.md`,
/// § 4 et 6). Une photo est donc toujours écrite entièrement ou pas du tout ; ce qui n'est pas encore rangé quand la
/// lecture est annulée est **abandonné** (relu à la passe suivante). Ne relit que les photos dont l'image ou le
/// sidecar ont changé. Lecture seule sur le dossier de photos.
///
/// Quand ranger ? Voir `IndexerBatchPolicy` : lot plein, délai dépassé ou fin de lecture, **vérifiés uniquement après
/// qu'une photo a été lue** (pas de minuterie : le délai n'est pas une garantie de cadence).
public struct KeywordIndexer: KeywordIndexing {
    public let catalog: Catalog
    public let reader: KeywordMetadataReading
    public let policy: IndexerBatchPolicy
    private let clock: @Sendable () -> Date

    public init(
        catalog: Catalog, reader: KeywordMetadataReading = MetadataReader(),
        policy: IndexerBatchPolicy = .standard, clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.catalog = catalog
        self.reader = reader
        self.policy = policy
        self.clock = clock
    }

    /// `progress(done, total)` : photos dont l'issue est **définitive** (écritures validées, y compris celles qui n'ont
    /// rien écrit parce qu'une lecture plus récente existait, et photos écartées parce que le fichier a disparu).
    /// Une photo lue dont le lot n'est pas validé n'est **pas** comptée.
    public func run(
        library: Bibliotheque,
        root: URL,
        sidecarFiles: [SidecarFile],
        retryUnreadable: Bool = false,
        progress: @Sendable (Int, Int) -> Void
    ) async -> KeywordIndexOutcome {
        await BackgroundWorkAdmission.shared.keywordBegan()
        let outcome = await FileActivitySerializer.shared.run {
            await self.runSerialized(
                library: library, root: root, sidecarFiles: sidecarFiles,
                retryUnreadable: retryUnreadable, progress: progress
            )
        }
        await BackgroundWorkAdmission.shared.keywordEnded()
        return outcome
    }

    private func runSerialized(
        library: Bibliotheque,
        root: URL,
        sidecarFiles: [SidecarFile],
        retryUnreadable: Bool,
        progress: @Sendable (Int, Int) -> Void
    ) async -> KeywordIndexOutcome {
        let photos: [Photo]
        let pending: [Photo]
        let observations: [Int64: [SidecarObservation]]
        do {
            photos = try catalog.photos(inLibrary: library.id)
            observations = SidecarMatcher.attach(photos: photos, sidecars: sidecarFiles)
            pending = try catalog.photosNeedingKeywordRead(
                inLibrary: library.id, sidecars: observations, retryUnreadable: retryUnreadable
            )
        } catch {
            return .catalogFailed(read: 0, message: String(describing: error))
        }

        var done = 0
        var failed = 0
        var notReread = 0
        var settled = 0
        var waiting: [(read: PhotoKeywordRead, photoID: Int64)] = []
        var lastWrite = clock()
        progress(0, pending.count)

        /// Range le lot en attente. `nil` : la lecture continue ; sinon, l'issue qui la termine.
        func store(readFinished: Bool) -> KeywordIndexOutcome? {
            guard !waiting.isEmpty else { return nil }
            // Aucune transaction ne commence après une annulation constatée : le lot en attente est abandonné.
            if Task.isCancelled { return .cancelled(read: done) }
            let batch = waiting
            waiting = []
            func count(_ results: [KeywordWriteResult]) {
                for (index, result) in results.enumerated() where result == .written {
                    done += 1
                    let read = batch[index].read
                    if read.imageStatus == .unreadable || read.sidecars.contains(where: { $0.state == .unreadable }) { failed += 1 }
                }
                settled += results.count
            }
            switch catalog.writeKeywordReads(batch) {
            case let .validated(results):
                count(results)
                progress(settled, pending.count)
                lastWrite = clock()
                return nil
            case let .photoFailed(validated, _, error):
                count(validated)
                progress(settled, pending.count)
                return .catalogFailed(read: done, message: String(describing: error))
            case let .batchFailed(error), let .commitFailed(error):
                return .catalogFailed(read: done, message: String(describing: error))
            }
        }

        for photo in pending {
            if Task.isCancelled { return .cancelled(read: done) }
            // Rien n'est écrit tant que la photo n'est pas lue en entier.
            guard let read = readPhoto(photo, root: root, observations: observations[photo.id] ?? []) else {
                // Le fichier a disparu depuis la découverte : la découverte suivante s'en charge.
                // Compté, pour que l'actualisation dise que ces photos n'ont pas été relues.
                notReread += 1
                settled += 1
                progress(settled, pending.count)
                continue
            }
            waiting.append((read: read, photoID: photo.id))
            if policy.shouldWrite(
                waiting: waiting.count, elapsedSinceLastWrite: clock().timeIntervalSince(lastWrite), readFinished: false
            ), let ended = store(readFinished: false) { return ended }
        }
        if let ended = store(readFinished: true) { return ended }
        return .completed(read: done, failedPhotos: failed, notReread: notReread)
    }

    /// Lit une photo et ses sidecars. Taille et date sont relevées **avant** la
    /// lecture : un fichier modifié pendant la lecture sera relu à la passe suivante.
    private func readPhoto(_ photo: Photo, root: URL, observations: [SidecarObservation]) -> PhotoKeywordRead? {
        // L'instant de début sert à refuser, au rangement, une lecture plus ancienne
        // que celle que le catalogue contient déjà.
        let startedAt = Date()
        let imageURL = root.appendingPathComponent(photo.relativePath)
        guard let imageStat = FileStat(url: imageURL) else { return nil }
        let imageRead = reader.readImageWithPeople(at: imageURL, fileExtension: photo.fileExtension)
        let image = imageRead.keywords
        // Personnes : `nil` dès qu'une source lue n'a pas pu les rendre (lecteur qui ne les lit pas).
        var people: PeopleExtraction? = image.status == .read ? imageRead.people : PeopleExtraction()

        var records: [SidecarRecord] = []
        var keywords = image.status == .read ? image.keywords : []
        var sidecarToken: ExternalRatingToken?
        var sidecarFailed = false
        var sawSidecar = false
        for observation in observations.sorted(by: { $0.relativePath < $1.relativePath }) {
            switch observation.role {
            case .ambiguous:
                records.append(record(observation, .ambiguous))
            case .superseded:
                records.append(record(observation, .superseded))
            case .retained:
                let url = root.appendingPathComponent(observation.relativePath)
                guard let stat = FileStat(url: url) else {
                    records.append(record(observation, .unreadable))
                    sawSidecar = true
                    sidecarFailed = true
                    sidecarToken = .unreadable
                    continue
                }
                let sidecarRead = reader.readSidecarWithPeople(at: url)
                switch sidecarRead.keywords {
                case let .ok(values):
                    keywords.append(contentsOf: values)
                    if let sidecarPeople = sidecarRead.people { people?.formUnion(sidecarPeople) } else { people = nil }
                    sawSidecar = true
                    sidecarToken = reader.readSidecarRating(at: url) ?? .absent
                    records.append(SidecarRecord(
                        relativePath: observation.relativePath, naming: observation.naming,
                        size: stat.size, mtime: stat.mtime, state: .ok
                    ))
                case .unreadable:
                    sawSidecar = true
                    sidecarFailed = true
                    sidecarToken = .unreadable
                    records.append(SidecarRecord(
                        relativePath: observation.relativePath, naming: observation.naming,
                        size: stat.size, mtime: stat.mtime, state: .unreadable
                    ))
                }
            }
        }
        let fileRating = image.rating.map { token in
            FileRatingRead(
                imageToken: token, imageFailed: image.status == .unreadable,
                sidecarToken: sawSidecar ? sidecarToken : nil, sidecarFailed: sidecarFailed
            )
        }
        return PhotoKeywordRead(
            imageSize: imageStat.size, imageMTime: imageStat.mtime, imageStatus: image.status,
            sidecars: records, keywords: keywords, iptcNotRead: image.iptcPossiblyUnread,
            people: people, fileRating: fileRating, readAt: startedAt
        )
    }

    private func record(_ observation: SidecarObservation, _ state: SidecarState) -> SidecarRecord {
        SidecarRecord(
            relativePath: observation.relativePath, naming: observation.naming,
            size: observation.size, mtime: observation.mtime, state: state
        )
    }
}

/// Taille et date de modification d'un fichier, relevées de la même façon que la
/// découverte (mêmes clés de ressource) : ainsi, un fichier inchangé donne les
/// mêmes valeurs et n'est pas relu.
struct FileStat {
    var size: Int64
    var mtime: Double

    init?(url: URL) {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]),
              values.isRegularFile == true else { return nil }
        size = Int64(values.fileSize ?? 0)
        mtime = (values.contentModificationDate ?? Date(timeIntervalSince1970: 0)).timeIntervalSince1970
    }
}
