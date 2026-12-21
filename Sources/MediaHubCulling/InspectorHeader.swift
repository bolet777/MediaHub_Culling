import CullingCore
import CullingMedia
import SwiftUI

/// Contour cuivre quand une commande de l'inspecteur a le focus du clavier (contracts/focus.md).
/// Le contrôle est atteignable par Tab ; l'état n'est pas porté par la seule couleur : il double le contour.
struct InspectorFocusRing: ViewModifier {
    var radius: CGFloat = 6
    var marker: String? = nil
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focused($focused)
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(Theme.copper, lineWidth: focused ? 1.5 : 0)
                    .allowsHitTesting(false)
            )
            .background {
                if let marker {
                    LayoutMarker(name: "\(marker)-focus", value: focused ? L10n.text("InspectorFocusRing.focused") : "")
                }
            }
    }
}

extension View {
    func inspectorFocusRing(radius: CGFloat = 6, marker: String? = nil) -> some View {
        modifier(InspectorFocusRing(radius: radius, marker: marker))
    }
}

extension AppModel {
    func inspectorContext(for photo: Photo) -> InspectorContext {
        let context = pairContext(for: photo.id)
        return .resolve(
            selectionCount: selectionCount,
            isCoupleEntry: context?.entry?.kind == .couple,
            linkedSeparated: context.map { $0.pair.separated && $0.pair.bothLinked } ?? false
        )
    }

    private func member(_ id: Int64?) -> Photo? {
        photo(withID: id)
    }

    func inspectorHeaderModel(photo: Photo, shown: Photo) -> InspectorHeaderModel {
        let context = inspectorContext(for: photo)
        let pairContext = pairContext(for: photo.id)
        let jpeg = member(pairContext?.pair.jpegAssetID)
        let dng = member(pairContext?.pair.dngAssetID)
        var header = InspectorHeaderModel(
            title: shown.fileName, badge: nil, filesLabel: nil, subtitle: nil, availabilityMessage: nil,
            fileDetails: [], menuActions: []
        )
        switch context {
        case .single:
            break
        case .group:
            header.title = photo.fileName
            header.subtitle = Self.groupSubtitle(selection: selectionCount, targets: actionTargetPhotoIDs().count)
            // Après « Afficher séparément », les deux fichiers restent sélectionnés : le regroupement doit rester
            // atteignable (comportement d'avant la slice).
            if let pair = pairContext?.pair, pair.separated, pair.bothLinked,
               Set(selection.order) == Set([pair.jpegAssetID, pair.dngAssetID].compactMap { $0 }) {
                header.menuActions = [.regroup]
            }
        case .couple:
            header.title = URL(fileURLWithPath: (jpeg ?? photo).fileName).deletingPathExtension().lastPathComponent
            header.badge = CoreModelL10n.capturePair(.badge)
            header.filesLabel = L10n.text("InspectorHeader.fileCount")
            header.fileDetails = [jpeg, dng].compactMap { $0 }.map(InspectorHeaderModel.detail(of:))
            header.menuActions = [.showSeparately]
        case .separatedMember:
            header.filesLabel = L10n.text("InspectorHeader.fileCountSeparated")
            header.fileDetails = [jpeg, dng].compactMap { $0 }.map(InspectorHeaderModel.detail(of:))
            header.menuActions = [.regroup]
        }
        if context == .couple || context == .separatedMember, let pair = pairContext?.pair {
            if pair.jpegAssetID == nil { header.availabilityMessage = CoreModelL10n.capturePair(.missingJPEG) }
            else if pair.dngAssetID == nil { header.availabilityMessage = CoreModelL10n.capturePair(.missingDNG) }
        }
        return header
    }

    static func groupSubtitle(selection: Int, targets: Int) -> String {
        if targets == selection {
            return L10n.text("InspectorHeader.groupSubtitle", L10n.number(selection))
        }
        return L10n.text("InspectorHeader.groupSubtitle.withFiles", L10n.number(selection), L10n.number(targets))
    }

    /// Sélecteur JPEG | DNG : seulement pour une entrée de couple groupé.
    func memberPickerState(photo: Photo) -> MemberPickerState? {
        guard inspectorContext(for: photo) == .couple, let pair = pairContext(for: photo.id)?.pair else { return nil }
        let consulted = consultedFile(forEntry: photo.id)
        return MemberPickerState(
            visible: true,
            consulted: consulted?.fileExtension.lowercased() == "dng" ? .dng : .jpeg,
            jpegAvailable: pair.jpegAssetID != nil, dngAvailable: pair.dngAssetID != nil
        )
    }

    func performHeaderAction(_ action: InspectorHeaderModel.MenuAction) {
        inspectorFocus.perform {
            switch action {
            case .showSeparately: showSeparately()
            case .regroup: regroup()
            }
        }
    }
}

/// En-tête de l'inspecteur : qui est la photo, une seule fois ; l'aperçu entier ; la ligne compacte du fichier consulté.
/// La boîte d'aperçu a la proportion 300 : 184 (maquette) et la largeur de la colonne : une référence de disposition,
/// jamais une largeur fixe.
struct InspectorHeader<Preview: View>: View {
    @ObservedObject var model: AppModel
    let header: InspectorHeaderModel
    let picker: MemberPickerState?
    let infoLine: String
    /// Slice 085 : ligne de coordonnées, `nil` sans position.
    var locationLine: PreviewLocationLine? = nil
    var openLocation: () -> Void = {}
    /// Slice 087 : « Photos du même lieu », rayon choisi dans le menu à côté de la ligne.
    var showSameLocation: (NearbyRadius) -> Void = { _ in }
    let contentSearchSupplement: String?
    let isGroup: Bool
    /// Ouvre le fichier montré dans l'application par défaut de macOS. `nil` : original hors d'atteinte, pas d'icône.
    var openOriginal: (() -> Void)? = nil
    @Binding var fileDetailsOpen: Bool
    @ViewBuilder var preview: () -> Preview

    static var previewRatio: CGFloat { 300.0 / 184.0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            titleRow
            if let subtitle = header.subtitle {
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(LayoutMarker(name: "inspector-header-subtitle", label: subtitle))
                    .accessibilityIdentifier("inspector-header-subtitle")
            }
            if header.badge != nil || header.filesLabel != nil { coupleRow }
            if fileDetailsOpen, !header.fileDetails.isEmpty { details }
            if let message = header.availabilityMessage {
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .background(LayoutMarker(name: "couple-missing", label: message))
                    .accessibilityIdentifier("couple-missing")
            }
            previewBox
            controlsRow
            if picker == nil { locationRow }
            if picker != nil {
                infoText
                locationRow
                if let supplement = contentSearchSupplement {
                    Text(supplement)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(LayoutMarker(name: "content-search-inspector-provenance", label: supplement))
                        .accessibilityIdentifier("content-search-inspector-provenance")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inspector-header")
    }

    private var titleRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(header.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .background(LayoutMarker(name: "inspector-header-title", label: header.title))
            if !header.menuActions.isEmpty { headerMenu }
        }
    }

    private var headerMenu: some View {
        Menu {
            ForEach(header.menuActions, id: \.self) { action in
                Button(action.title) { model.performHeaderAction(action) }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .frame(width: 32, height: 32)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .background(LayoutMarker(name: "inspector-header-menu", label: header.menuLabel))
        .accessibilityLabel(header.menuLabel)
        .accessibilityIdentifier("inspector-header-menu")
        .help(header.menuLabel)
    }

    private var coupleRow: some View {
        HStack(spacing: 8) {
            if let badge = header.badge {
                Text(badge)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.copper.opacity(0.22), in: Capsule())
                    .background(LayoutMarker(name: "couple-badge", label: badge))
                    .accessibilityIdentifier("couple-badge")
            }
            if let label = header.filesLabel {
                Button {
                    fileDetailsOpen.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text(label)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .rotationEffect(.degrees(fileDetailsOpen ? 90 : 0))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .inspectorFocusRing(radius: 4, marker: "couple-files")
                .accessibilityLabel(label)
                .accessibilityValue(fileDetailsOpen ? L10n.text("InspectorHeader.deplie") : L10n.text("InspectorHeader.replie"))
                .background(LayoutMarker(name: "couple-files", label: label, value: fileDetailsOpen ? L10n.text("InspectorHeader.deplie") : L10n.text("InspectorHeader.replie")))
                .accessibilityIdentifier("couple-files")
            }
            Spacer(minLength: 0)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(header.fileDetails, id: \.name) { file in
                Text(file.line)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .contain)
        .background(LayoutMarker(name: "couple-file-details", label: header.fileDetails.map(\.line).joined(separator: "\n")))
        .accessibilityIdentifier("couple-file-details")
    }

    private var previewBox: some View {
        preview()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(Self.previewRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .background(LayoutMarker(name: "preview-box"))
    }

    private var controlsRow: some View {
        HStack(spacing: 8) {
            if let picker {
                memberPicker(picker)
            } else {
                infoText
            }
            Spacer(minLength: 0)
            if let openOriginal { openOriginalButton(openOriginal) }
            enlargeButton
        }
    }

    private func openOriginalButton(_ open: @escaping () -> Void) -> some View {
        Button(action: open) {
            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .inspectorFocusRing(radius: 6, marker: "preview-open-original")
        .accessibilityLabel(OriginalFileText.open)
        .help(OriginalFileText.open)
        .background(LayoutMarker(name: "preview-open-original", label: OriginalFileText.open))
        .accessibilityIdentifier("preview-open-original")
    }

    private var infoText: some View {
        Text(infoLine)
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.textTertiary)
            .lineLimit(1)
            .truncationMode(.middle)
            .background(LayoutMarker(name: "preview-info-line", label: infoLine))
            .accessibilityIdentifier("preview-info-line")
    }

    /// Ligne de coordonnées, cliquable : ouvre Plans. Absente sans position, sans place réservée.
    @ViewBuilder private var locationRow: some View {
        if let line = locationLine {
            HStack(spacing: 6) {
                PreviewLocationButton(line: line, open: openLocation)
                PreviewSameLocationMenu(choose: showSameLocation)
            }
        }
    }

    private var enlargeButton: some View {
        let help = isGroup
            ? L10n.text("InspectorHeader.agrandirReduitSelectionPhotoPrincipale")
            : L10n.text("InspectorHeader.agrandirEspace")
        return Button {
            model.inspectorFocus.perform { model.openViewer() }
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .inspectorFocusRing(radius: 6, marker: "preview-open-viewer")
        .accessibilityLabel(L10n.text("InspectorHeader.agrandir"))
        .accessibilityHint(isGroup ? L10n.text("InspectorHeader.reduitSelectionPhotoPrincipale") : "")
        .help(help)
        .background(LayoutMarker(name: "preview-open-viewer", label: L10n.text("InspectorHeader.agrandir")))
        .accessibilityIdentifier("preview-open-viewer")
    }

    private func memberPicker(_ state: MemberPickerState) -> some View {
        HStack(spacing: 0) {
            segment("JPEG", label: CoreModelL10n.capturePair(.viewJPEG), id: "member-picker-jpeg",
                    selected: state.consulted == .jpeg, enabled: state.jpegAvailable) { model.consultJPEG() }
            segment("DNG", label: CoreModelL10n.capturePair(.viewDNG), id: "member-picker-dng",
                    selected: state.consulted == .dng, enabled: state.dngAvailable) { model.consultDNG() }
        }
        .padding(2)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("InspectorHeader.fichierConsulte"))
        .accessibilityValue(state.accessibleValue)
        .background(LayoutMarker(name: "member-picker", label: L10n.text("InspectorHeader.fichierConsulte"), value: state.accessibleValue))
        .accessibilityIdentifier("member-picker")
    }

    private func segment(
        _ title: String, label: String, id: String, selected: Bool, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button {
            model.inspectorFocus.perform(action)
        } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                .foregroundStyle(enabled ? Theme.textPrimary : Theme.textTertiary)
                .frame(minWidth: 52, minHeight: 32)
                .background(selected ? Theme.copper.opacity(0.3) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .inspectorFocusRing(radius: 6, marker: id)
        .accessibilityLabel(label)
        .accessibilityValue(selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .background(LayoutMarker(name: id, label: label, value: selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected, enabled: enabled))
        .accessibilityIdentifier(id)
    }
}

/// Slice 085 : la ligne de coordonnées (icône `mappin`, Q-C). Curseur « main » au survol, rendu si la ligne
/// disparaît sous la souris (changement de photo).
private struct PreviewLocationButton: View {
    let line: PreviewLocationLine
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 4) {
                Image(systemName: "mappin")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.terracotta)
                    .accessibilityHidden(true)
                Text(line.text)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .inspectorFocusRing(radius: 4)
        .onHover { inside in
            guard inside != hovering else { return }
            hovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .onDisappear {
            if hovering { NSCursor.pop() }
            hovering = false
        }
        .help(L10n.text("PreviewLocation.openInMaps"))
        .accessibilityLabel(line.accessibilityLabel)
        .background(LayoutMarker(name: "preview-location-line", label: line.text))
        .accessibilityIdentifier("preview-location-line")
    }
}
