import CullingCore
import CullingMedia

/// Calcul de la grille affichée, à partir de valeurs (slice 063).
///
/// Sans état et sans effet : ne lit ni `AppModel`, ni le catalogue, ni une vue, ni un contrôleur
/// de recherche. `AppModel.recomputeDisplayedPhotos` construit l'entrée et applique la sortie.
enum LibraryProjection {
    struct Input {
        var photos: [Photo]
        var scope: ViewScope
        var periodIndex: PeriodIndex
        var filters: FilterCriteria
        var filterKeywordIDs: Set<Int64>
        var decisions: [Int64: PhotoDecision]
        /// Lue seulement si la portée « note » ou un critère d'étoiles la demande.
        var displayedNote: (Int64) -> DisplayedNote
        var capturePairs: [StoredCapturePair]
        var sortDirection: LibrarySortDirection
        /// Slice 081 : jours de prise de vue, présents seulement pendant qu'un critère de date est posé.
        var captureDays: CaptureDaySnapshot? = nil
        /// Slice 087 : positions, présentes seulement pendant qu'un critère de lieu est posé.
        var locations: LocationSnapshot? = nil
    }

    struct Base {
        /// Entrées non classées, dans l'ordre du sens de tri ; couples complets regroupés.
        let entries: [BrowseEntry]
        /// Photo de chaque entrée, même ordre.
        let photos: [Photo]
        /// Fichiers du résultat filtré, comptés avant le regroupement en couples.
        let resultFileCount: Int
        /// Slice 081 : la vue **avant** le critère de date de la barre (portée et autres critères), quand les jours
        /// sont connus.
        let captureStats: CaptureDayStats?
        /// Slice 087 : la vue **avant** le critère de lieu (portée et autres critères, date comprise), quand les
        /// positions sont connues.
        var locationStats: LocationStats? = nil
    }

    /// Une seule portée, puis les filtres de la barre **dans** la portée, par ET (slice 024).
    /// Un couple n'est une entrée que si ses deux membres sont dans ce résultat.
    static func base(_ input: Input) -> Base {
        let scoped = scopedPhotos(input)
        // Slice 081 : la date de la barre s'applique en dernier, pour compter les photos sans date sur la vue d'avant.
        // Slice 087 : le lieu aussi ; chaque nombre porte sur la vue avant **son** critère (l'autre appliqué).
        var others = input.filters
        others.captureDays = nil
        others.nearby = nil
        let beforeBoth = others.isEmpty
            ? scoped
            : scoped.filter { matches(others, $0, keywordIDs: input.filterKeywordIDs, input) }
        let range = input.filters.captureDays
        let area = input.filters.nearby
        let datePasses: (Photo) -> Bool = { photo in
            guard let range else { return true }
            return input.captureDays?.date(of: photo.id).map(range.admits) ?? false
        }
        let placePasses: (Photo) -> Bool = { photo in
            guard let area else { return true }
            return input.locations?.positions[photo.id].map(area.admits) ?? false
        }
        let beforeDate = area == nil ? beforeBoth : beforeBoth.filter(placePasses)
        let stats = input.captureDays.map { CaptureDayStats.measure(beforeDate, in: $0, range: range) }
        let filtered = range == nil ? beforeDate : beforeDate.filter(datePasses)
        let locationStats = input.locations.map { snapshot in
            LocationStats.measure(range == nil ? beforeBoth : beforeBoth.filter(datePasses), in: snapshot)
        }
        let ordered = input.sortDirection == .descending ? Array(filtered.reversed()) : filtered
        let entries = BrowsePublication.entries(orderedPhotos: ordered, pairs: input.capturePairs)
        let byID = Dictionary(uniqueKeysWithValues: input.photos.map { ($0.id, $0) })
        return Base(
            entries: entries,
            photos: entries.compactMap { byID[$0.identity] },
            resultFileCount: filtered.count,
            captureStats: stats,
            locationStats: locationStats
        )
    }

    /// Réordonne les entrées selon un classement de recherche. Les identités absentes sont ignorées.
    /// Un tri de session par chemin remplace l'ordre du classement ; la proximité le garde.
    /// La liste peut être vide : l'appelant décide de l'appliquer.
    static func ranked(
        _ entries: [BrowseEntry],
        order: [Int64],
        pathSort: ContentSearchSessionSortOrder?,
        photos: [Photo]
    ) -> (entries: [BrowseEntry], photos: [Photo]) {
        let entryByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.identity, $0) })
        var rankedEntries = order.compactMap { entryByID[$0] }
        if let pathSort, pathSort != .proximity {
            let pathByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0.relativePath) })
            rankedEntries.sort { lhs, rhs in
                let ascending = LibraryPathOrder.comesBefore(
                    pathByID[lhs.identity] ?? "", pathByID[rhs.identity] ?? ""
                )
                return pathSort == .pathAscending ? ascending : !ascending
            }
        }
        let photoByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        return (rankedEntries, rankedEntries.compactMap { photoByID[$0.identity] })
    }

    /// Sélection publiée après un recalcul. Hors changement de vue, toute la sélection est remappée.
    /// Après un changement de vue, seule la principale reste, et seulement si elle est affichée.
    static func selection(
        current: SelectionState,
        viewChanged: Bool,
        previous: [BrowseEntry],
        next: [BrowseEntry],
        displayed: [Int64]
    ) -> SelectionState {
        if viewChanged {
            let narrowed = SelectionSnapshot(
                order: current.primary.map { [$0] } ?? [], anchor: current.anchor
            )
            let mapped = SelectionTransition.remap(narrowed, from: previous, to: next)
            return SelectionRules.afterViewChange(
                SelectionState(order: mapped.order, anchor: mapped.anchor), displayed: displayed
            )
        }
        let mapped = SelectionTransition.remap(
            SelectionSnapshot(order: current.order, anchor: current.anchor), from: previous, to: next
        )
        return SelectionState(order: mapped.order, anchor: mapped.anchor)
    }

    private static func scopedPhotos(_ input: Input) -> [Photo] {
        let photos = input.photos
        switch input.scope {
        case .library:
            return photos
        case let .keyword(_, ids, _):
            return photos.filter { ids.contains($0.id) }
        case let .manualCollection(_, members):
            return photos.filter { members.contains($0.id) }
        case let .person(_, ids):
            return photos.filter { ids.contains($0.id) }
        case let .period(selection):
            return input.periodIndex.photos(in: selection, of: photos)
        case let .note(choice):
            return photos.filter { choice.matches(input.displayedNote($0.id)) }
        case let .rule(_, criteria, keywordIDs):
            return photos.filter { matches(criteria, $0, keywordIDs: keywordIDs, input) }
        }
    }

    private static func matches(
        _ criteria: FilterCriteria, _ photo: Photo, keywordIDs: Set<Int64>, _ input: Input
    ) -> Bool {
        criteria.matches(
            photo: photo, decision: input.decisions[photo.id], hasKeyword: keywordIDs.contains(photo.id),
            note: { input.displayedNote(photo.id) }, captureDate: { input.captureDays?.date(of: photo.id) },
            position: { input.locations?.positions[photo.id] }
        )
    }
}
