import CullingCore
import CullingMedia
import SwiftUI

/// Comparaison de deux photos (slice 010) : prend la place de la grille au centre ; la barre latérale et le panneau de
/// droite restent. Deux volets côte à côte, **un seul actif** (bordure **et** mot « Active », jamais la couleur seule).
/// La vue **montre** : elle ne juge, ne classe ni ne recommande aucune photo (FR-019).
struct PhotoComparison: View {
    @ObservedObject var model: AppModel
    @ObservedObject var comparison: CompareController
    let library: Bibliotheque

    /// Change quand l'état d'une photo ou du dossier change : les volets rechargent (idempotent sinon).
    private var syncKey: String {
        let states = ViewerPane.allCases.map { pane -> String in
            let photo = model.photo(withID: comparison.photoID(of: pane))
            return "\(photo?.id ?? -1)-\(photo?.state.rawValue ?? "")-\(photo?.byteSize ?? 0)-\(photo?.modifiedAt.timeIntervalSince1970 ?? 0)"
        }
        return states.joined(separator: "|") + "-\(library.state.rawValue)-\(model.selectedRoot?.path ?? "")"
    }

    var body: some View {
        VStack(spacing: 0) {
            ComparisonBar(model: model, comparison: comparison)
            Rectangle().fill(Theme.separator).frame(height: 1)
            HStack(spacing: 0) {
                ComparisonPane(model: model, comparison: comparison, viewer: comparison.left, pane: .left)
                Rectangle().fill(Theme.separator).frame(width: 1)
                ComparisonPane(model: model, comparison: comparison, viewer: comparison.right, pane: .right)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: syncKey) { model.syncComparison() }
    }
}

/// Barre du haut : retour à la grille, titre, aide. Le bouton ne prend pas le clavier.
private struct ComparisonBar: View {
    @ObservedObject var model: AppModel
    @ObservedObject var comparison: CompareController

    private var activeName: String {
        model.photo(withID: comparison.activePhotoID)?.fileName ?? ""
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                model.closeComparison()
            } label: {
                Label(CompareText.backToGrid, systemImage: "chevron.backward")
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .help(CompareText.backHelp)
            .accessibilityLabel(CompareText.backAccessibility(activeName: activeName))

            Text(CompareText.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(CompareText.help)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(CompareText.helpDetail)
            if let warning = model.technicalComparisonWarning() {
                Text(warning)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.toolbar)
    }
}

/// Un volet : en-tête (nom, position, Active, décision, niveau) et surface de dessin.
private struct ComparisonPane: View {
    @ObservedObject var model: AppModel
    @ObservedObject var comparison: CompareController
    @ObservedObject var viewer: ViewerController
    let pane: ViewerPane

    private var isActive: Bool { comparison.active == pane }
    private var photo: Photo? { model.photo(withID: viewer.photoID) }
    private var level: ViewerLevel { viewer.level }
    private var removed: Bool { comparison.isRemoved(pane) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                ViewerCanvas(
                    plan: viewer.plan,
                    focusToken: model.gridFocusToken,
                    description: accessibility,
                    onStep: { model.stepComparison($0) },
                    onClose: { model.closeComparison() },
                    onToggleActual: { viewer.toggleActual(aim: $0) },
                    onDecision: { model.decide($0) },
                    onRate: { model.rate($0) },
                    onZoneChange: { viewer.updateZone($0) },
                    isActive: isActive,
                    onCompare: { model.markOrCompare() },
                    onSwitchPane: { model.switchComparisonPane() },
                    onActivate: { model.activateComparisonPane(pane) }
                )
                ViewerPlaceholder(level: level)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            Rectangle()
                .strokeBorder(isActive ? Theme.peach : Color.clear, lineWidth: 2)
                .allowsHitTesting(false)
        )
    }

    private var title: String {
        guard let photo else { return "" }
        guard let place = model.comparisonPosition(of: pane) else { return photo.fileName }
        return ViewerText.nameAndPosition(name: photo.fileName, position: place.position, count: place.count)
    }

    private var decisionLabel: (symbol: String, text: String) {
        let action = viewer.photoID.flatMap { model.decisionState.decisions[$0]?.action } ?? .clear
        return (action.symbol, action.label)
    }

    private var accessibility: String {
        let place = model.comparisonPosition(of: pane)
        return CompareText.paneAccessibility(
            left: pane == .left, isActive: isActive, name: photo?.fileName ?? "", position: place?.position,
            count: place?.count ?? 0, decision: decisionLabel.text, indication: ViewerText.indication(for: level)
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if isActive {
                    Text(CompareText.activeLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.background)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.peach, in: Capsule())
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(-1)
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    Image(systemName: decisionLabel.symbol)
                    Text(decisionLabel.text)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    DecisionMarkStyle.decisionText(viewer.photoID.flatMap { model.decisionState.decisions[$0] })
                )
            }
            HStack(spacing: 6) {
                Image(systemName: level.isProblemLevel ? "exclamationmark.triangle" : "magnifyingglass")
                    .foregroundStyle(level.isProblemLevel ? Theme.peach : Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(removed ? CompareText.removedFromList : ViewerText.indication(for: level))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .help(ViewerText.help(for: level, imageFitsZone: viewer.imageFitsZone) ?? "")
                if let photo {
                    Text(model.technical.presentation(for: photo).summary)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                if let size = viewer.orientedSize {
                    Text(ViewerText.dimensions(width: size.width, height: size.height))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let notice = viewer.notice {
                    Text(notice)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.peach)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.toolbar)
    }
}

extension ViewerLevel {
    /// Le niveau est un échec ou un refus : le symbole d'avertissement s'affiche.
    var isProblemLevel: Bool {
        switch self {
        case .actualRefused, .actualRefusedBudget, .actualFailed, .unreadable, .unavailable, .gone: return true
        default: return false
        }
    }
}

/// Bandeau « photo à comparer » : grille et vue agrandie. Un texte, jamais une couleur seule.
struct CompareMarkBanner: View {
    @ObservedObject var model: AppModel
    let inViewer: Bool

    var body: some View {
        if let mark = model.viewerSession.compareMark {
            let photo = model.markedPhoto
            let unavailable = photo.map { $0.state != .present } ?? false
            let name = photo?.fileName ?? ""
            let text = inViewer
                ? CompareText.markBannerViewer(name: name, unavailable: unavailable)
                : CompareText.markBannerGrid(name: name, unavailable: unavailable)
            HStack(spacing: 8) {
                Image(systemName: "rectangle.split.2x1")
                    .foregroundStyle(Theme.peach)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .background(Theme.toolbar)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(text)
            .id(mark)
        }
    }
}
