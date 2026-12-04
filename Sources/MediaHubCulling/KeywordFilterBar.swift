import AppKit
import CullingCore
import SwiftUI

/// Textes de la barre de filtres et de la liste des mots-clés
/// (`contracts/filtre-mots-cles.md`, sections 2, 3 et 8). Purs, donc testables
/// sans fenêtre.
enum KeywordFilterText {
    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fr_FR")))
    }

    /// « Filtre : Lieux › Architecture · 8 photos sur 29 ». `shown` : photos de la
    /// grille ; `total` : photos de la bibliothèque, filtre ou pas.
    static func bar(_ filter: KeywordFilter, shown: Int, total: Int, partial: Bool) -> String {
        var text = "Filtre : \(filter.displayText) · \(Format.photoCount(shown)) sur \(number(total))"
        if partial { text += " · résultat partiel, lecture en cours" }
        return text
    }

    /// Mention distincte de « lecture en cours » : une limite connue de la lecture
    /// des mots-clés, pas un état passager. `count` est celui de la bibliothèque.
    static func incomplete(_ limits: KeywordReadLimits) -> String? {
        guard limits.isPotentiallyIncomplete else { return nil }
        return "Résultat potentiellement incomplet : les mots-clés IPTC de \(Format.photoCount(limits.photosWithIPTCNotRead)) ne sont pas lus."
    }

    /// Même limite, vue de la liste : ses nombres sont concernés aussi.
    static func incompleteForList(_ limits: KeywordReadLimits) -> String? {
        guard limits.isPotentiallyIncomplete else { return nil }
        return "Nombres potentiellement incomplets : les mots-clés IPTC de \(Format.photoCount(limits.photosWithIPTCNotRead)) ne sont pas lus."
    }

    /// Ce que signifie chaque nombre de la liste.
    static let countMeaning = "Chaque nombre est celui des photos de la bibliothèque qui portent ce mot-clé ou l'un de ses sous-mots-clés."

    static func rowLabel(_ keyword: LibraryKeyword) -> String {
        "Mot-clé \(keyword.displayText), \(Format.photoCount(keyword.photoCount))"
    }

    /// Libellé d'une ligne du bloc de la photo sélectionnée.
    static func panelRowLabel(_ keyword: PhotoKeyword) -> String {
        "Mot-clé : \(keyword.displayText), provenance \(keyword.sources.text)"
    }

    /// Ligne d'état de la liste pendant la lecture ; `nil` hors lecture.
    static func listProgress(indexing: KeywordIndexingStatus, discovery: DiscoveryStatus) -> String? {
        if case let .running(done, total) = indexing {
            let head = total > 0 ? "Lecture des mots-clés : \(done) sur \(total)" : "Lecture des mots-clés en cours"
            return "\(head) · nombres partiels"
        }
        if case .running = discovery { return "Recherche des photos en cours · nombres partiels" }
        return nil
    }

    static func emptyList(searching text: String?, reading: Bool) -> String {
        if let text { return "Aucun mot-clé ne contient « \(text) »." }
        return reading ? "Lecture en cours…" : "Aucun mot-clé trouvé dans cette bibliothèque"
    }

    /// Annonce vocale quand le filtre change.
    static func announcement(_ filter: KeywordFilter?, shown: Int, total: Int) -> String {
        guard let filter else { return "Filtre retiré. \(Format.photoCount(total))." }
        return "Filtre : \(filter.displayText). \(Format.photoCount(shown)) sur \(number(total))."
    }

    static let noResult = "Aucune photo ne porte plus ce mot-clé."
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
            HStack(spacing: 10) {
                Button { model.toggleKeywordList() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "tag").accessibilityHidden(true)
                        Text("Mots-clés")
                        Image(systemName: model.isKeywordListOpen ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(QuietButtonStyle())
                .focusable(false)
                .background(LayoutMarker(name: "keyword-list-button"))
                .accessibilityLabel(model.isKeywordListOpen ? "Fermer la liste des mots-clés" : "Mots-clés : ouvrir la liste")
                .help("Liste des mots-clés de la bibliothèque")

                starFilterButton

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
            if model.canSaveCollection {
                // Seule porte de création d'une collection : le filtre actif (hors collection).
                Button { model.beginSavingCollection() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                        Text(CollectionText.save).lineLimit(1)
                    }
                }
                .buttonStyle(QuietButtonStyle())
                .focusable(false)
                .accessibilityLabel("Enregistrer le filtre \(model.keywordFilter?.displayText ?? "") comme collection intelligente")
                .help(CollectionText.createHelp)
            }
            if let manual = model.activeManualCollection, manual.missingCount > 0 {
                MissingMembersNotice(model: model, summary: manual)
            }
            if model.keywordFilter != nil, let incomplete = KeywordFilterText.incomplete(model.keywordReadLimits) {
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
                .accessibilityLabel("Avertissement. \(incomplete)")
            }
            if model.isKeywordListOpen {
                KeywordListView(model: model)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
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
        .onChange(of: model.activePeriod) { old, new in
            if let new {
                Self.announce(PeriodText.announcement(new, shown: model.displayedPhotoCount, total: model.libraryPhotoCount))
            } else if old != nil, model.keywordFilter == nil, model.activeCollectionID == nil, model.activePerson == nil {
                Self.announce(PeriodText.leftAnnouncement(total: model.libraryPhotoCount))
            }
        }
    }

    /// Même filtre que la section « NOTES ». Fermé, le bouton dit « Étoiles » ou le nom du choix.
    private var starFilterButton: some View {
        let title = StarFilterMenu.buttonTitle(model.activeNoteFilter)
        let counts = model.noteFilterCounts
        return Menu {
            ForEach(Array(StarFilterMenu.choices.enumerated()), id: \.offset) { _, choice in
                Button {
                    model.applyNoteFilter(choice)
                } label: {
                    Text(NoteFilterText.rowLabel(choice, count: StarFilterMenu.count(choice, in: counts)))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "star").accessibilityHidden(true)
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        .buttonStyle(QuietButtonStyle())
        .focusable(false)
        .background(LayoutMarker(
            name: "star-filter-button",
            label: title,
            value: model.activeNoteFilter == nil ? "" : "actif"
        ))
        .accessibilityLabel(model.activeNoteFilter == nil ? "Étoiles : ouvrir les choix" : "Étoiles, \(title), filtre actif")
        .help(title)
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
            .accessibilityLabel("Quitter la collection \(collection.collection.name)")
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
                    Text("Retirer le filtre")
                }
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .accessibilityLabel("Retirer le filtre \(filter.displayText)")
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
                    "Rechercher un mot-clé",
                    text: Binding(get: { model.keywordSearchText }, set: { model.setKeywordSearchText($0) })
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityLabel("Rechercher un mot-clé dans la liste")
                .onExitCommand { model.closeKeywordList() }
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
                .frame(height: 240)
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
        let active = model.keywordFilter?.pathKey == keyword.pathKey
        return Button {
            model.applyKeywordFilter(pathKey: keyword.pathKey, components: keyword.components)
        } label: {
            HStack(spacing: 8) {
                Text(searching ? keyword.displayText : (keyword.components.last ?? ""))
                    .font(.system(size: 12.5, weight: keyword.depth == 1 ? .medium : .regular))
                    .foregroundStyle(active ? Color(hex: 0x2B1810) : Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, searching ? 0 : CGFloat(keyword.depth - 1) * 16)
                Spacer(minLength: 6)
                Text(keyword.photoCount.formatted(.number.locale(Locale(identifier: "fr_FR"))))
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
