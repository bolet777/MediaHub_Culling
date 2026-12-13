import CullingCore
import SwiftUI

enum NoteFilterText {
    static func choiceTitle(_ choice: NoteFilterChoice) -> String {
        CoreModelL10n.filterStarsTitle(choice)
    }

    static func choiceID(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated: return "note-choice-unrated"
        case let .atLeast(stars): return "note-choice-at-least-\(stars)"
        case .review: return "note-choice-review"
        }
    }

    static func bar(_ choice: NoteFilterChoice, shown: Int, total: Int) -> String {
        let number = total.formatted(.number.locale(AppLocale.formatting))
        return L10n.text("NoteFilterText.filtreSur", choiceTitle(choice), Format.photoCount(shown), number)
    }

    static func rowLabel(_ choice: NoteFilterChoice, count: Int) -> String {
        L10n.text("NoteFilterText.formattedLabel", choiceTitle(choice), Format.photoCount(count))
    }

    static func caption(_ note: DisplayedNote) -> String {
        switch note {
        case let .stars(_, provenance, differs, review):
            return join(provenance: provenance, differs: differs, review: review)
        case let .unrated(provenance, differs, review):
            return join(provenance: provenance, differs: differs, review: review, empty: L10n.text("NoteFilterText.sansNote"))
        case let .review(kind):
            return reviewTitle(kind)
        }
    }

    static func reviewTitle(_ kind: ReviewKind) -> String {
        switch kind {
        case .rejected: return L10n.text("NoteFilterText.rejetDansFichier")
        case .invalid: return L10n.text("NoteFilterText.noteInvalide")
        case .contradictory: return L10n.text("NoteFilterText.notesContradictoires")
        case .unreadable: return L10n.text("NoteFilterText.lectureImpossible")
        case .unsupported: return L10n.text("NoteFilterText.noteIntegreeNonLue")
        }
    }

    private static func join(
        provenance: NoteProvenance, differs: Bool, review: ReviewKind?, empty: String = ""
    ) -> String {
        var parts: [String] = []
        if !empty.isEmpty { parts.append(empty) }
        switch provenance {
        case .none: break
        case .culling: parts.append(L10n.text("NoteFilterText.culling"))
        case .file: parts.append(L10n.text("NoteFilterText.fichier"))
        case .sidecar: parts.append(L10n.text("NoteFilterText.sidecar"))
        }
        if differs { parts.append(L10n.text("NoteFilterText.differenteFichier")) }
        if let review { parts.append(reviewTitle(review)) }
        return parts.isEmpty ? L10n.text("NoteFilterText.sansNote") : parts.joined(separator: " · ")
    }
}

/// Traduction visuelle d'une clé déjà calculée. La cellule ne décide pas la note.
enum NoteBand: Equatable {
    case stars(Int)
    case review

    enum Kind: Equatable {
        case stars
        case review
    }

    init(key: Int) {
        if key < 0 {
            self = .review
        } else {
            self = .stars(min(max(key, 0), 5))
        }
    }

    var kind: Kind {
        switch self {
        case .stars: return .stars
        case .review: return .review
        }
    }

    /// 0 à 5 pour des étoiles. Absent pour « À vérifier » : zéro n'est pas cet état.
    var filledCount: Int? {
        if case let .stars(count) = self { return count }
        return nil
    }

    var accessibilityLabel: String {
        switch self {
        case .review: return L10n.text("NoteBand.verifier")
        case .stars(0): return L10n.text("NoteBand.sansNote")
        case .stars(let count): return CoreModelL10n.ratingLabel(count)
        }
    }
}

/// Les sept choix du filtre déjà livré, dans l'ordre de la section « NOTES ».
enum StarFilterMenu {
    static let choices: [NoteFilterChoice] = [
        .unrated, .atLeast(1), .atLeast(2), .atLeast(3), .atLeast(4), .atLeast(5), .review,
    ]

    static func count(
        _ choice: NoteFilterChoice, in counts: (unrated: Int, atLeast: [Int: Int], review: Int)
    ) -> Int {
        switch choice {
        case .unrated: return counts.unrated
        case let .atLeast(stars): return counts.atLeast[stars] ?? 0
        case .review: return counts.review
        }
    }

    static func buttonTitle(_ choice: NoteFilterChoice?) -> String {
        choice.map(NoteFilterText.choiceTitle) ?? L10n.text("StarFilterMenu.etoiles")
    }
}

struct NoteFilterSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.text("NoteFilterSection.notes"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .padding(.leading, 8)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows, id: \.id) { row in
                line(row.choice, count: row.count)
            }
        }
    }

    private var rows: [(choice: NoteFilterChoice, id: String, count: Int)] {
        let counts = model.noteFilterCounts
        return StarFilterMenu.choices.map { choice in
            (choice, NoteFilterText.choiceID(choice), StarFilterMenu.count(choice, in: counts))
        }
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
                Text(L10n.text("NoteFilterBar.retirerFiltre"))
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .layoutPriority(1)
            .background(LayoutMarker(name: "note-filter-clear", label: L10n.text("NoteFilterBar.retirerFiltre")))
            .accessibilityIdentifier("note-filter-clear")
            .help(L10n.text("NoteFilterBar.retirerFiltre"))
        }
    }
}
