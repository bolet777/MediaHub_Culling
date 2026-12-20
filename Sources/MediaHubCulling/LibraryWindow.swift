import CullingCore
import SwiftUI

/// Fenêtre : barre d'outils native (slice 096), barre latérale (Bibliothèques), grille au centre, aperçu à droite
/// lorsqu'une photo est sélectionnée (`contracts/parcours-bibliotheque.md`),
/// avec les décisions de la slice 002 (`contracts/decisions-photo.md`).
/// Sans sélection, la colonne de droite reste visible si « Cacher l'inspecteur sans sélection » est décoché (slice 058).
/// Aucune autre commande des slices suivantes n'est présentée.
struct LibraryWindow: View {
    @ObservedObject var model: AppModel
    /// Sections dépliées : mémoire d'affichage, pas une propriété de la photo.
    /// Elle survit au masquage de la colonne, quand la sélection est vide.
    @State private var inspectorFold = EtatDepliage()

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .overlay {
                    if model.isFilterPanelOpen { FilterVeil(model: model, name: "filter-panel-veil-sidebar") }
                }
                .modifier(ToolbarSeparatorLine())
                .navigationSplitViewColumnWidth(min: 200, ideal: 236, max: 300)
        } detail: {
            Group {
                if let message = model.fatalError {
                    MessageView(
                        symbol: "exclamationmark.triangle", title: L10n.text("LibraryWindow.catalogueIndisponible"), detail: message
                    )
                } else if model.libraryList.libraries.isEmpty {
                    if model.isRestoring {
                        ProgressView().controlSize(.small).tint(Theme.peach)
                    } else {
                        WelcomeView(model: model)
                    }
                } else if let library = model.selectedLibrary {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            LibraryContent(model: model, library: library)
                            // La sélection réelle, pas l'image décodée : une photo
                            // indisponible garde l'inspecteur. Rien n'est choisi à sa place.
                            if model.showsInspector {
                                Rectangle().fill(Theme.separator).frame(width: 1)
                                PhotoPreview(model: model, library: library, fold: $inspectorFold)
                                    .frame(width: 340)
                                    .background(Theme.panel)
                                    .overlay {
                                        if model.isFilterPanelOpen {
                                            FilterVeil(model: model, name: "filter-panel-veil-preview")
                                        }
                                    }
                            }
                        }
                        .animation(nil, value: model.showsInspector)
                        Rectangle().fill(Theme.separator).frame(height: 1)
                        GroupResultBanner(model: model)
                        DecisionErrorBanner(model: model)
                        KeywordErrorBanner(model: model)
                        ShortcutHint()
                    }
                } else {
                    MessageView(
                        symbol: "folder", title: L10n.text("LibraryWindow.choisissezBibliotheque"),
                        detail: L10n.text("LibraryWindow.selectionnezDossierDansBarreLaterale")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .modifier(ToolbarSeparatorLine())
            // Slice 096 : barre d'outils native (titre, sous-titre, recherche, Filtres, Trier, Affichage).
            .modifier(LibraryToolbarModifier(model: model))
        }
        .modifier(CollectionDialogs(model: model))
        // Limites de la recherche par contenu : ouvertes depuis le champ de la barre ou le panneau d'état.
        .sheet(isPresented: model.contentSearchState.limitsPresentedBinding) {
            ContentSearchLimitsSheet()
        }
        .relocationSheet(using: model.relocationModel)
        .alert(
            L10n.text("LibraryWindow.windowAlertTitle"),
            isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })
        ) {
            Button(L10n.text("LibraryWindow.ok")) { model.notice = nil }
        } message: {
            Text(model.notice ?? "")
        }
        .background(
            Color.clear.confirmationDialog(
                LibraryText.withdrawalTitle(model.pendingLibraryWithdrawal?.name ?? ""),
                isPresented: Binding(
                    get: { model.pendingLibraryWithdrawal != nil },
                    set: { if !$0 { model.cancelLibraryWithdrawal() } }
                ),
                titleVisibility: .visible
            ) {
                Button(LibraryText.withdraw, role: .destructive) { model.confirmLibraryWithdrawal() }
                Button(LibraryText.cancel, role: .cancel) { model.cancelLibraryWithdrawal() }
            } message: {
                Text(LibraryText.withdrawalMessage + model.coupleWriteReport.concernedFilesClause)
            }
        )
    }
}

private struct RelocationSheetPresenter: ViewModifier {
    @ObservedObject var model: RelocationModel

    func body(content: Content) -> some View {
        content.sheet(
            isPresented: Binding(
                get: { model.isRelocationSheetPresented },
                set: { if !$0 { model.closeRelocations() } }
            )
        ) {
            RelocationSheet(model: model)
        }
    }
}

private extension View {
    @ViewBuilder
    func relocationSheet(using model: RelocationModel?) -> some View {
        if let model {
            modifier(RelocationSheetPresenter(model: model))
        } else {
            self
        }
    }
}
