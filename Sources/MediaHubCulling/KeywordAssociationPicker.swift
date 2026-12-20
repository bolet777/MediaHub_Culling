import CullingCore
import SwiftUI

/// Menu d'ajout de mots-clés (slice 098). Recherche fixe en tête, résultats défilants de hauteur bornée.
/// Il reste ouvert entre plusieurs choix et garde sa recherche. `SelecteurMotsCles.isOpen`, `SelecteurMotsCles.query`.
/// Les lignes et la navigation sont calculées par `KeywordPickerList` ; la vue ne fait que les montrer.
struct KeywordAssociationPicker: View {
    @ObservedObject var model: AppModel
    /// Lu une fois par la section : couverture de la cible pour les coches.
    let section: KeywordSectionState
    @State private var highlighted: String?

    static let maxListHeight: CGFloat = 228
    static let singleLineRowHeight: CGFloat = 28
    static let twoLineRowHeight: CGFloat = 38
    static let rowSpacing: CGFloat = 2

    var body: some View {
        let list = KeywordPickerList(
            choices: model.keywordPickerChoices(), coverages: section.coverages, query: model.keywordPicker.query
        )
        VStack(alignment: .leading, spacing: 0) {
            KeywordPickerSearchField(
                text: Binding(get: { model.keywordPicker.query }, set: { model.keywordPicker.query = $0 }),
                placeholder: L10n.text("KeywordAssociationPicker.rechercherMotCle"),
                help: KeywordEditText.searchHelp,
                actions: KeywordPickerSearchActions(
                    move: { delta in highlighted = list.moved(from: highlighted, by: delta) },
                    submit: { if let row = list.submitted(highlighted: highlighted) { model.chooseKeywordPickerRow(row) } },
                    cancel: { model.closeKeywordPicker() },
                    undo: { model.undoKeywordEdit() },
                    redo: { model.redoKeywordEdit() }
                )
            )
            .padding(8)
            Rectangle()
                .fill(Theme.separator)
                .frame(height: 1)
                .padding(.horizontal, 8)
                .accessibilityHidden(true)
            results(list)
            if let notice = model.keywordPicker.notice {
                Text(notice)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                    .accessibilityLabel(notice)
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.separator, lineWidth: 1).allowsHitTesting(false))
        .onChange(of: model.keywordPicker.query) { _, query in
            highlighted = list.defaultHighlight(query: query)
        }
        .background(LayoutMarker(name: "inspector-keyword-picker", label: L10n.text("KeywordAssociationPicker.ajouterMotCle")))
    }

    @ViewBuilder
    private func results(_ list: KeywordPickerList) -> some View {
        if list.rows.isEmpty {
            Text(model.keywordPicker.query.isEmpty ? KeywordEditText.emptyLibrary : KeywordEditText.noMatch)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: Self.rowSpacing) {
                        ForEach(list.rows) { row in
                            rowView(row).id(row.id)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.automatic)
                .frame(height: Self.listHeight(list))
                .onChange(of: highlighted) { _, id in
                    guard let id else { return }
                    proxy.scrollTo(id)
                }
            }
        }
    }

    static func listHeight(_ list: KeywordPickerList) -> CGFloat {
        let rows = list.rows.map { $0.parent == nil ? singleLineRowHeight : twoLineRowHeight }
        let content = rows.reduce(0, +) + rowSpacing * CGFloat(max(rows.count - 1, 0)) + 8
        return min(content, maxListHeight)
    }

    private func rowView(_ row: KeywordPickerList.Row) -> some View {
        let isHighlighted = highlighted == row.id
        return Button {
            highlighted = row.id
            model.chooseKeywordPickerRow(row)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title(row))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let parent = row.parent {
                        Text(parent)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                }
                Spacer(minLength: 6)
                mark(row.mark, highlighted: isHighlighted)
            }
            .padding(.horizontal, 8)
            .frame(height: row.parent == nil ? Self.singleLineRowHeight : Self.twoLineRowHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHighlighted ? Theme.selectedRow : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { inside in
            if inside { highlighted = row.id }
        }
        .help(help(row))
        .accessibilityLabel(label(row))
        .accessibilityHint(row.isActionable ? help(row) : "")
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .background(LayoutMarker(name: "inspector-keyword-choice", label: label(row)))
    }

    private func title(_ row: KeywordPickerList.Row) -> String {
        if case let .create(name) = row.kind { return L10n.text("KeywordAssociationPicker.creer", name) }
        return row.name
    }

    @ViewBuilder
    private func mark(_ mark: KeywordPickerList.Mark, highlighted: Bool) -> some View {
        switch mark {
        case .add:
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(highlighted ? Theme.peach : Theme.textSecondary)
                .accessibilityHidden(true)
        case .partial:
            Image(systemName: "minus")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.copper)
                .frame(width: 15, height: 15)
                .overlay(Circle().stroke(Theme.copper.opacity(0.7), lineWidth: 1))
                .accessibilityHidden(true)
        case .common:
            Image(systemName: "checkmark")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.copper)
                .accessibilityHidden(true)
        }
    }

    private func help(_ row: KeywordPickerList.Row) -> String {
        switch row.mark {
        case .add: return KeywordEditText.addHelp
        case .partial: return KeywordEditText.partialHelp
        case .common: return KeywordEditText.commonHelp
        }
    }

    private func label(_ row: KeywordPickerList.Row) -> String {
        switch row.kind {
        case .create: return title(row)
        case let .keyword(keyword):
            switch row.mark {
            case .common: return L10n.text("KeywordAssociationPicker.dejaAssocieTouteSelection", keyword.displayText)
            case .partial: return L10n.text("KeywordAssociationPicker.associePartieSelection", keyword.displayText)
            case .add: return keyword.displayText
            }
        }
    }
}
