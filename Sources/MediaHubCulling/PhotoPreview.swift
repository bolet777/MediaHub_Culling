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
        }
    }

    /// Bibliothèque du catalogue, pas la copie prise quand la colonne est apparue.
    private var currentLibrary: Bibliotheque {
        if let live = model.selectedLibrary, live.id == library.id { return live }
        return library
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
        return model.photos.first { $0.id == anchoredPhoto.id } ?? anchoredPhoto
    }

    private var library: Bibliotheque {
        let id = anchoredLibrary.id
        if let live = model.selectedLibrary, live.id == id { return live }
        return model.libraries.first { $0.id == id } ?? anchoredLibrary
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

    var body: some View {
        // Défilement de repli : sur une fenêtre basse, le bloc de décision et
        // les détails restent atteignables au lieu d'être rognés.
        ScrollView(.vertical, showsIndicators: false) { content }
            .task(id: "\(shown.id)-\(effectiveState.rawValue)-\(library.state.rawValue)-\(model.selectedRoot?.path ?? "")-\(shown.byteSize)-\(shown.modifiedAt.timeIntervalSince1970)") {
                model.preview.show(photo: shown, library: library, root: model.selectedRoot)
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            imageArea
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(shown.fileName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Text(fileSummary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let context = model.pairContext(for: photo.id) {
                    CoupleCaptureSection(model: model, photo: photo, pair: context.pair, entry: context.entry)
                }
                if model.selectionCount >= 2 {
                    Text(GroupActionText.primaryTitle(fileName: photo.fileName))
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("primary-photo-title")
                }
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

            if model.actionTargetPhotoIDs().count >= 2 {
                GroupActionPanel(model: model)
            } else {
                DecisionPanel(model: model)
            }

            VStack(alignment: .leading, spacing: 0) {
                TechnicalReadingPanel(
                    model: model, photo: photo,
                    sectionOpen: $fold.technicalOpen, detailsOpen: $fold.calculationDetailsOpen
                )
                KeywordPanel(model: model, isOpen: $fold.keywordsOpen)
                if model.actionTargetPhotoIDs().count < 2 {
                    CollectionMembershipPanel(model: model, isOpen: $fold.collectionsOpen)
                }
                PersonPanel(model: model, isOpen: $fold.peopleOpen)
            }
            PreviewOptions(model: model, showsAdvance: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(
            name: "preview-effective-state",
            label: message ?? "",
            value: effectiveState.rawValue
        ))
    }

    /// Une seule ligne à la place du bloc Format / Taille / Modifiée.
    private var fileSummary: String {
        let date = shown.modifiedAt.formatted(
            .dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR"))
        )
        return "\(shown.fileExtension.uppercased()) · \(Format.bytes(shown.byteSize)) · \(date)"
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
            Text(effectiveState == .unavailable ? "Photo indisponible" : "Image illisible")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var message: String? {
        switch effectiveState {
        case .present:
            if case .failed = phase { return "Ce fichier ne peut pas être affiché. Il reste dans la liste." }
            return nil
        case .unreadable:
            return "Ce fichier a une extension prise en charge mais ImageIO n'y trouve pas d'image. Il est conservé dans la liste."
        case .unavailable:
            return library.state == .inaccessible
                ? "Photo indisponible : l'accès au dossier est refusé."
                : "Photo indisponible : le dossier est absent."
        }
    }

}

/// Réglages du panneau, sous les personnes. Le fonctionnement des cases ne change pas.
private struct PreviewOptions: View {
    @ObservedObject var model: AppModel
    var showsAdvance: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Options")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            if showsAdvance {
                DecisionAdvanceToggle(model: model)
            }
            TechnicalAutomaticToggle(model: model)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Indicateurs de la photo affichée. Les nombres ne décident pas et ne notent pas.
struct TechnicalReadingPanel: View {
    @ObservedObject var model: AppModel
    let photo: Photo
    @Binding var sectionOpen: Bool
    @Binding var detailsOpen: Bool

    var body: some View {
        let presentation = model.technicalPresentation(for: photo)
        VStack(alignment: .leading, spacing: 0) {
            InspectorLine(title: TechnicalCopy.title, marker: "technical", isOpen: sectionOpen, toggle: { sectionOpen.toggle() }) {
                EmptyView()
            } trailing: {
                EmptyView()
            }
            if sectionOpen {
                VStack(alignment: .leading, spacing: 8) {
                if presentation.notice != TechnicalCopy.waiting {
                    TechnicalReadingStatus(presentation: presentation)
                }
                if presentation.showsNumbers {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(presentation.rows.enumerated()), id: \.offset) { _, row in
                            TechnicalMeasureLine(row: row)
                        }
                        Text(TechnicalChipRules.disclaimer)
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
                        Text(TechnicalCopy.detailsTitle)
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
        .accessibilityLabel("\(row.label) : \(row.value)")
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

    /// « Non pris en charge » reste un état, pas une alerte.
    private var unsupported: Bool {
        [presentation.notice, presentation.noticeDetail]
            .compactMap { $0 }
            .joined(separator: " ")
            .localizedCaseInsensitiveContains("pris en charge")
    }
}

private struct TechnicalReadingProgress: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let job = model.technicalJob, job.phase == .running, job.libraryID == model.selectedLibrary?.id {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(TechnicalCopy.progress(done: job.done, total: job.assetIDs.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(TechnicalCopy.cancelAction) {
                    model.cancelTechnicalReading()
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
            get: { model.automaticTechnicalReading },
            set: { model.setAutomaticTechnicalReading($0) }
        )) {
            Text(TechnicalCopy.automaticToggle)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .focusable(false)
        .help(TechnicalCopy.automaticHelp)
        .background(LayoutMarker(
            name: "technical-reading-automatic",
            label: TechnicalCopy.automaticToggle,
            value: model.automaticTechnicalReading ? "oui" : "non"
        ))
        .accessibilityIdentifier("technical-reading-automatic")
    }
}

struct TechnicalReadingControls: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let action = model.technicalReadingAction()
        VStack(alignment: .leading, spacing: 8) {
            TechnicalReadingProgress(model: model)
            if let notice = model.technicalNotice {
                Text(notice)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.peach)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                model.requestTechnicalReading()
            } label: {
                Text(action.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(!action.isEnabled)
            .opacity(action.isEnabled ? 1 : 0.45)
            .accessibilityIdentifier("technical-reading-action")
            .background(LayoutMarker(name: "technical-reading-action", label: action.title))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Bandeau d'un couple : les deux fichiers, le fichier consulté, et les commandes.
private struct CoupleCaptureSection: View {
    @ObservedObject var model: AppModel
    let photo: Photo
    let pair: StoredCapturePair
    let entry: BrowseEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let missing {
                Text(missing)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .accessibilityIdentifier("couple-missing")
            }
            Text(memberLine)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("couple-members")
            Text(consultedLabel)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("couple-consulted")
            if entry?.kind == .couple {
                HStack(spacing: 8) {
                    Button(CapturePairText.viewJPEG) { model.consultJPEG() }
                        .accessibilityLabel(CapturePairText.viewJPEG)
                    Button(CapturePairText.viewDNG) { model.consultDNG() }
                        .accessibilityLabel(CapturePairText.viewDNG)
                    Button(CapturePairText.separate) { model.showSeparately() }
                        .accessibilityLabel(CapturePairText.separate)
                }
                .buttonStyle(QuietButtonStyle())
            } else if pair.separated, pair.bothLinked {
                Button(CapturePairText.regroup) { model.regroup() }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel(CapturePairText.regroup)
            }
            if let report = model.memberWriteReport, entry?.kind == .couple {
                Text(report)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("couple-write-report")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("couple-capture")
    }

    private var consultedLabel: String {
        guard entry?.kind == .couple else {
            return photo.fileExtension.lowercased() == "dng" ? CapturePairText.consultedDNG : CapturePairText.consultedJPEG
        }
        let file = model.consultedFile(forEntry: photo.id)
        return file?.fileExtension.lowercased() == "dng" ? CapturePairText.consultedDNG : CapturePairText.consultedJPEG
    }

    private var missing: String? {
        if pair.jpegAssetID == nil { return CapturePairText.missingJPEG }
        if pair.dngAssetID == nil { return CapturePairText.missingDNG }
        return nil
    }

    private var memberLine: String {
        "\(named(pair.jpegAssetID, fallback: "JPEG")) · \(named(pair.dngAssetID, fallback: "DNG"))"
    }

    private func named(_ id: Int64?, fallback: String) -> String {
        guard let id, let file = model.photos.first(where: { $0.id == id }) else { return fallback }
        return "\(file.fileName) · \(file.fileExtension.uppercased()) · \(availability(file.state))"
    }

    private func availability(_ state: PhotoState) -> String {
        switch state {
        case .present: return "présent"
        case .unreadable: return "illisible"
        case .unavailable: return "indisponible"
        }
    }
}
