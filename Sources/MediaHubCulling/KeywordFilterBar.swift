import AppKit
import CullingCore
import SwiftUI

/// Textes de la barre de filtres et de la liste des mots-clés
/// (`contracts/filtre-mots-cles.md`, sections 2, 3 et 8). Purs, donc testables
/// sans fenêtre.
enum KeywordFilterText {
    static func sourceLabel(_ sources: KeywordSources) -> String {
        switch sources {
        case .image: return L10n.text("KeywordFilterText.source.image")
        case .sidecar: return L10n.text("KeywordFilterText.source.sidecar")
        case .both: return L10n.text("KeywordFilterText.source.both")
        default: return ""
        }
    }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// « Filtre : Lieux › Architecture · 8 photos sur 29 ». `shown` : photos de la
    /// grille ; `total` : photos de la bibliothèque, filtre ou pas.
    static func bar(_ filter: KeywordFilter, shown: Int, total: Int, partial: Bool) -> String {
        if partial {
            return L10n.text("KeywordFilterText.bar.partial", filter.displayText, Format.photoCount(shown), number(total))
        }
        return L10n.text("KeywordFilterText.bar", filter.displayText, Format.photoCount(shown), number(total))
    }

    /// Mention distincte de « lecture en cours » : une limite connue de la lecture
    /// des mots-clés, pas un état passager. `count` est celui de la bibliothèque.
    static func incomplete(_ limits: KeywordReadLimits) -> String? {
        guard limits.isPotentiallyIncomplete else { return nil }
        return L10n.text("KeywordFilterText.resultatPotentiellementIncompletMotsClesIptc", Format.photoCount(limits.photosWithIPTCNotRead))
    }

    /// Même limite, vue de la liste : ses nombres sont concernés aussi.
    static func incompleteForList(_ limits: KeywordReadLimits) -> String? {
        guard limits.isPotentiallyIncomplete else { return nil }
        return L10n.text("KeywordFilterText.nombresPotentiellementIncompletsMotsClesIptc", Format.photoCount(limits.photosWithIPTCNotRead))
    }

    /// Ce que signifie chaque nombre de la liste.
    static var countMeaning: String { L10n.text("KeywordFilterText.countMeaning") }

    static func rowLabel(_ keyword: LibraryKeyword) -> String {
        L10n.text("KeywordFilterText.motCle", keyword.displayText, Format.photoCount(keyword.photoCount))
    }

    /// Libellé d'une ligne du bloc de la photo sélectionnée.
    static func panelRowLabel(_ keyword: PhotoKeyword) -> String {
        let name = keyword.displayText
        let source = sourceLabel(keyword.sources)
        let relation = keyword.writeRelation.map(CoreModelL10n.suiviRelationPhrase)
        switch (!keyword.sources.isEmpty, keyword.addedInCulling, relation) {
        case (false, false, nil): return L10n.text("KeywordFilterText.panelRowLabel.name", name)
        case (false, true, nil): return L10n.text("KeywordFilterText.panelRowLabel.added", name)
        case (true, false, nil): return L10n.text("KeywordFilterText.panelRowLabel.source", name, source)
        case (true, true, nil): return L10n.text("KeywordFilterText.panelRowLabel.sourceAdded", name, source)
        case (false, false, let relation?): return L10n.text("KeywordFilterText.panelRowLabel.relation", name, relation)
        case (false, true, let relation?): return L10n.text("KeywordFilterText.panelRowLabel.addedRelation", name, relation)
        case (true, false, let relation?): return L10n.text("KeywordFilterText.panelRowLabel.sourceRelation", name, source, relation)
        case (true, true, let relation?): return L10n.text("KeywordFilterText.panelRowLabel.sourceAddedRelation", name, source, relation)
        }
    }

    /// Ligne d'état de la liste pendant la lecture ; `nil` hors lecture.
    static func listProgress(indexing: KeywordIndexingStatus, discovery: DiscoveryStatus) -> String? {
        if case let .running(done, total) = indexing {
            return total > 0
                ? L10n.text("KeywordFilterText.listProgress.counted", L10n.number(done), L10n.number(total))
                : L10n.text("KeywordFilterText.listProgress.pending")
        }
        if case .running = discovery { return LibraryActivityText.exploringPartialCounts }
        return nil
    }

    static func emptyList(searching text: String?, reading: Bool) -> String {
        if let text { return L10n.text("KeywordFilterText.aucunMotCleNeContient", text) }
        return reading ? L10n.text("KeywordFilterText.lectureCours") : L10n.text("KeywordFilterText.aucunMotCleTrouveDansCette")
    }

    /// Annonce vocale quand le filtre change.
    static func announcement(_ filter: KeywordFilter?, shown: Int, total: Int) -> String {
        guard let filter else { return L10n.text("KeywordFilterText.announcement.removed", Format.photoCount(total)) }
        return L10n.text("KeywordFilterText.announcement.applied", filter.displayText, Format.photoCount(shown), number(total))
    }

    static var noResult: String { L10n.text("KeywordFilterText.noResult") }
}

// Règle de mise en page (régression de l'essai manuel de la story 2) : aucun
// `.fixedSize(horizontal: false, vertical: true)` sur un texte dont le conteneur a
// une largeur flexible. SwiftUI mesure alors la taille MINIMALE de la fenêtre à une
// largeur minuscule : le texte se casse lettre par lettre et la fenêtre exige des
// milliers de points de haut (`KeywordLayoutTests`). Un `Text` sans `fixedSize`
// passe à la ligne tout seul quand il a la largeur.

/// Barre de filtres au-dessus de la grille. Sans filtre : le bouton
/// « Mots-clés ». Filtre actif : son texte, ses compteurs et « Retirer le filtre ».
struct KeywordFilterBar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // La vue affichée (collection, personne, période, filtre ordinaire) : sa barre, comme avant.
            if hasScopeBar {
                HStack(spacing: 10) {
                    if let collection = model.activeCollection {
                        activeCollection(collection)
                    } else if let manual = model.activeManualCollection {
                        ManualCollectionBar(model: model, summary: manual)
                    } else if let person = model.activePerson {
                        PersonBar(model: model, person: person)
                    } else if let period = model.activePeriod {
                        PeriodBar(model: model, selection: period)
                    } else if let note = model.activeNoteFilter {
                        NoteFilterBar(model: model, choice: note)
                    } else if let filter = model.keywordFilter {
                        activeFilter(filter)
                    }
                    Spacer(minLength: 0)
                }
            }
            // Slice 026 : les contrôles de filtres, leurs pastilles et la liste des mots-clés ne sont plus ici. Les
            // pastilles sont dans l'en-tête, la liste dans le panneau « Filtrer les photos ».
            if let manual = model.activeManualCollection, manual.missingCount > 0 {
                MissingMembersNotice(model: model, summary: manual)
            }
            if model.keywordFilter != nil || model.filters.keyword != nil || model.ruleCriteria?.keyword != nil,
               let incomplete = KeywordFilterText.incomplete(model.keywordReadLimits) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.copper)
                        .accessibilityHidden(true)
                    Text(incomplete)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("KeywordFilterBar.avertissement", incomplete))
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, hasContent ? 10 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: "keyword-filter-bar"))
        .accessibilityIdentifier("keyword-filter-bar")
        .onChange(of: model.keywordFilter) { _, new in
            // Une collection annonce elle-même (ci-dessous) : pas deux annonces pour un geste.
            guard model.activeCollectionID == nil else { return }
            Self.announce(KeywordFilterText.announcement(
                new, shown: model.displayedPhotoCount, total: model.libraryPhotoCount
            ))
        }
        .onChange(of: model.activeCollectionID) { old, new in
            if new != nil, let name = model.activeCollection?.collection.name ?? model.activeManualCollection?.collection.name {
                Self.announce(CollectionText.announcement(
                    name: name, shown: model.displayedPhotoCount, total: model.libraryPhotoCount
                ))
            } else if new == nil, old != nil, model.keywordFilter == nil, model.activePeriod == nil {
                Self.announce(CollectionText.leftAnnouncement(total: model.libraryPhotoCount))
            }
        }
        .onChange(of: model.activePerson?.nameKey) { old, new in
            if new != nil, let person = model.activePerson {
                Self.announce(PeopleText.announcement(
                    name: person.displayName, shown: model.displayedPhotoCount, total: model.libraryPhotoCount
                ))
            } else if new == nil, old != nil, model.keywordFilter == nil, model.activeCollectionID == nil, model.activePeriod == nil {
                Self.announce(PeopleText.leftAnnouncement(total: model.libraryPhotoCount))
            }
        }
        .onChange(of: model.filters) { _, new in
            Self.announce(FilterBarText.announcement(
                filters: new, shown: model.displayedPhotoCount, total: model.libraryPhotoCount
            ))
        }
        .onChange(of: model.activePeriod) { old, new in
            if let new {
                Self.announce(PeriodText.announcement(new, shown: model.displayedPhotoCount, total: model.libraryPhotoCount))
            } else if old != nil, model.keywordFilter == nil, model.activeCollectionID == nil, model.activePerson == nil {
                Self.announce(PeriodText.leftAnnouncement(total: model.libraryPhotoCount))
            }
        }
    }

    /// Rien à dire : la barre ne prend aucune place (l'en-tête compact porte la recherche et « Filtres »).
    private var hasContent: Bool {
        if hasScopeBar { return true }
        if let manual = model.activeManualCollection, manual.missingCount > 0 { return true }
        if model.keywordFilter != nil || model.filters.keyword != nil || model.ruleCriteria?.keyword != nil,
           KeywordFilterText.incomplete(model.keywordReadLimits) != nil { return true }
        return false
    }

    /// Une vue autre que la bibliothèque entière est affichée : sa barre reste au-dessus des filtres.
    private var hasScopeBar: Bool {
        model.activeCollection != nil || model.activeManualCollection != nil || model.activePerson != nil
            || model.activePeriod != nil || model.activeNoteFilter != nil || model.keywordFilter != nil
    }

    /// Collection sélectionnée : « Collection : Architecture · 8 photos sur 29 » et « Quitter la
    /// collection ». Même grille, mêmes limites que le filtre de sa règle.
    private func activeCollection(_ collection: CollectionSummary) -> some View {
        let text = CollectionText.bar(
            name: collection.collection.name, shown: model.displayedPhotoCount,
            total: model.libraryPhotoCount, partial: model.isFilterResultPartial
        )
        return HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .accessibilityLabel(text)
            Button { model.leaveCollection() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                    Text(CollectionText.leave)
                }
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .accessibilityLabel(L10n.text("KeywordFilterBar.quitterCollection", collection.collection.name))
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(Theme.selectedRow.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }

    private func activeFilter(_ filter: KeywordFilter) -> some View {
        let text = KeywordFilterText.bar(
            filter, shown: model.displayedPhotoCount, total: model.libraryPhotoCount,
            partial: model.isFilterResultPartial
        )
        return HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .accessibilityLabel(text)
            Button { model.clearKeywordFilter() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                    Text(L10n.text("KeywordFilterBar.retirerFiltre"))
                }
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .accessibilityLabel(L10n.text("KeywordFilterBar.removeFilterAccessibility", filter.displayText))
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(Theme.selectedRow.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }

    /// Annonce vocale, sans prendre le focus.
    private static func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}

/// Liste des mots-clés de la bibliothèque, avec son champ de recherche. Le champ
/// réduit la liste ; il ne filtre pas la grille. Tant qu'il a le focus, les
/// touches sont du texte : la garde des raccourcis exige que la grille soit le
/// premier répondeur.
struct KeywordListView: View {
    @ObservedObject var model: AppModel

    private var rows: [LibraryKeyword] { model.visibleLibraryKeywords }
    private var searching: Bool { KeywordListSearch.isSearching(model.keywordSearchText) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
                TextField(
                    L10n.text("KeywordListView.rechercherMotCle"),
                    text: Binding(get: { model.keywordSearchText }, set: { model.setKeywordSearchText($0) })
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityLabel(L10n.text("KeywordListView.rechercherMotCleDansListe"))
                .onExitCommand { model.abandonFilterDraft() }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.separator, lineWidth: 1))

            if let progress = KeywordFilterText.listProgress(indexing: model.keywordIndexing, discovery: model.discovery) {
                Text(progress)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
            }

            if rows.isEmpty {
                Text(KeywordFilterText.emptyList(
                    searching: searching ? model.keywordSearchText.trimmingCharacters(in: .whitespaces) : nil,
                    reading: model.keywordIndexing != .idle || model.discovery != .idle
                ))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .padding(.vertical, 4)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(rows) { keyword in row(keyword) }
                    }
                }
                .frame(height: 200)
            }

            Text(KeywordFilterText.countMeaning)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.textTertiary)
            if let incomplete = KeywordFilterText.incompleteForList(model.keywordReadLimits) {
                Text(incomplete)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.separator, lineWidth: 1))
    }

    /// Une ligne par chemin distinct. Sans recherche : indentée, le nom du dernier
    /// composant. Avec recherche : le chemin entier, qui lève toute ambiguïté
    /// (Architecture seul, ou Lieux › Architecture) puisque les parents peuvent manquer.
    private func row(_ keyword: LibraryKeyword) -> some View {
        // Slice 026 : un mot-clé choisi dans la liste n'écrit que le brouillon du panneau ; « Appliquer » le résout.
        let active = model.filterPanel.draft?.keyword.map { KeywordNormalization.key(of: $0) } == keyword.pathKey
        return Button {
            model.setDraftKeyword(active ? nil : keyword.components)
        } label: {
            HStack(spacing: 8) {
                Text(searching ? keyword.displayText : (keyword.components.last ?? ""))
                    .font(.system(size: 12.5, weight: keyword.depth == 1 ? .medium : .regular))
                    .foregroundStyle(active ? Color(hex: 0x2B1810) : Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, searching ? 0 : CGFloat(keyword.depth - 1) * 16)
                Spacer(minLength: 6)
                Text(keyword.photoCount.formatted(.number.locale(AppLocale.formatting)))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(active ? Color(hex: 0x2B1810) : Theme.textSecondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(active ? Theme.peach : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(KeywordFilterText.rowLabel(keyword))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
