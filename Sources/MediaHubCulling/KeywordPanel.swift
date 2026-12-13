import AppKit
import CullingCore
import SwiftUI

/// Bloc « Mots-clés » de l'inspecteur. Lecture seule : pas de bouton d'ajout.
/// Une pastille filtre la grille. « +N » déplie, sans filtrer.
struct KeywordPanel: View {
    @ObservedObject var model: AppModel
    @Binding var isOpen: Bool

    private var info: PhotoKeywordInfo {
        if model.actionTargetPhotoIDs().count < 2 { return model.selectedKeywordInfo }
        return PhotoKeywordInfo(
            state: model.sectionKeywords().isEmpty ? model.selectedKeywordInfo.state : .withKeywords,
            keywords: model.sectionKeywords(),
            notices: model.selectedKeywordInfo.notices,
            anomalies: model.selectedKeywordInfo.anomalies
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InspectorLine(title: L10n.text("KeywordPanel.motsCles"), marker: "keywords", isOpen: isOpen, toggle: { isOpen.toggle() }) {
                if isOpen {
                    EmptyView()
                } else {
                    closedSummary
                }
            } counter: {
                EmptyView()
            } trailing: {
                addButton
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 8) {
                    content
                    notices
                }
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
            if model.keywordPickerOpen {
                KeywordAssociationPicker(model: model)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var addButton: some View {
        if model.selectionCount > 0 {
            InspectorPlusButton(
                accessibilityLabel: L10n.text("KeywordPanel.ajouterMotCle"),
                help: L10n.text("KeywordPanel.ajouterMotClePhotosSelectionnees"),
                marker: "inspector-keyword-add",
                action: model.toggleKeywordPicker
            )
        }
    }

    @ViewBuilder
    private var closedSummary: some View {
        switch InspectorHeaderRules.keywords(
            state: info.state, incomplete: info.isPotentiallyIncomplete, count: info.keywords.count
        ) {
        case .pills:
            HStack(spacing: 6) {
                KeywordSummaryLine(
                    keywords: info.keywords,
                    partialKeys: Set(model.sectionPresences().filter { $0.coverage == .partial }.map(\.pathKey))
                ) { keyword in
                    model.applyKeywordFilter(pathKey: keyword.pathKey, components: keyword.components)
                } onOverflow: {
                    isOpen = true
                }
                if warning.visible {
                    warningMark
                }
            }
        case .empty:
            EmptyView()
        case .status:
            let text = Self.statusText(info, indexing: model.keywordIndexing, discovering: model.discovery)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .background(LayoutMarker(name: "inspector-status-keywords", label: text))
        }
    }

    private var warning: MarqueAvertissement {
        MarqueAvertissement.make(
            showingSummary: true, notices: info.notices.count, anomalies: info.anomalies
        )
    }

    private var warningMark: some View {
        let text = info.notices.first.map(Self.noticeText)
            ?? (info.anomalies > 0 ? Self.anomalyText(info.anomalies) : "")
        return Image(systemName: info.isPotentiallyIncomplete || info.anomalies > 0 ? "exclamationmark.triangle" : "info.circle")
            .font(.system(size: 11))
            .foregroundStyle(Theme.copper)
            .frame(width: 16, height: 28)
            .accessibilityLabel(text)
            .background(LayoutMarker(name: "inspector-warning-keywords", label: text))
    }

    @ViewBuilder
    private var content: some View {
        switch info.state {
        case .pending, .noKeyword, .unread:
            let text = Self.statusText(info, indexing: model.keywordIndexing, discovering: model.discovery)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .background(LayoutMarker(name: "inspector-open-keywords", label: text))
        case .withKeywords:
            ChipFlow(spacing: 6) {
                ForEach(info.keywords) { keyword in
                    keywordChip(keyword)
                }
            }
        }
    }

    @ViewBuilder
    private var notices: some View {
        ForEach(Array(info.notices.enumerated()), id: \.offset) { _, notice in
            if notice == .iptcNotRead {
                limitRow(Self.noticeText(notice))
            } else {
                noticeRow(Self.noticeText(notice))
            }
        }
        if info.anomalies > 0 {
            noticeRow(Self.anomalyText(info.anomalies))
        }
    }

    private func keywordChip(_ keyword: PhotoKeyword) -> some View {
        Button {
            model.applyKeywordFilter(pathKey: keyword.pathKey, components: keyword.components)
        } label: {
            Text(keyword.displayText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(partial(keyword) ? Color.clear : Theme.card, in: Capsule())
                .overlay(Capsule().stroke(partial(keyword) ? Theme.copper : Theme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(L10n.text("KeywordPanel.chipHelp", keyword.displayText, KeywordFilterText.sourceLabel(keyword.sources)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(partial(keyword) ? L10n.text("KeywordPanel.partialCoverage", KeywordFilterText.panelRowLabel(keyword)) : KeywordFilterText.panelRowLabel(keyword))
        .accessibilityHint(L10n.text("KeywordPanel.filterHint"))
        .accessibilityAddTraits(.isButton)
    }

    private func partial(_ keyword: PhotoKeyword) -> Bool {
        model.sectionPresences().first { $0.pathKey == keyword.pathKey }?.coverage == .partial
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
        .accessibilityLabel(L10n.text("KeywordPanel.avertissement", text))
    }

    static func statusText(
        _ info: PhotoKeywordInfo, indexing: KeywordIndexingStatus, discovering: DiscoveryStatus = .idle
    ) -> String {
        switch info.state {
        case .withKeywords: return ""
        case .noKeyword:
            return info.isPotentiallyIncomplete ? L10n.text("KeywordPanel.aucunMotCleLu") : L10n.text("KeywordPanel.aucunMotCle")
        case .unread: return L10n.text("KeywordPanel.motsClesNonLus")
        case .pending:
            if case .running = indexing { return L10n.text("KeywordPanel.lectureMotsClesCours") }
            if case .running = discovering { return L10n.text("KeywordPanel.lectureMotsClesVenir") }
            return L10n.text("KeywordPanel.motsClesPasEncoreLus")
        }
    }

    static func noticeText(_ notice: KeywordNotice) -> String {
        switch notice {
        case let .sidecarUnreadable(name):
            return L10n.text("KeywordPanel.sidecarEstIllisibleSesMotsCles", name)
        case let .sidecarAmbiguous(name):
            return L10n.text("KeywordPanel.sidecarPourraitConcernerPlusieursPhotosDossier", name)
        case let .sidecarSuperseded(name):
            return L10n.text("KeywordPanel.sidecarEstEcarteAutrePlusRecent", name)
        case .imageUnreadable:
            return L10n.text("KeywordPanel.imageNPasPuEtreLue")
        case .imageFormatUnsupported:
            return L10n.text("KeywordPanel.motsClesIntegresFormatGifWebp")
        case .iptcNotRead:
            return Self.iptcWarning
        }
    }

    static var iptcWarning: String { L10n.text("KeywordPanel.iptcWarning") }

    static func anomalyText(_ count: Int) -> String {
        if count == 0 { return L10n.text("KeywordPanel.anomalyText.zero", L10n.number(count)) }
        return L10n.plural("KeywordPanel.anomalyText", count: count, arguments: L10n.number(count))
    }
}

/// Pastilles fermées : une ligne, puis « +N » pour le reste. Le débordement ne filtre pas.
private struct KeywordSummaryLine: View {
    let keywords: [PhotoKeyword]
    var partialKeys: Set<String> = []
    var onSelect: (PhotoKeyword) -> Void
    var onOverflow: () -> Void

    var body: some View {
        GeometryReader { geo in
            let slot = max(geo.size.width, 1)
            let widths = keywords.map { Self.chipWidth($0.displayText, maxWidth: slot) }
            let fit = Self.fitted(widths: widths, slot: slot)
            let pillMax = fit.hiddenCount > 0
                ? max(slot - Self.overflowWidth(fit.hiddenCount) - 6, 28)
                : slot
            HStack(spacing: 6) {
                ForEach(Array(keywords.prefix(fit.visibleCount))) { keyword in
                    chip(keyword, maxWidth: pillMax)
                }
                if fit.hiddenCount > 0 {
                    InspectorTextHit(
                        title: L10n.text("KeywordPanel.overflowButton", L10n.number(fit.hiddenCount)),
                        accessibilityLabel: L10n.plural("KeywordPanel.overflowAccessibility", count: fit.hiddenCount, arguments: L10n.number(fit.hiddenCount)),
                        accessibilityHint: L10n.text("KeywordSummaryLine.deplieSection"),
                        marker: "inspector-overflow",
                        action: onOverflow
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
        }
        .frame(height: 28)
    }

    private func chip(_ keyword: PhotoKeyword, maxWidth: CGFloat) -> some View {
        Button {
            onSelect(keyword)
        } label: {
            Text(keyword.displayText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .frame(maxWidth: maxWidth, alignment: .leading)
                .background(partialKeys.contains(keyword.pathKey) ? Color.clear : Theme.card, in: Capsule())
                .overlay(Capsule().stroke(partialKeys.contains(keyword.pathKey) ? Theme.copper : Theme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(L10n.text("KeywordPanel.chipHelp", keyword.displayText, KeywordFilterText.sourceLabel(keyword.sources)))
        .accessibilityLabel(partialKeys.contains(keyword.pathKey) ? L10n.text("KeywordPanel.partialCoverage", KeywordFilterText.panelRowLabel(keyword)) : KeywordFilterText.panelRowLabel(keyword))
        .accessibilityHint(L10n.text("KeywordPanel.filterHint"))
        .background(LayoutMarker(name: "inspector-keyword-pill", label: keyword.displayText))
    }

    /// « +N » dépend du nombre caché, donc de la largeur du contrôle. Deux passages suffisent.
    private static func fitted(widths: [CGFloat], slot: CGFloat) -> ResumeMotsCles {
        var overflow = overflowWidth(max(widths.count - 1, 1))
        var fit = ResumeMotsCles.fit(widths: widths, slot: slot, spacing: 6, overflowWidth: { _ in overflow })
        for _ in 0..<3 {
            let refined = overflowWidth(max(fit.hiddenCount, 1))
            if abs(refined - overflow) < 0.5 { break }
            overflow = refined
            fit = ResumeMotsCles.fit(widths: widths, slot: slot, spacing: 6, overflowWidth: { _ in overflow })
        }
        return fit
    }

    private static func chipWidth(_ text: String, maxWidth: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let measured = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 18
        return min(maxWidth, measured)
    }

    private static func overflowWidth(_ hidden: Int) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let measured = ceil((L10n.text("KeywordPanel.overflowButton", L10n.number(hidden)) as NSString).size(withAttributes: [.font: font]).width) + 16
        return max(28, measured)
    }
}

/// Pastilles sur plusieurs lignes, dans la largeur du panneau.
private struct ChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 280
        let rows = rows(width: width, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        var index = 0
        for row in rows {
            var x = bounds.minX
            for size in row.sizes {
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(width: size.width, height: size.height)
                )
                x += size.width + spacing
                index += 1
            }
            y += row.height + spacing
        }
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [(sizes: [CGSize], height: CGFloat)] {
        var rows: [(sizes: [CGSize], height: CGFloat)] = []
        var sizes: [CGSize] = []
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width {
                size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
                size.width = min(size.width, width)
            }
            let next = rowWidth == 0 ? size.width : rowWidth + spacing + size.width
            if rowWidth > 0, next > width {
                rows.append((sizes, rowHeight))
                sizes = [size]
                rowWidth = size.width
                rowHeight = size.height
            } else {
                sizes.append(size)
                rowWidth = next
                rowHeight = max(rowHeight, size.height)
            }
        }
        if !sizes.isEmpty { rows.append((sizes, rowHeight)) }
        return rows
    }
}
