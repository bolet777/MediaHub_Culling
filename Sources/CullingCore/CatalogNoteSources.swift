import Foundation
import GRDB

/// Slice 070 : les cinq sources de la note affichée, lues dans une même transaction.
/// Les familles restent distinctes (`cull_` intentions, `src_` lectures) : rien n'est fusionné ici.
public struct NoteSourcesSnapshot: Equatable, Sendable {
    public var ratings: [Int64: PhotoRating]
    public var clears: [Int64: String]
    public var fileRatings: [Int64: FileRatingRead]
    public var sync: [Int64: RatingSyncState]
    public var fileWrites: [Int64: FileWriteRecord]

    public init(
        ratings: [Int64: PhotoRating] = [:], clears: [Int64: String] = [:],
        fileRatings: [Int64: FileRatingRead] = [:], sync: [Int64: RatingSyncState] = [:],
        fileWrites: [Int64: FileWriteRecord] = [:]
    ) {
        self.ratings = ratings
        self.clears = clears
        self.fileRatings = fileRatings
        self.sync = sync
        self.fileWrites = fileWrites
    }
}

extension Catalog {
    public func noteSources(inLibrary libraryID: Int64) throws -> NoteSourcesSnapshot {
        try pool.read { db in try Self.fetchNoteSources(libraryID: libraryID, db: db) }
    }

    /// Slice 089 : les cinq sources d'une seule photo, lues par clé. Même contenu que l'entrée de
    /// cette photo dans `noteSources(inLibrary:)`. Sert à montrer tout de suite ce qu'un geste vient
    /// d'enregistrer, sans attendre la relecture de toute la bibliothèque.
    public func noteSources(forPhoto photoID: Int64) throws -> NoteSourcesSnapshot {
        try pool.read { db in try Self.fetchNoteSources(photoID: photoID, db: db) }
    }

    /// Une seule observation pour la note affichée. Une écriture enregistrée en une transaction
    /// (état d'écriture et nouvelle lecture du fichier) arrive dans une seule publication.
    /// Slice 089 : région constante (mêmes tables, mêmes requêtes à chaque lecture). GRDB relit
    /// alors sur une connexion de lecture, en parallèle ; avec `tracking`, la relecture de toute la
    /// bibliothèque se faisait dans le commit, sur le fil de l'écriture (le fil principal au clic).
    public func observeNoteSources(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor (NoteSourcesSnapshot) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .trackingConstantRegion { db in try Self.fetchNoteSources(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { snapshot in MainActor.assumeIsolated { onChange(snapshot) } }
        )
        return CatalogSubscription(cancellable)
    }

    static func fetchNoteSources(photoID: Int64, db: Database) throws -> NoteSourcesSnapshot {
        var one = NoteSourcesSnapshot()
        let key: StatementArguments = [photoID]
        if let stars = try Int.fetchOne(db, sql: "SELECT stars FROM cull_rating WHERE asset_id = ?", arguments: key)
            .flatMap(PhotoRating.init) {
            one.ratings[photoID] = stars
        }
        one.clears[photoID] = try String.fetchOne(
            db, sql: "SELECT identity FROM cull_rating_clear WHERE asset_id = ?", arguments: key
        )
        one.fileRatings[photoID] = try Row.fetchOne(db, sql: """
            SELECT image_token AS image, image_failed, read_at FROM src_file_rating WHERE asset_id = ?
            """, arguments: key).map(fileRatingRead(from:))
        one.sync[photoID] = try fetchRatingSync(photoID, db: db)
        one.fileWrites[photoID] = try Row.fetchOne(
            db, sql: "SELECT * FROM cull_file_write WHERE asset_id = ?", arguments: key
        ).map(fileWrite(from:))
        return one
    }

    static func fetchNoteSources(libraryID: Int64, db: Database) throws -> NoteSourcesSnapshot {
        NoteSourcesSnapshot(
            ratings: try fetchRatings(libraryID: libraryID, db: db),
            clears: try fetchClears(libraryID: libraryID, db: db),
            fileRatings: try fetchFileRatings(libraryID: libraryID, db: db),
            sync: try fetchRatingSync(libraryID: libraryID, db: db),
            fileWrites: try fetchFileWrites(libraryID: libraryID, db: db)
        )
    }
}
