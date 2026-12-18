import CullingCore

/// Slice 090 : note affichée de chaque photo, sa clé pour la grille et les décomptes du filtre par note.
///
/// Calculés une fois par changement de notes, et non à chaque dessin de la fenêtre. Un clic ne met à jour
/// qu'une photo. Les résultats sont ceux du calcul complet (`key(for:)`, `NoteFilterCounts.tally`).
struct NoteDisplayIndex {
    private(set) var keys: [Int64: Int] = [:]
    private var notes: [Int64: DisplayedNote] = [:]
    private var unrated = 0
    private var review = 0
    private var atLeast: [Int: Int] = [:]

    var counts: (unrated: Int, atLeast: [Int: Int], review: Int) { (unrated, atLeast, review) }

    /// Clé de tri et d'affichage de la grille : -1 à revoir, sinon les étoiles (0 sans note).
    static func key(for note: DisplayedNote) -> Int {
        if note.reviewKind != nil { return -1 }
        return note.starValue ?? 0
    }

    mutating func rebuild(_ ids: [Int64], note: (Int64) -> DisplayedNote) {
        self = NoteDisplayIndex()
        keys.reserveCapacity(ids.count)
        notes.reserveCapacity(ids.count)
        for id in ids where notes[id] == nil {
            let shown = note(id)
            notes[id] = shown
            keys[id] = Self.key(for: shown)
            count(shown, by: 1)
        }
    }

    /// Remplace la note d'une photo déjà indexée. Une photo inconnue de l'index est ignorée :
    /// l'index ne couvre que les photos de la bibliothèque.
    mutating func update(_ id: Int64, to shown: DisplayedNote) {
        guard let old = notes[id], old != shown else { return }
        count(old, by: -1)
        notes[id] = shown
        keys[id] = Self.key(for: shown)
        count(shown, by: 1)
    }

    private mutating func count(_ note: DisplayedNote, by step: Int) {
        if NoteFilterChoice.unrated.matches(note) { unrated += step }
        if note.reviewKind != nil { review += step }
        guard let stars = note.starValue, stars >= 1 else { return }
        for minimum in 1 ... stars {
            let value = atLeast[minimum, default: 0] + step
            atLeast[minimum] = value == 0 ? nil : value
        }
    }
}
