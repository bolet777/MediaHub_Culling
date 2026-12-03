import CullingCore
import SwiftUI

enum NoteFilterText {
    static func choiceTitle(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated: return "Sans note"
        case let .atLeast(stars):
            return stars == 1 ? "Au moins 1 étoile" : "Au moins \(stars) étoiles"
        case .review: return "À vérifier"
        }
    }

    static func choiceID(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated: return "note-choice-unrated"
        case let .atLeast(stars): return "note-choice-at-least-\(stars)"
        case .review: return "note-choice-review"
        }
    }

    static func bar(_ choice: NoteFilterChoice, shown: Int, total: Int) -> String {
        let number = total.formatted(.number.locale(Locale(identifier: "fr_FR")))
        return "Filtre : \(choiceTitle(choice)) · \(Format.photoCount(shown)) sur \(number)"
    }

    static func rowLabel(_ choice: NoteFilterChoice, count: Int) -> String {
        "\(choiceTitle(choice)), \(Format.photoCount(count))"
    }

    static func caption(_ note: DisplayedNote) -> String {
        switch note {
        case let .stars(_, provenance, differs, review):
            return join(provenance: provenance, differs: differs, review: review)
        case let .unrated(provenance, differs, review):
            return join(provenance: provenance, differs: differs, review: review, empty: "Sans note")
        case let .review(kind):
            return reviewTitle(kind)
        }
    }

    static func reviewTitle(_ kind: ReviewKind) -> String {
        switch kind {
        case .rejected: return "Rejet dans le fichier"
        case .invalid: return "Note invalide"
        case .contradictory: return "Notes contradictoires"
        case .unreadable: return "Lecture impossible"
        case .unsupported: return "Note intégrée non lue"
        }
    }

    private static func join(
        provenance: NoteProvenance, differs: Bool, review: ReviewKind?, empty: String = ""
    ) -> String {
        var parts: [String] = []
        if !empty.isEmpty { parts.append(empty) }
        switch provenance {
        case .none: break
        case .culling: parts.append("Culling")
        case .file: parts.append("Fichier")
        case .sidecar: parts.append("Sidecar")
        }
        if differs { parts.append("Différente du fichier") }
        if let review { parts.append(reviewTitle(review)) }
        return parts.isEmpty ? "Sans note" : parts.joined(separator: " · ")
    }
}

struct NoteFilterSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("NOTES")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .padding(.leading, 8)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows, id: \.title) { row in
                line(row.choice, count: row.count)
            }
        }
    }

    private var rows: [(choice: NoteFilterChoice, title: String, count: Int)] {
        let counts = model.noteFilterCounts
        return [
            (.unrated, "Sans note", counts.unrated),
            (.atLeast(1), "Au moins 1", counts.atLeast[1] ?? 0),
            (.atLeast(2), "Au moins 2", counts.atLeast[2] ?? 0),
            (.atLeast(3), "Au moins 3", counts.atLeast[3] ?? 0),
            (.atLeast(4), "Au moins 4", counts.atLeast[4] ?? 0),
            (.atLeast(5), "Au moins 5", counts.atLeast[5] ?? 0),
            (.review, "À vérifier", counts.review),
        ]
    }

    private func line(_ choice: NoteFilterChoice, count: Int) -> some View {
        let selected = model.activeNoteFilter == choice
        let title = NoteFilterText.choiceTitle(choice)
        return Button {
            model.applyNoteFilter(choice)
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                SidebarCount(text: Format.photoCount(count))
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .sidebarRowSurface(selected: selected)
        .background(LayoutMarker(
            name: NoteFilterText.choiceID(choice),
            label: NoteFilterText.rowLabel(choice, count: count),
            value: selected ? "selected" : ""
        ))
        .accessibilityLabel(NoteFilterText.rowLabel(choice, count: count))
        .accessibilityIdentifier(NoteFilterText.choiceID(choice))
        .help(title)
    }
}

struct NoteFilterBar: View {
    @ObservedObject var model: AppModel
    let choice: NoteFilterChoice

    var body: some View {
        HStack(spacing: 8) {
            Text(NoteFilterText.bar(choice, shown: model.displayedPhotoCount, total: model.libraryPhotoCount))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .background(LayoutMarker(
                    name: "note-filter-bar",
                    label: NoteFilterText.bar(choice, shown: model.displayedPhotoCount, total: model.libraryPhotoCount)
                ))
            Button {
                model.clearNoteFilter()
            } label: {
                Text("Retirer le filtre")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .background(LayoutMarker(name: "note-filter-clear", label: "Retirer le filtre"))
            .accessibilityIdentifier("note-filter-clear")
            .help("Retirer le filtre")
        }
    }
}
