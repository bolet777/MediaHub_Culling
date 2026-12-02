import CullingCore
import SwiftUI

/// Textes de la section « PERSONNES », de la barre de la vue d'une personne et du bloc de la photo
/// (`specs/006-people-from-metadata/contracts/personnes-affichage.md`). Purs, donc testables sans fenêtre.
///
/// Vocabulaire : on dit « personne » mais **jamais** « identifiée », « reconnue » ni « même personne » :
/// une ligne est **un nom inscrit dans les fichiers**.
enum PeopleText {
    static let sectionTitle = "PERSONNES"
    static let sectionHelp = "Noms inscrits dans les fichiers (zones de visage, personnes représentées). Des personnes de même nom y sont réunies. GIF et WebP : seuls les sidecars sont lus."
    static let reading = "Lecture des fichiers…"
    static let none = "Aucune personne inscrite dans les fichiers."
    static let leave = "Quitter la personne"
    static let lessPeople = "Moins de personnes"
    static let noPhoto = "Aucune photo de la bibliothèque ne porte plus ce nom."
    /// Texte exact demandé : une limite connue de la lecture, jamais « aucune personne » ni « visages sans nom ».
    static let incomplete = "Lecture des noms de personnes potentiellement incomplète"

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fr_FR")))
    }

    static func allPeople(_ count: Int) -> String { "Toutes les personnes (\(number(count)))" }

    /// Nombre à droite de la ligne ; « 6… » tant qu'il peut changer.
    static func count(_ count: Int, provisional: Bool) -> String { number(count) + (provisional ? "…" : "") }

    /// « Personne Camille, 6 photos » ; « nombre provisoire » pendant la lecture.
    static func rowLabel(_ person: LibraryPerson, provisional: Bool) -> String {
        "Personne \(person.displayName), " + (provisional ? "nombre provisoire" : Format.photoCount(person.photoCount))
    }

    /// « 3 photos : personnes non lues. »
    static func unreadLine(_ photos: Int) -> String { "\(Format.photoCount(photos)) : personnes non lues." }

    /// « Lecture des noms de personnes potentiellement incomplète (2 photos). »
    static func incompleteLine(_ photos: Int) -> String { "\(incomplete) (\(Format.photoCount(photos)))." }

    /// « Personne : Camille · 6 photos sur 24 » (+ mention de lecture en cours).
    static func bar(name: String, shown: Int, total: Int, partial: Bool) -> String {
        var text = "Personne : \(name) · \(Format.photoCount(shown)) sur \(number(total))"
        if partial { text += " · résultat partiel, lecture en cours" }
        return text
    }

    static func barAccessibility(name: String, shown: Int, total: Int, partial: Bool) -> String {
        "\(bar(name: name, shown: shown, total: total, partial: partial)). Personne \(name), nom inscrit dans les fichiers. Des personnes de même nom y sont réunies."
    }

    static func announcement(name: String, shown: Int, total: Int) -> String {
        "Personne \(name). \(Format.photoCount(shown)) sur \(number(total))."
    }

    static func leftAnnouncement(total: Int) -> String { "Personne quittée. \(Format.photoCount(total))." }

    // MARK: - Bloc de la photo

    static let panelTitle = "Personnes"

    static func unnamedFaces(_ count: Int) -> String { count == 1 ? "1 visage sans nom" : "\(number(count)) visages sans nom" }

    static func invalidRegions(_ count: Int) -> String {
        count == 1 ? "1 zone de géométrie invalide" : "\(number(count)) zones de géométrie invalide"
    }

    /// Libellé d'une ligne du bloc : « Personne Camille, provenance image, zone de visage ».
    static func panelRowLabel(_ person: PhotoPerson) -> String {
        "Personne \(person.displayName), provenance \(person.provenanceText.replacingOccurrences(of: " · ", with: ", "))"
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
        case .noPerson: return info.isPotentiallyIncomplete ? "Aucune personne lue" : "Aucune personne inscrite"
        case .unread: return "Personnes non lues"
        case .pending:
            if case .running = indexing { return "Lecture des personnes en cours…" }
            if case .running = discovering { return "Lecture des personnes à venir…" }
            return "Personnes pas encore lues"
        }
    }

    static func notice(_ notice: PeopleNotice) -> String {
        switch notice {
        case let .sidecarUnreadable(name):
            return "Le sidecar « \(name) » est illisible : ses personnes ne sont pas retenues."
        case .imageUnreadable:
            return "L'image n'a pas pu être lue : ses personnes intégrées ne sont pas affichées."
        case .imageFormatUnsupported:
            return "Les personnes intégrées à ce format (GIF, WebP) ne sont pas lues. Seul un sidecar l'est."
        case .namesPotentiallyIncomplete(.regionsNotInterpreted):
            return "\(incomplete) : des zones de visage sont présentes mais n'ont pas pu être interprétées."
        case .namesPotentiallyIncomplete(.mwgNamesUnsupported):
            return "\(incomplete) : les noms des régions MWG de ce format (HEIC, HEIF) ne sont pas pris en charge. Les noms des autres structures, et ceux d'un sidecar, sont lus."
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

    var body: some View {
        let rows = model.visiblePeopleRows
        VStack(alignment: .leading, spacing: 2) {
            Text(PeopleText.sectionTitle)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.textTertiary)
                .padding(.horizontal, 8)
                .padding(.top, 16)
                .padding(.bottom, 4)
                .help(PeopleText.sectionHelp)
                .accessibilityAddTraits(.isHeader)

            if rows.isEmpty {
                Text(model.arePeopleCountsProvisional ? PeopleText.reading : PeopleText.none)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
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
                    Button { model.togglePeopleList() } label: {
                        Text(model.isPeopleListExpanded ? PeopleText.lessPeople : PeopleText.allPeople(model.peopleRows.count))
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .accessibilityAddTraits(.isButton)
                }
            }
            if model.peopleReadLimits.photosUnread > 0 {
                limitLine(PeopleText.unreadLine(model.peopleReadLimits.photosUnread))
            }
            if model.peopleReadLimits.photosPotentiallyIncomplete > 0 {
                limitLine(PeopleText.incompleteLine(model.peopleReadLimits.photosPotentiallyIncomplete))
            }
        }
    }

    /// Une limite de lecture : pictogramme et texte, lisible sans couleur.
    private func limitLine(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avertissement. \(text)")
    }
}

struct PersonRowView: View {
    let person: LibraryPerson
    let isActive: Bool
    let provisional: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 8) {
                // Avatar neutre, identique pour tous : on ne montre aucun portrait.
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 15))
                    .frame(width: 18)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(person.displayName)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text(PeopleText.count(person.photoCount, provisional: provisional))
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(isActive ? Theme.selectedRow : Color.clear))
            .contentShape(Rectangle())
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
            .accessibilityLabel("Quitter la personne \(person.displayName)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(Theme.selectedRow.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }
}
