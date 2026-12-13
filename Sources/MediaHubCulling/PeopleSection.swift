import CullingCore
import SwiftUI

/// Textes de la section « PERSONNES », de la barre de la vue d'une personne et du bloc de la photo
/// (`specs/006-people-from-metadata/contracts/personnes-affichage.md`). Purs, donc testables sans fenêtre.
///
/// Vocabulaire : on dit « personne » mais **jamais** « identifiée », « reconnue » ni « même personne » :
/// une ligne est **un nom inscrit dans les fichiers**.
enum PeopleText {
    static var sectionTitle: String { L10n.text("PeopleText.sectionTitle") }
    static var sectionHelp: String { L10n.text("PeopleText.sectionHelp") }
    static var reading: String { L10n.text("PeopleText.reading") }
    /// Liste vide alors que la lecture est terminée et qu'aucune photo n'est restée non lue ou incomplète.
    static var none: String { L10n.text("PeopleText.none") }
    static var leave: String { L10n.text("PeopleText.leave") }
    static var lessPeople: String { L10n.text("PeopleText.lessPeople") }
    static var noPhoto: String { L10n.text("PeopleText.noPhoto") }
    /// Texte exact demandé : une limite connue de la lecture, jamais « aucune personne » ni « visages sans nom ».
    static var incomplete: String { L10n.text("PeopleText.incomplete") }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    static func allPeople(_ count: Int) -> String { L10n.text("PeopleText.allPeople", number(count)) }

    /// Ce que la section vide peut affirmer. Pendant la lecture : « Lecture des fichiers… ».
    /// Liste vide et lecture terminée sans photo non lue ni incomplète : « Aucune personne trouvée ».
    /// `nil` si des photos restent non lues ou incomplètes : on ne conclut pas à l'absence.
    static func emptyLine(provisional: Bool, limits: PeopleReadLimits) -> String? {
        if provisional { return reading }
        if limits.photosUnread == 0 && limits.photosPotentiallyIncomplete == 0 { return none }
        return nil
    }

    /// Nombre à droite de la ligne ; « 6… » tant qu'il peut changer.
    static func count(_ count: Int, provisional: Bool) -> String { number(count) + (provisional ? "…" : "") }

    /// « Personne Camille, 6 photos » ; « nombre provisoire » pendant la lecture.
    static func rowLabel(_ person: LibraryPerson, provisional: Bool) -> String {
        provisional
            ? L10n.text("PeopleText.rowLabel.provisional", person.displayName)
            : L10n.text("PeopleText.rowLabel", person.displayName, Format.photoCount(person.photoCount))
    }

    /// « 3 photos : personnes non lues. »
    static func unreadLine(_ photos: Int) -> String { L10n.text("PeopleText.unreadLine", Format.photoCount(photos)) }

    /// « Lecture des noms de personnes potentiellement incomplète (2 photos). »
    static func incompleteLine(_ photos: Int) -> String {
        L10n.text("PeopleText.incompleteLine", Format.photoCount(photos))
    }

    /// Forme courte de la limite. Le détail reste `incompleteLine`, au clic et pour VoiceOver.
    static func incompleteCompact(_ photos: Int) -> String { L10n.text("PeopleText.incompleteCompact", Format.photoCount(photos)) }

    static func incompleteAccessibility(_ photos: Int) -> String {
        L10n.text("PeopleText.incompleteAccessibility", Format.photoCount(photos))
    }

    /// « Personne : Camille · 6 photos sur 24 » (+ mention de lecture en cours).
    static func bar(name: String, shown: Int, total: Int, partial: Bool) -> String {
        return partial
            ? L10n.text("PeopleText.bar.partial", name, Format.photoCount(shown), number(total))
            : L10n.text("PeopleText.bar", name, Format.photoCount(shown), number(total))
    }

    static func barAccessibility(name: String, shown: Int, total: Int, partial: Bool) -> String {
        L10n.text("PeopleText.barAccessibility", bar(name: name, shown: shown, total: total, partial: partial), name)
    }

    static func announcement(name: String, shown: Int, total: Int) -> String {
        L10n.text("PeopleText.announcement", name, Format.photoCount(shown), number(total))
    }

    static func leftAnnouncement(total: Int) -> String { L10n.text("PeopleText.leftAnnouncement", Format.photoCount(total)) }

    // MARK: - Bloc de la photo

    static var panelTitle: String { L10n.text("PeopleText.panelTitle") }

    static func unnamedFaces(_ count: Int) -> String {
        if count == 0 { return L10n.text("PeopleText.unnamedFaces.zero", L10n.number(count)) }
        return L10n.plural("PeopleText.unnamedFaces", count: count, arguments: L10n.number(count))
    }

    static func invalidRegions(_ count: Int) -> String {
        if count == 0 { return L10n.text("PeopleText.invalidRegions.zero", L10n.number(count)) }
        return L10n.plural("PeopleText.invalidRegions", count: count, arguments: L10n.number(count))
    }

    /// Libellé d'une ligne du bloc : « Personne Camille, provenance image, zone de visage ».
    static func panelRowLabel(_ person: PhotoPerson) -> String {
        let source = KeywordFilterText.sourceLabel(person.sources)
        if person.hasZone {
            return L10n.text("PeopleText.panelRowLabel.faceZone", person.displayName, source)
        }
        return L10n.text("PeopleText.panelRowLabel.nameOnly", person.displayName, source)
    }

    static func provenance(_ person: PhotoPerson) -> String {
        let source = KeywordFilterText.sourceLabel(person.sources)
        if person.hasZone {
            return L10n.text("PeopleText.provenance.faceZone", source)
        }
        return L10n.text("PeopleText.provenance.nameOnly", source)
    }

    /// « MWG, Microsoft » : les structures dont vient le nom, en infobulle.
    static func schemasText(_ person: PhotoPerson) -> String {
        person.schemas.map { schema -> String in
            switch schema {
            case .mwg: return "MWG"
            case .mp: return "Microsoft"
            case .iptc: return "IPTC PersonInImage"
            }
        }.joined(separator: ", ")
    }

    /// L'état de la photo en toutes lettres : « Aucune personne inscrite » (lue, rien trouvé) ne se
    /// confond jamais avec « Aucune personne lue » (lecture potentiellement incomplète), « Personnes non
    /// lues » (lecture impossible) ni « pas encore lues » (lecture à venir).
    static func status(
        _ info: PhotoPeopleInfo, indexing: KeywordIndexingStatus, discovering: DiscoveryStatus = .idle
    ) -> String {
        switch info.state {
        case .withPeople: return ""
        case .noPerson: return info.isPotentiallyIncomplete ? L10n.text("PeopleText.aucunePersonneLue") : L10n.text("PeopleText.aucunePersonneInscrite")
        case .unread: return L10n.text("PeopleText.personnesNonLues")
        case .pending:
            if case .running = indexing { return L10n.text("PeopleText.lecturePersonnesCours") }
            if case .running = discovering { return L10n.text("PeopleText.lecturePersonnesVenir") }
            return L10n.text("PeopleText.personnesPasEncoreLues")
        }
    }

    static func notice(_ notice: PeopleNotice) -> String {
        switch notice {
        case let .sidecarUnreadable(name):
            return L10n.text("PeopleText.sidecarEstIllisibleSesPersonnesNe", name)
        case .imageUnreadable:
            return L10n.text("PeopleText.imageNPasPuEtreLue")
        case .imageFormatUnsupported:
            return L10n.text("PeopleText.personnesIntegreesFormatGifWebpNe")
        case .namesPotentiallyIncomplete(.regionsNotInterpreted):
            return L10n.text("PeopleText.zonesVisageSontPresentesMaisN", incomplete)
        case .namesPotentiallyIncomplete(.mwgNamesUnsupported):
            return L10n.text("PeopleText.nomsRegionsMwgFormatHeicHeif", incomplete)
        }
    }

    static func isLimit(_ notice: PeopleNotice) -> Bool {
        if case .namesPotentiallyIncomplete = notice { return true }
        return false
    }
}

// MARK: - Barre latérale

/// Section « Personnes » de la bibliothèque affichée, après les collections intelligentes. Elle est
/// **toujours** présente. Règle de disposition (régression de la slice 003) : aucun
/// `.fixedSize(horizontal: false, vertical: true)` ; les noms sont tronqués au milieu sur une ligne,
/// complets dans l'infobulle et le libellé d'accessibilité. Aucun menu contextuel : il n'y a rien à
/// renommer, fusionner ni supprimer.
struct PeopleSection: View {
    @ObservedObject var model: AppModel
    @State private var showsIncompleteDetail = false

    var body: some View {
        let rows = model.visiblePeopleRows
        VStack(alignment: .leading, spacing: 2) {
            SidebarSectionHeader(title: PeopleText.sectionTitle, help: PeopleText.sectionHelp) { EmptyView() }

            if rows.isEmpty {
                if let line = PeopleText.emptyLine(
                    provisional: model.arePeopleCountsProvisional, limits: model.peopleReadLimits
                ) {
                    SidebarEmptyLine(text: line, marker: "sidebar-empty-people")
                }
            } else {
                ForEach(rows) { person in
                    PersonRowView(
                        person: person,
                        isActive: person.nameKey == model.activePerson?.nameKey,
                        provisional: model.arePeopleCountsProvisional,
                        select: { model.selectPerson(nameKey: person.nameKey, displayName: person.displayName) }
                    )
                }
                if model.peopleRows.count > AppModel.collapsedPeopleRowCount {
                    allPeopleButton
                }
            }
            if model.peopleReadLimits.photosUnread > 0 {
                unreadLine(model.peopleReadLimits.photosUnread)
            }
            if model.peopleReadLimits.photosPotentiallyIncomplete > 0 {
                incompleteLine(model.peopleReadLimits.photosPotentiallyIncomplete)
            }
        }
        .onChange(of: model.selectedLibraryID) { _, _ in showsIncompleteDetail = false }
    }

    private var allPeopleButton: some View {
        let title = model.isPeopleListExpanded ? PeopleText.lessPeople : PeopleText.allPeople(model.peopleRows.count)
        return Button { model.togglePeopleList() } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: model.isPeopleListExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: SidebarMetrics.chevronWidth, height: SidebarMetrics.chevronWidth)
                    .accessibilityHidden(true)
                    .background(LayoutMarker(name: "sidebar-people-chevron"))
            }
            .padding(.leading, SidebarMetrics.nameLeading)
            .padding(.trailing, SidebarMetrics.rowTrailing)
            .frame(maxWidth: .infinity, minHeight: SidebarMetrics.libraryChevronHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .background(LayoutMarker(name: "sidebar-people-more", label: title))
    }

    /// Photos non lues : le texte entier reste visible. Ce n'est pas la lecture incomplète.
    private func unreadLine(_ photos: Int) -> some View {
        let text = PeopleText.unreadLine(photos)
        return HStack(spacing: SidebarMetrics.iconGap) {
            Image(systemName: SidebarSymbol.warning)
                .font(.system(size: 11))
                .frame(width: SidebarMetrics.iconColumn, height: SidebarMetrics.iconColumn)
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(2)
                .truncationMode(.tail)
        }
        .padding(.leading, SidebarMetrics.rowLeading)
        .padding(.trailing, SidebarMetrics.rowTrailing)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("PeopleSection.avertissement", text))
        .background(LayoutMarker(name: "sidebar-unread-warning", label: text))
    }

    /// Lecture potentiellement incomplète : forme courte, explication entière au clic et à VoiceOver.
    private func incompleteLine(_ photos: Int) -> some View {
        let compact = PeopleText.incompleteCompact(photos)
        let detail = PeopleText.incompleteLine(photos)
        return Button { showsIncompleteDetail = true } label: {
            HStack(spacing: SidebarMetrics.iconGap) {
                Image(systemName: SidebarSymbol.warning)
                    .font(.system(size: 11))
                    .frame(width: SidebarMetrics.iconColumn, height: SidebarMetrics.iconColumn)
                    .foregroundStyle(Theme.copper)
                    .accessibilityHidden(true)
                Text(compact)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
            }
            .padding(.leading, SidebarMetrics.rowLeading)
            .padding(.trailing, SidebarMetrics.rowTrailing)
            .frame(maxWidth: .infinity, minHeight: SidebarMetrics.libraryChevronHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .popover(isPresented: $showsIncompleteDetail, arrowEdge: .leading) {
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(width: 260, alignment: .leading)
                .padding(12)
                .preferredColorScheme(.dark)
        }
        .accessibilityLabel(PeopleText.incompleteAccessibility(photos))
        .accessibilityHint(L10n.text("PeopleSection.afficherExplication"))
        .background(LayoutMarker(name: "sidebar-incomplete-warning", label: detail, value: compact))
    }
}

struct PersonRowView: View {
    let person: LibraryPerson
    let isActive: Bool
    let provisional: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: SidebarMetrics.iconGap) {
                // Avatar neutre, identique pour tous : on ne montre aucun portrait.
                SidebarIcon(systemName: SidebarSymbol.person, pointSize: 15)
                Text(person.displayName)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .background(LayoutMarker(name: "sidebar-name", label: person.displayName))
                Spacer(minLength: 4)
                SidebarCount(text: PeopleText.count(person.photoCount, provisional: provisional))
            }
            .sidebarRowSurface(selected: isActive)
            .background(LayoutMarker(
                name: "sidebar-person-row", label: person.displayName, value: isActive ? "selected" : ""
            ))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(person.displayName)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PeopleText.rowLabel(person, provisional: provisional))
        .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : [.isButton])
    }
}

// MARK: - Barre de la vue d'une personne

/// « Personne : Camille · 6 photos sur 24 » et « Quitter la personne », même disposition que la barre
/// d'une collection.
struct PersonBar: View {
    @ObservedObject var model: AppModel
    let person: ActivePerson

    var body: some View {
        let text = PeopleText.bar(
            name: person.displayName, shown: model.displayedPhotoCount,
            total: model.libraryPhotoCount, partial: model.isFilterResultPartial
        )
        HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .accessibilityLabel(PeopleText.barAccessibility(
                    name: person.displayName, shown: model.displayedPhotoCount,
                    total: model.libraryPhotoCount, partial: model.isFilterResultPartial
                ))
            Button { model.leavePerson() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                    Text(PeopleText.leave)
                }
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .accessibilityLabel(L10n.text("PersonBar.quitterPersonne", person.displayName))
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(Theme.selectedRow.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }
}
