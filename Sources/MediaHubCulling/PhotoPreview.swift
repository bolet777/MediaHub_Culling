import CullingCore
import CullingMedia
import SwiftUI

/// Aperçu de la photo sélectionnée, avec son nom, le bloc « Votre décision »
/// (slice 002), les mots-clés lus (slice 003) et les personnes lues (slice 006), en lecture seule.
/// Ni étoiles, ni reconnaissance, ni analyse.
struct PhotoPreview: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo = model.selectedPhoto {
                PreviewBody(model: model, library: library, photo: photo)
                    .id(photo.id)
            } else {
                MessageView(
                    symbol: "photo", title: "Aucune photo sélectionnée",
                    detail: "Sélectionnez une photo dans la grille pour la voir ici."
                )
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct PreviewBody: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque
    let photo: Photo

    @ObservedObject private var controller: PreviewController

    init(model: AppModel, library: Bibliotheque, photo: Photo) {
        self.model = model
        self.library = library
        self.photo = photo
        controller = model.preview
    }

    private var effectiveState: PhotoState {
        PreviewController.effectiveState(of: photo, in: library)
    }

    /// Seule l'image de la photo affichée compte, jamais celle d'une sélection précédente.
    private var phase: PreviewController.Phase {
        controller.photoID == photo.id ? controller.phase : .loading
    }

    var body: some View {
        // Défilement de repli : sur une fenêtre basse, le bloc de décision et
        // les détails restent atteignables au lieu d'être rognés.
        ScrollView(.vertical, showsIndicators: false) { content }
            .task(id: "\(photo.id)-\(effectiveState.rawValue)-\(library.state.rawValue)-\(model.selectedRoot?.path ?? "")") {
                model.preview.show(photo: photo, library: library, root: model.selectedRoot)
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.selectionCount >= 2 {
                GroupActionPanel(model: model)
                Text(GroupActionText.primaryTitle(fileName: photo.fileName))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .accessibilityIdentifier("primary-photo-title")
            } else {
                Text("Aperçu")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }

            imageArea
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(photo.fileName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                if !photo.relativeFolder.isEmpty {
                    Text(photo.relativeFolder)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }

            if model.selectionCount < 2 {
                DecisionPanel(model: model)
                Rectangle().fill(Theme.separator).frame(height: 1)
                CollectionMembershipPanel(model: model)
                Rectangle().fill(Theme.separator).frame(height: 1)
            }
            KeywordPanel(model: model)

            Rectangle().fill(Theme.separator).frame(height: 1)
            PersonPanel(model: model)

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

            Rectangle().fill(Theme.separator).frame(height: 1)
            VStack(alignment: .leading, spacing: 8) {
                detail("Format", photo.fileExtension.uppercased())
                detail("Taille", Format.bytes(photo.byteSize))
                detail("Modifiée", photo.modifiedAt.formatted(
                    .dateTime.day().month(.wide).year().hour().minute().locale(Locale(identifier: "fr_FR"))
                ))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private func detail(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 70, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
        }
    }
}
