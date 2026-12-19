import AppKit
import CullingCore
import SwiftUI

@main
enum CullingMain {
    static func main() {
        if TechnicalExperimentLaunch.isRequested {
            TechnicalExperimentLaunch.runAndExit()
        }
        AppLanguage.bootstrapForRunningApp()
        #if DEBUG
        logDisplayLanguageAtStartup()
        #endif
        MediaHubCullingApp.main()
    }

    #if DEBUG
    private static func logDisplayLanguageAtStartup() {
        let envForce = ProcessInfo.processInfo.environment["CULLING_FORCE_LANGUAGE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        var line = L10n.text("DebugBootstrap.displayLanguage", AppLanguage.current.languageCode)
        if envForce { line += " " + L10n.text("DebugBootstrap.displayLanguageForced") }
        NSLog("%@", line)
    }
    #endif
}

struct MediaHubCullingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("MediaHubCulling", id: "main") {
            AppWindowRoot(model: model)
                .task { model.start() }
        }
        .defaultSize(width: 1280, height: 800)
        // Slice 096 : barre de titre et barre d'outils unifiées, natives. Le titre est la bibliothèque.
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(AppShellText.addFolderMenu) { model.addFolder() }
                    .keyboardShortcut("o", modifiers: .command)
                Button(model.notesWriteMenuTitle) { model.performNotesWriteMenu() }
                    .help(FileWriteCopy.notesHelp)
                    .disabled(model.selectedLibrary == nil)
                Button(model.decisionsWriteMenuTitle) { model.performDecisionsWriteMenu() }
                    .help(FileWriteCopy.decisionsHelp)
                    .disabled(model.selectedLibrary == nil)
                Button(StarKeepText.menu) { model.confirmKeepAlreadyStarred() }
                    .disabled(model.libraryList.libraries.isEmpty)
                RefreshMenuItem(model: model)
            }
            // Édition › Tout sélectionner. Le premier répondeur décide : un champ sélectionne son texte,
            // la grille sélectionne le résultat affiché. Le brouillon de filtres n'entre pas dans ce résultat.
            CommandGroup(replacing: .textEditing) {
                Button(AppShellText.selectAllMenu) { EditSelectionCommand.selectAll() }
                    .keyboardShortcut("a", modifiers: .command)
                // Slice 096 : le groupe remplacé portait Rechercher. ⌘F donne le clavier au champ de la barre.
                Button(AppShellText.findMenu) { model.filterBar.requestSearchFocus() }
                    .keyboardShortcut("f", modifiers: .command)
                    .disabled(!model.canFocusSearchField)
            }
            // Présentation (menu système « View ») : options hors barre de filtres (slice 058).
            CommandGroup(after: .toolbar) {
                Toggle(isOn: Binding(
                    get: { model.presentation.showThumbnailFileNames },
                    set: { model.presentation.setShowThumbnailFileNames($0) }
                )) {
                    Text(AppShellText.showThumbnailFileNamesMenu)
                }
                // Formulation positive : coché = colonne masquée sans sélection. Préférence stockée inchangée.
                Toggle(isOn: Binding(
                    get: { !model.presentation.keepInspectorVisible },
                    set: { model.presentation.setKeepInspectorVisible(!$0) }
                )) {
                    Text(AppShellText.hideInspectorMenu)
                }
            }
        }
    }
}

/// Contenu de la fenêtre unique, avec le chrome exact de l'application. Les tests le montent tel quel.
struct AppWindowRoot: View {
    @ObservedObject var model: AppModel

    var body: some View {
        LibraryWindow(model: model)
            .frame(minWidth: 1020, minHeight: 640)
            .preferredColorScheme(.dark)
    }
}

/// Une seule fenêtre : la fermer quitte l'application, ce qui arrête
/// la découverte et les vignettes en cours (FR-010).
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }
}
