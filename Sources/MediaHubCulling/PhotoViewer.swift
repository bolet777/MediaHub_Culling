import CullingCore
import CullingMedia
import SwiftUI

/// Vue agrandie (slice 009) : prend la place de la grille au centre de la fenêtre ; la barre latérale et le
/// panneau de droite restent. Une barre fine (nom, position, niveau, décision, retour) et la surface de dessin.
///
/// Ce que la vue **dit** est toujours ce qu'elle montre (`ViewerText`) : la vignette est « provisoire », l'image
/// ajustée « Ajusté : n % », et « 100 % » seulement pour une image décodée sans réduction, dessinée à zoom 1.
struct PhotoViewer: View {
    @ObservedObject var model: AppModel
    @ObservedObject var viewer: ViewerController
    let library: Bibliotheque

    /// Change quand l'état de la photo ou du dossier change : le contrôleur recharge (idempotent sinon).
    private var syncKey: String {
        let photo = model.selectedPhoto
        return "\(photo?.id ?? -1)-\(photo?.state.rawValue ?? "")-\(library.state.rawValue)-\(model.selectedRoot?.path ?? "")-\(photo?.byteSize ?? 0)-\(photo?.modifiedAt.timeIntervalSince1970 ?? 0)"
    }

    var body: some View {
        VStack(spacing: 0) {
            ViewerBar(model: model, viewer: viewer)
            Rectangle().fill(Theme.separator).frame(height: 1)
            ZStack {
                ViewerCanvas(
                    plan: viewer.plan,
                    focusToken: model.gridFocusToken,
                    description: accessibilityDescription,
                    onStep: { model.stepViewer($0) },
                    onClose: { model.closeViewer() },
                    onToggleActual: { viewer.toggleActual(aim: $0) },
                    onDecision: { model.decide($0) },
                    onRate: { model.rate($0) },
                    onZoneChange: { viewer.updateZone($0) },
                    onCommitDisplayZoom: { viewer.commitDisplayZoom($0) },
                    onCompare: { model.markOrCompare() }
                )
                ViewerPlaceholder(level: viewer.level)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .task(id: syncKey) { model.syncViewer() }
    }

    private var accessibilityDescription: String {
        guard let photo = model.selectedPhoto, let place = model.viewerPosition else { return "" }
        let title = ViewerText.nameAndPosition(name: photo.fileName, position: place.position, count: place.count)
        return title + ". " + ViewerText.indication(for: viewer.level)
    }
}

/// Message au centre quand il n'y a pas d'image à montrer (illisible, indisponible, disparue) ou qu'elle charge.
struct ViewerPlaceholder: View {
    let level: ViewerLevel

    var body: some View {
        switch level {
        case .unreadable:
            card(symbol: "exclamationmark.triangle", title: ViewerText.unreadableTitle, detail: ViewerText.unreadableDetail)
        case let .unavailable(denied):
            card(
                symbol: "externaldrive.badge.xmark", title: ViewerText.unavailableTitle,
                detail: denied ? ViewerText.unavailableDenied : ViewerText.unavailableAbsent
            )
        case .gone:
            card(symbol: "questionmark.folder", title: ViewerText.goneMessage, detail: nil)
        case .loading:
            ProgressView().controlSize(.regular).tint(Theme.peach)
        default:
            EmptyView()
        }
    }

    private func card(symbol: String, title: String, detail: String?) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.copper)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
        }
        .padding(24)
        .background(Theme.background.opacity(0.88), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// Barre fine : retour, nom et position, décision ; puis niveau d'image, dimensions et message de Z.
struct ViewerBar: View {
    @ObservedObject var model: AppModel
    @ObservedObject var viewer: ViewerController

    private var level: ViewerLevel { viewer.level }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Button {
                    model.closeViewer()
                } label: {
                    Label(ViewerText.backToGrid, systemImage: "chevron.backward")
                }
                .buttonStyle(QuietButtonStyle())
                .focusable(false)
                .background(LayoutMarker(name: "viewer-back"))
                .help(CompareText.backHelp)
                .accessibilityLabel(backAccessibility)

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(-1)
                    .background(LayoutMarker(name: "viewer-title"))
                Spacer(minLength: 8)
                decisionChip
                    .background(LayoutMarker(name: "viewer-decision"))
            }
            HStack(spacing: 8) {
                Image(systemName: symbol(for: level))
                    .foregroundStyle(level.isProblem ? Theme.peach : Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(ViewerText.indication(for: level))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .background(LayoutMarker(name: "viewer-zoom"))
                    .help(help)
                if let size = viewer.orientedSize {
                    Text(ViewerText.dimensions(width: size.width, height: size.height))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let notice = viewer.notice {
                    Text(notice)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.peach)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            if let line = helpLine {
                Text(line)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(help)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.toolbar)
        .background(LayoutMarker(name: "viewer-bar"))
        .accessibilityIdentifier("viewer-bar")
    }

    private var title: String {
        guard let photo = model.selectedPhoto, let place = model.viewerPosition else { return "" }
        return ViewerText.nameAndPosition(name: photo.fileName, position: place.position, count: place.count)
    }

    private var backAccessibility: String {
        guard let place = model.viewerPosition else { return ViewerText.backToGrid }
        return ViewerText.backAccessibility(position: place.position, count: place.count)
    }

    /// Ligne d'aide sous la barre : ce que le niveau affiché veut dire (ajusté ou 100 % seulement ; les états
    /// d'échec se disent déjà au centre de la vue).
    private var helpLine: String? {
        switch level {
        case .fitted, .scaled, .actual: return ViewerText.help(for: level, imageFitsZone: viewer.imageFitsZone)
        default: return nil
        }
    }

    /// Info-bulle : l'aide du niveau, plus l'aide d'échelle à 100 %.
    private var help: String {
        var parts: [String] = []
        if let text = ViewerText.help(for: level, imageFitsZone: viewer.imageFitsZone) { parts.append(text) }
        if case .actual = level { parts.append(ViewerText.scaleHelp) }
        return parts.joined(separator: "\n")
    }

    private var decisionChip: some View {
        let action = model.selectedDecision?.action ?? .clear
        return HStack(spacing: 5) {
            Image(systemName: action.symbol)
            Text(action.label)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DecisionMarkStyle.decisionText(model.selectedDecision))
    }

    private func symbol(for level: ViewerLevel) -> String {
        switch level {
        case .loading, .loadingFull: return "clock"
        case .provisional: return "photo"
        case .fitted: return "arrow.down.right.and.arrow.up.left"
        case .scaled: return "arrow.up.left.and.arrow.down.right"
        case .actual: return "magnifyingglass"
        case .actualRefused, .actualRefusedBudget, .actualFailed, .unreadable, .gone: return "exclamationmark.triangle"
        case .unavailable: return "externaldrive.badge.xmark"
        }
    }
}

private extension ViewerLevel {
    var isProblem: Bool {
        switch self {
        case .actualRefused, .actualRefusedBudget, .actualFailed, .unreadable, .unavailable, .gone: return true
        default: return false
        }
    }
}
