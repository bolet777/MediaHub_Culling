import AppKit
import CullingCore
import SwiftUI

/// Bloc « Personnes » de l'inspecteur. Lecture seule : pas de bouton pour associer une personne.
struct PersonPanel: View {
    @ObservedObject var model: AppModel
    @Binding var isOpen: Bool

    private var info: PhotoPeopleInfo { model.selectedPeopleInfo }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InspectorLine(title: PeopleText.panelTitle, marker: "people", isOpen: isOpen, toggle: { isOpen.toggle() }) {
                if isOpen {
                    openCount
                } else {
                    closedSummary
                }
            } trailing: {
                EmptyView()
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 8) {
                    content
                    extras
                }
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var openCount: some View {
        if case let .count(counter) = InspectorHeaderRules.people(
            state: info.state, namedCount: info.people.count, incomplete: info.isPotentiallyIncomplete
        ) {
            Text("\(counter.count)")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
                .background(LayoutMarker(name: "inspector-count-people", label: "\(counter.count)", value: "\(counter.count)"))
        }
    }

    @ViewBuilder
    private var closedSummary: some View {
        switch InspectorHeaderRules.people(
            state: info.state, namedCount: info.people.count, incomplete: info.isPotentiallyIncomplete
        ) {
        case let .count(counter):
            HStack(spacing: 6) {
                Text("\(counter.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .background(LayoutMarker(name: "inspector-count-people", label: "\(counter.count)", value: "\(counter.count)"))
                if warning.visible {
                    warningMark
                }
            }
        case .status:
            let text = PeopleText.status(info, indexing: model.keywordIndexing, discovering: model.discovery)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .background(LayoutMarker(name: "inspector-status-people", label: text))
        }
    }

    private var warning: MarqueAvertissement {
        let showing = if case .count = InspectorHeaderRules.people(
            state: info.state, namedCount: info.people.count, incomplete: info.isPotentiallyIncomplete
        ) { true } else { false }
        return MarqueAvertissement.make(
            showingSummary: showing, notices: info.notices.count,
            unnamedFaces: info.unnamedFaces, invalidRegions: info.invalidRegions
        )
    }

    private var warningMark: some View {
        let text = info.notices.first.map(PeopleText.notice)
            ?? (info.unnamedFaces > 0 ? PeopleText.unnamedFaces(info.unnamedFaces) : PeopleText.invalidRegions(info.invalidRegions))
        return Image(systemName: "exclamationmark.triangle")
            .font(.system(size: 11))
            .foregroundStyle(Theme.copper)
            .frame(width: 16, height: 28)
            .accessibilityLabel(text)
            .background(LayoutMarker(name: "inspector-warning-people", label: text))
    }

    @ViewBuilder
    private var content: some View {
        switch info.state {
        case .pending, .noPerson, .unread:
            let text = PeopleText.status(info, indexing: model.keywordIndexing, discovering: model.discovery)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .background(LayoutMarker(name: "inspector-open-people", label: text))
        case .withPeople:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(info.people) { person in
                    Button {
                        model.selectPerson(nameKey: person.nameKey, displayName: person.displayName)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(person.displayName)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(person.provenanceText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Copier le nom") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(person.displayName, forType: .string)
                        }
                    }
                    .help("\(person.displayName) : \(PeopleText.schemasText(person)). Afficher les photos de cette personne.")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(PeopleText.panelRowLabel(person))
                    .accessibilityHint("Affiche les photos de cette personne")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    @ViewBuilder
    private var extras: some View {
        if info.unnamedFaces > 0 {
            Text(PeopleText.unnamedFaces(info.unnamedFaces))
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if info.invalidRegions > 0 {
            Text(PeopleText.invalidRegions(info.invalidRegions))
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(Array(info.notices.enumerated()), id: \.offset) { _, notice in
            if PeopleText.isLimit(notice) {
                limitRow(PeopleText.notice(notice))
            } else {
                noticeRow(PeopleText.notice(notice))
            }
        }
    }

    private func noticeRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func limitRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avertissement. \(text)")
    }
}
