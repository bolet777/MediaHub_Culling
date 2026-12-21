import CullingCore
import CullingMedia
import SwiftUI

/// Aperçu de la photo sélectionnée, avec son nom, le bloc « Votre décision »
/// (slice 002), les mots-clés lus (slice 003) et les personnes lues (slice 006), en lecture seule.
/// Le bloc de décision réserve une rangée de cinq étoiles : elle n'est pas une commande,
/// et aucune note n'est enregistrée. Ni reconnaissance, ni analyse.
struct PhotoPreview: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque
    /// Au-dessus de l'identité de la photo : changer de photo, ou masquer la colonne, ne referme pas les sections.
    @Binding var fold: EtatDepliage

    var body: some View {
        if let photo = model.selectedPhoto {
            let library = currentLibrary
            PreviewBody(model: model, library: library, photo: photo, fold: $fold)
                // La disponibilité fait partie de l'identité : le même fichier devenu
                // absent reconstruit le message d'erreur, sans changer de sélection.
                .id("\(photo.id)-\(photo.state.rawValue)-\(library.state.rawValue)")
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            InspectorEmptySelectionPlaceholder()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// Bibliothèque du catalogue, pas la copie prise quand la colonne est apparue.
    private var currentLibrary: Bibliotheque {
        if let live = model.selectedLibrary, live.id == library.id { return live }
        return library
    }
}

/// Colonne ouverte sans sélection (slice 058, « Cacher l'inspecteur sans sélection » décoché).
private struct InspectorEmptySelectionPlaceholder: View {
    private var message: String { L10n.text("NoteCompactPresentation.aucunePhotoSelectionnee") }

    var body: some View {
        Text(message)
            .font(.system(size: 13))
            .foregroundStyle(Theme.textSecondary)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(message)
            .background(LayoutMarker(name: "inspector-empty-selection", label: message))
    }
}

private struct PreviewBody: View {
    @ObservedObject var model: AppModel
    private let anchoredLibrary: Bibliotheque
    private let anchoredPhoto: Photo

    @ObservedObject private var controller: PreviewController
    @Binding var fold: EtatDepliage

    init(model: AppModel, library: Bibliotheque, photo: Photo, fold: Binding<EtatDepliage>) {
        self.model = model
        self.anchoredLibrary = library
        self.anchoredPhoto = photo
        self._fold = fold
        controller = model.preview
    }

    /// La sélection réelle du catalogue. Une photo devenue indisponible
    /// après l'ouverture de la colonne n'est pas une copie figée.
    private var photo: Photo {
        if let live = model.selectedPhoto, live.id == anchoredPhoto.id { return live }
        return model.photo(withID: anchoredPhoto.id) ?? anchoredPhoto
    }

    private var library: Bibliotheque {
        let id = anchoredLibrary.id
        if let live = model.selectedLibrary, live.id == id { return live }
        return model.libraryList.libraries.first { $0.id == id } ?? anchoredLibrary
    }

    /// Fichier consulté. L'identité de l'entrée reste `photo`.
    private var shown: Photo {
        model.consultedFile(forEntry: photo.id) ?? photo
    }

    private var effectiveState: PhotoState {
        PreviewController.effectiveState(of: shown, in: library)
    }

    /// Seule l'image de la photo affichée compte, jamais celle d'une sélection précédente.
    private var phase: PreviewController.Phase {
        controller.photoID == shown.id ? controller.phase : .loading
    }

    /// Hauteur occupée par l'inspecteur dans la fenêtre. Mesurée sans influencer la mise en page.
    @State private var availableHeight: CGFloat = 0
    /// Contenu visible en dessous duquel le pied défile avec le contenu au lieu de rester en bas (contracts/reglages.md).
    private static let minimumVisibleContent: CGFloat = 120
    private static let footerHeight: CGFloat = 48

    private var footerScrolls: Bool {
        availableHeight > 0 && availableHeight - Self.footerHeight < Self.minimumVisibleContent
    }

    var body: some View {
        // Défilement de repli : sur une fenêtre basse, le bloc de décision et les détails restent atteignables au
        // lieu d'être rognés. Le pied reste en bas, hors du défilement, sauf dans une fenêtre très basse.
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) { content }
            if !footerScrolls {
                Rectangle().fill(Theme.separator).frame(height: 1)
                InspectorFooter(model: model)
            }
        }
        .background(GeometryReader { proxy in
            Color.clear.preference(key: InspectorHeightKey.self, value: proxy.size.height)
        })
        .onPreferenceChange(InspectorHeightKey.self) { availableHeight = $0 }
        // Échap sur une commande de l'inspecteur rend le clavier à la grille (contracts/focus.md, F7).
        .onExitCommand { model.requestGridFocus() }
        .task(id: "\(shown.id)-\(effectiveState.rawValue)-\(library.state.rawValue)-\(model.selectedRoot?.path ?? "")-\(shown.byteSize)-\(shown.modifiedAt.timeIntervalSince1970)") {
            model.preview.show(photo: shown, library: library, root: model.selectedRoot, catalog: model.catalog)
        }
    }

    private var content: some View {
        let context = model.inspectorContext(for: photo)
        let usesGroupRules = model.actionTargetPhotoIDs().count >= 2
        return VStack(alignment: .leading, spacing: 12) {
            InspectorHeader(
                model: model,
                header: model.inspectorHeaderModel(photo: photo, shown: shown),
                picker: model.memberPickerState(photo: photo),
                infoLine: PreviewInfoLine.text(shown, capture: controller.photoID == shown.id ? controller.capture : nil),
                locationLine: PreviewLocationLine(controller.photoID == shown.id ? controller.location : nil),
                openLocation: { controller.openInMaps() },
                showSameLocation: { model.showPhotosOfSameLocation(radius: $0) },
                contentSearchSupplement: ContentSearchInspectorLine.text(
                    isContentSearchActive: model.isContentSearchActive,
                    browseEntries: model.browseEntries,
                    selectedPhotoID: photo.id
                ),
                isGroup: context == .group,
                openOriginal: model.originalFileURL(of: shown) == nil ? nil : { model.openOriginal(shown) },
                fileDetailsOpen: $fold.fileDetailsOpen
            ) {
                imageArea
            }

            if let message {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: effectiveState == .unreadable ? "exclamationmark.triangle" : "externaldrive.badge.xmark")
                        .foregroundStyle(Theme.peach)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            }

            if usesGroupRules {
                GroupActionPanel(model: model)
            } else {
                DecisionPanel(model: model)
            }

            // Ordre : Mots-clés, Collections, Personnes, Détails techniques.
            VStack(alignment: .leading, spacing: 0) {
                KeywordPanel(model: model, isOpen: $fold.keywordsOpen)
                CollectionMembershipPanel(model: model, isOpen: $fold.collectionsOpen, isGroup: context.usesGroupCollections)
                PersonPanel(model: model, isOpen: $fold.peopleOpen)
                TechnicalReadingPanel(
                    model: model, photo: photo,
                    sectionOpen: $fold.technicalOpen, detailsOpen: $fold.calculationDetailsOpen
                )
            }
            if footerScrolls {
                InspectorFooter(model: model)
                    .padding(.horizontal, -20)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(
            name: "preview-effective-state",
            label: message ?? "",
            value: effectiveState.rawValue
        ))
    }

    @ViewBuilder
    private var imageArea: some View {
        switch phase {
        case .empty:
            placeholder
        case .loading:
            if effectiveState == .present { ProgressView().controlSize(.small) } else { placeholder }
        case let .image(image):
            Image(decorative: image.cgImage, scale: 1)
                .resizable()
                .scaledToFit()
                // Jamais agrandie au-delà de sa taille.
                .frame(maxWidth: CGFloat(image.cgImage.width), maxHeight: CGFloat(image.cgImage.height))
                .opacity(effectiveState == .unavailable ? 0.4 : 1)
                .overlay {
                    if effectiveState == .unavailable {
                        Image(systemName: "externaldrive.badge.xmark")
                            .font(.system(size: 30))
                            .foregroundStyle(Theme.peach)
                    }
                }
        case .failed:
            placeholder
        }
    }

    private var placeholder: some View {
        VStack(spacing: 8) {
            Image(systemName: effectiveState == .unavailable ? "externaldrive.badge.xmark" : "exclamationmark.triangle")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.copper)
            Text(effectiveState == .unavailable ? ViewerText.unavailableTitle : ViewerText.unreadableTitle)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var message: String? {
        switch effectiveState {
        case .present:
            if case .failed = phase { return ViewerText.goneMessage }
            return nil
        case .unreadable:
            return ViewerText.unreadableDetail
        case .unavailable:
            return library.state == .inaccessible ? ViewerText.unavailableDenied : ViewerText.unavailableAbsent
        }
    }

}

private struct InspectorHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Indicateurs de la photo affichée. Les nombres ne décident pas et ne notent pas.
struct TechnicalReadingPanel: View {
    @ObservedObject var model: AppModel
    let photo: Photo
    @Binding var sectionOpen: Bool
    @Binding var detailsOpen: Bool

    var body: some View {
        let presentation = model.technical.presentation(for: photo)
        VStack(alignment: .leading, spacing: 0) {
            InspectorLine(title: TechnicalL10n.title, marker: "technical", isOpen: sectionOpen, toggle: { sectionOpen.toggle() }) {
                EmptyView()
            } counter: {
                EmptyView()
            } trailing: {
                EmptyView()
            }
            if sectionOpen {
                VStack(alignment: .leading, spacing: 8) {
                if presentation.notice != TechnicalL10n.waiting {
                    TechnicalReadingStatus(presentation: presentation)
                }
                if presentation.showsNumbers {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(presentation.rows.enumerated()), id: \.offset) { _, row in
                            TechnicalMeasureLine(row: row)
                        }
                        Text(L10n.text("TechnicalChip.disclaimer"))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if !presentation.details.isEmpty {
                    DisclosureGroup(isExpanded: $detailsOpen) {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(presentation.details.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(.top, 4)
                    } label: {
                        Text(TechnicalL10n.detailsTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.copper)
                    }
                    .tint(Theme.copper)
                    .accessibilityIdentifier("technical-reading-details")
                }
                TechnicalReadingControls(model: model)
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("technical-reading")
    }
}

/// Ligne compacte : icône cuivre, libellé, valeur. Pas de jauge et pas de pastille de qualité.
private struct TechnicalMeasureLine: View {
    let row: TechnicalMeasureRow

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: row.symbol)
                .font(.system(size: 12))
                .foregroundStyle(Theme.copper)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(row.label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            Text(row.value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Theme.copper.opacity(0.16), in: Capsule())
                .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Format.labelColon(row.label, row.value))
    }
}

private struct TechnicalReadingStatus: View {
    let presentation: TechnicalPresentation

    var body: some View {
        if let notice = presentation.notice {
            VStack(alignment: .leading, spacing: 2) {
                Text(notice)
                    .font(.system(size: 12, weight: presentation.noticeIsAlert && !unsupported ? .medium : .regular))
                    .foregroundStyle(unsupported ? Theme.textSecondary : (presentation.noticeIsAlert ? Theme.peach : Theme.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = presentation.noticeDetail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var unsupported: Bool {
        presentation.noticeMarksUnsupportedFormat
    }
}

private struct TechnicalReadingProgress: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let job = model.technical.job, job.phase == .running, job.libraryID == model.selectedLibrary?.id {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(TechnicalL10n.progress(done: job.done, total: job.assetIDs.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(TechnicalL10n.cancelAction) {
                    model.technical.cancel()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.copper)
            }
        }
    }
}

struct TechnicalAutomaticToggle: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Toggle(isOn: Binding(
            get: { model.presentation.automaticTechnicalReading },
            set: { value in model.inspectorFocus.performSetting { model.setAutomaticTechnicalReading(value) } }
        )) {
            Text(TechnicalL10n.automaticToggle)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .inspectorFocusRing(radius: 4, marker: "technical-reading-automatic")
        .help(TechnicalL10n.automaticHelp)
        .background(LayoutMarker(
            name: "technical-reading-automatic",
            label: TechnicalL10n.automaticToggle,
            value: model.presentation.automaticTechnicalReading ? "oui" : "non"
        ))
        .accessibilityIdentifier("technical-reading-automatic")
    }
}

struct TechnicalReadingControls: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let action = model.technical.action()
        VStack(alignment: .leading, spacing: 8) {
            TechnicalReadingProgress(model: model)
            if let notice = model.technical.notice {
                Text(notice)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.peach)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                model.technical.request()
            } label: {
                Text(TechnicalL10n.readingActionTitle(action))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(!action.isEnabled)
            .accessibilityIdentifier("technical-reading-action")
            .background(LayoutMarker(name: "technical-reading-action", label: TechnicalL10n.readingActionTitle(action)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
