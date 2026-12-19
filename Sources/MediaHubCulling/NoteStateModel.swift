import Combine
import CullingCore
import Foundation

/// Les cinq sources de la note de la bibliothèque affichée (slice 070), les épingles d'un clic (slice 089) et l'index
/// des notes de la grille (slice 090). Ne lit ni n'écrit le catalogue : `AppModel` observe les sources, recalcule la
/// grille, tient l'accord des notes et le circuit d'écriture.
@MainActor
final class NoteStateModel: ObservableObject {
    /// Notes posées dans Culling. L'absence de clé n'est pas un effacement : voir `ratingClears`.
    @Published private(set) var ratings: [Int64: PhotoRating] = [:] { didSet { indexValid = false } }
    /// Effacements explicites, par identité de la note externe observée au geste.
    @Published private(set) var ratingClears: [Int64: String] = [:] { didSet { indexValid = false } }
    /// Notes lues dans les images. Elles ne sont pas des intentions.
    @Published private(set) var fileRatings: [Int64: FileRatingRead] = [:] { didSet { indexValid = false } }
    /// Dernier accord de note. Un conflit y reste visible sans écraser la note locale.
    @Published private(set) var ratingSync: [Int64: RatingSyncState] = [:]
    /// État d'écriture dans le fichier. Distinct de `ratings` et de `ratingClears`.
    @Published private(set) var fileWrites: [Int64: FileWriteRecord] = [:]
    /// Slice 089 : note d'un clic montrée avant la relecture de la bibliothèque.
    private var pins = NoteDisplayPins()
    /// Slice 090 : clés de la grille et décomptes du filtre par note, calculés une fois par changement.
    /// Toute modification des photos ou d'une source de la note l'invalide ; un geste le remet à jour par photo.
    private var index = NoteDisplayIndex()
    private var indexValid = false

    /// Changement de bibliothèque : les cinq sources sont vidées.
    func clear() {
        ratings = [:]
        ratingClears = [:]
        fileRatings = [:]
        ratingSync = [:]
        fileWrites = [:]
    }

    func removeAllPins() {
        pins.removeAll()
    }

    /// Les photos de la bibliothèque ont changé : l'index sera reconstruit.
    func invalidateIndex() {
        indexValid = false
    }

    /// Slice 089 : montre tout de suite ce que le clic vient d'enregistrer, relu par clé. `true` : une note affichée
    /// a changé.
    func showCommitted(_ one: NoteSourcesSnapshot, photoID: Int64) -> Bool {
        pins.pin(photoID, from: one, at: Date())
        let indexWasValid = indexValid
        let notesChanged = ratings[photoID] != one.ratings[photoID]
            || ratingClears[photoID] != one.clears[photoID]
            || fileRatings[photoID] != one.fileRatings[photoID]
        if ratings[photoID] != one.ratings[photoID] { ratings[photoID] = one.ratings[photoID] }
        if ratingClears[photoID] != one.clears[photoID] { ratingClears[photoID] = one.clears[photoID] }
        if fileRatings[photoID] != one.fileRatings[photoID] { fileRatings[photoID] = one.fileRatings[photoID] }
        if ratingSync[photoID] != one.sync[photoID] { ratingSync[photoID] = one.sync[photoID] }
        if fileWrites[photoID] != one.fileWrites[photoID] { fileWrites[photoID] = one.fileWrites[photoID] }
        refreshIndex([photoID], wasValid: indexWasValid)
        return notesChanged
    }

    /// Applique un instantané des cinq sources ; l'index n'est mis à jour que pour les photos qui ont changé.
    func apply(_ published: NoteSourcesSnapshot) -> (notesChanged: Bool, writesChanged: Bool) {
        var sources = published
        if !pins.isEmpty { pins.protect(&sources, now: Date()) }
        let notesChanged = ratings != sources.ratings || ratingClears != sources.clears
            || fileRatings != sources.fileRatings
        let indexWasValid = indexValid
        let changedIDs = notesChanged && indexWasValid ? Self.changedNoteIDs(
            ratings: (ratings, sources.ratings), clears: (ratingClears, sources.clears),
            fileRatings: (fileRatings, sources.fileRatings), limit: 1_000
        ) : nil
        if ratings != sources.ratings { ratings = sources.ratings }
        if ratingClears != sources.clears { ratingClears = sources.clears }
        if fileRatings != sources.fileRatings { fileRatings = sources.fileRatings }
        if let changedIDs { refreshIndex(changedIDs, wasValid: indexWasValid) }
        if ratingSync != sources.sync { ratingSync = sources.sync }
        let writesChanged = fileWrites != sources.fileWrites
        if writesChanged { fileWrites = sources.fileWrites }
        return (notesChanged, writesChanged)
    }

    /// Photos dont une source de la note diffère entre deux instantanés. `nil` au-delà de `limit` :
    /// l'index sera alors reconstruit en entier.
    private static func changedNoteIDs(
        ratings: ([Int64: PhotoRating], [Int64: PhotoRating]), clears: ([Int64: String], [Int64: String]),
        fileRatings: ([Int64: FileRatingRead], [Int64: FileRatingRead]), limit: Int
    ) -> Set<Int64>? {
        var changed = Set<Int64>()
        func collect<V: Equatable>(_ pair: ([Int64: V], [Int64: V])) -> Bool {
            guard pair.0 != pair.1 else { return true }
            for (id, value) in pair.1 where pair.0[id] != value {
                changed.insert(id)
                if changed.count > limit { return false }
            }
            for id in pair.0.keys where pair.1[id] == nil {
                changed.insert(id)
                if changed.count > limit { return false }
            }
            return true
        }
        guard collect(ratings), collect(clears), collect(fileRatings) else { return nil }
        return changed
    }

    /// L'index à jour ; `photoIDs` n'est lu que s'il doit être reconstruit.
    func currentIndex(photoIDs: () -> [Int64]) -> NoteDisplayIndex {
        if !indexValid {
            index.rebuild(photoIDs(), note: displayedNote(for:))
            indexValid = true
        }
        return index
    }

    /// Met l'index à jour pour quelques photos, s'il était à jour avant le changement ; sinon il sera reconstruit.
    private func refreshIndex(_ ids: some Sequence<Int64>, wasValid: Bool) {
        guard wasValid else { return }
        for id in ids { index.update(id, to: displayedNote(for: id)) }
        indexValid = true
    }

    func displayedNote(for photoID: Int64) -> DisplayedNote {
        let external = fileRatings[photoID].map(ExternalRatingRules.external(from:)) ?? .none
        return ExternalRatingRules.display(
            stars: ratings[photoID], clearIdentity: ratingClears[photoID], external: external
        )
    }

    func externalNote(for photoID: Int64) -> ExternalNote {
        fileRatings[photoID].map(ExternalRatingRules.external(from:)) ?? .none
    }

    /// Une note ou un effacement posés dans Culling : la note du fichier peut être reprise.
    func hasLocalNote(_ photoID: Int64) -> Bool {
        ratings[photoID] != nil || ratingClears[photoID] != nil
    }

    /// Les deux notes normalisées concordent, mais l'accord enregistré dit encore le contraire.
    func agreedButNotRecordedIDs() -> [Int64] {
        fileRatings.keys.filter(agreedButNotRecorded)
    }

    private func agreedButNotRecorded(_ id: Int64) -> Bool {
        guard ratingSync[id]?.relation == .needsWrite else { return false }
        guard let read = fileRatings[id] else { return false }
        let external = ExternalRatingRules.external(from: read)
        if external.review != nil || external.failed { return false }
        if let stars = ratings[id]?.value { return external.token == .stars(stars) }
        if ratingClears[id] != nil { return external.token == .absent || external.token == .zero }
        return false
    }
}
