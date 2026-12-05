import CullingCore
import SwiftUI

// Actualisation des mots-clés (slice 003, story 3, `contracts/filtre-mots-cles.md`,
// sections 6 et 7). Types et textes purs, testables sans fenêtre ; la vue qui les
// montre est `KeywordRefreshStatusLine`.
//
// Règle de mise en page (régression de l'essai manuel de la story 2) : aucun
// `.fixedSize(horizontal: false, vertical: true)` sur un texte dont le conteneur a
// une largeur flexible.

/// D'où vient la découverte et la lecture en cours de la bibliothèque affichée.
enum LibraryRunKind: Equatable {
    /// Ouverture, relancement, nouvelle tentative : la grille est (re)construite.
    case opening
    /// « Actualiser » (⌘R) : la grille, la sélection et le filtre restent en place.
    case refresh
}

/// Pourquoi les mots-clés affichés peuvent dater d'avant la dernière tentative.
enum KeywordStaleReason: Equatable {
    /// Le dossier n'a pas pu être ouvert : rien n'a été relu.
    case libraryUnavailable(LibraryState)
    /// La recherche des photos a échoué : les fichiers n'ont pas été comparés.
    case discoveryFailed(String)
    /// L'écriture dans le catalogue s'est arrêtée : les photos non relues gardent leur ancienne lecture.
    case readStopped(read: Int)
    /// Des photos à relire n'avaient plus de fichier à lire : leurs mots-clés datent de la lecture précédente.
    case filesNotReread(Int)
}

/// Les mots-clés affichés viennent-ils de la dernière lecture réussie ?
/// `current` ne dit pas que les fichiers n'ont pas changé depuis (aucune
/// surveillance) : il dit que la dernière tentative est allée au bout.
enum KeywordFreshness: Equatable {
    case current
    case stale(KeywordStaleReason)
}

/// Ce que la dernière actualisation a fait, pour la bibliothèque affichée.
struct KeywordRefreshReport: Equatable {
    /// Photos relues et rangées.
    var reread: Int
    /// Photos relues dont un fichier (image ou sidecar) n'a pas pu être lu.
    var unreadablePhotos: Int
    /// Photos à relire dont le fichier n'était plus accessible.
    var notReread: Int
}

enum KeywordRefreshText {
    /// Progression d'une actualisation demandée par la personne ; `nil` hors actualisation.
    static func progress(
        _ kind: LibraryRunKind?, discovery: DiscoveryStatus, indexing: KeywordIndexingStatus
    ) -> String? {
        guard kind == .refresh else { return nil }
        if case let .running(done, total) = indexing {
            return total > 0
                ? "Actualisation : lecture des mots-clés et des personnes, \(done) sur \(total)"
                : "Actualisation : lecture des mots-clés et des personnes…"
        }
        if case let .running(found) = discovery {
            return found > 0
                ? "Actualisation : recherche des photos, \(Format.photoCount(found)) vues"
                : "Actualisation : recherche des photos…"
        }
        return "Actualisation en cours…"
    }

    /// Avertissement quand les mots-clés affichés peuvent être anciens ; `nil` sinon.
    static func stale(_ freshness: KeywordFreshness) -> String? {
        guard case let .stale(reason) = freshness else { return nil }
        switch reason {
        case let .libraryUnavailable(state):
            let cause: String
            switch state {
            case .missing: cause = "le dossier est introuvable"
            case .inaccessible: cause = "macOS n'autorise plus la lecture du dossier"
            case .online: cause = "le dossier n'a pas pu être lu"
            }
            return "Données anciennes : \(cause). Les mots-clés affichés datent de la dernière lecture."
        case let .discoveryFailed(message):
            return "Données anciennes : la recherche des photos a échoué (\(message)). Les mots-clés affichés datent de la dernière lecture."
        case .readStopped:
            return "Données en partie anciennes : la lecture des mots-clés s'est arrêtée avant la fin. Les photos non relues gardent les mots-clés de la dernière lecture."
        case let .filesNotReread(count):
            let who = count > 1
                ? "\(Format.photoCount(count)) n'ont pas pu être relues"
                : "1 photo n'a pas pu être relue"
            return "Données en partie anciennes : \(who) (fichier introuvable). Leurs mots-clés affichés datent de la lecture précédente."
        }
    }

    /// Bilan d'une actualisation terminée.
    static func report(_ report: KeywordRefreshReport) -> String {
        var text = report.reread == 0
            ? "Actualisation terminée : aucune photo relue, rien n'a changé."
            : "Actualisation terminée : \(Format.photoCount(report.reread)) relue\(report.reread > 1 ? "s" : "")."
        if report.unreadablePhotos > 0 {
            let which = report.unreadablePhotos > 1
                ? "\(Format.photoCount(report.unreadablePhotos)) ont un fichier illisible"
                : "1 photo a un fichier illisible"
            text += " \(which) (image ou sidecar) : c'est signalé dans leur bloc « Mots-clés », elles seront relues à la prochaine actualisation."
        }
        return text
    }

    /// Annonce vocale du bilan, sans prendre le focus.
    static func announcement(_ report: KeywordRefreshReport, stale: KeywordFreshness) -> String {
        [Self.report(report), Self.stale(stale)].compactMap { $0 }.joined(separator: " ")
    }
}

/// Ligne sous l'en-tête de la bibliothèque : avertissement « données anciennes »
/// et bilan de la dernière actualisation. Absente quand il n'y a rien à dire.
/// Non modale : aucune alerte, le clavier reste à la grille.
struct KeywordRefreshStatusLine: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let stale = KeywordRefreshText.stale(model.keywordFreshness)
        let report = model.refreshReport.map(KeywordRefreshText.report)
        if stale != nil || report != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let stale {
                    row(symbol: "exclamationmark.triangle", text: stale, label: "Avertissement. \(stale)", dismissible: false)
                }
                if let report {
                    row(symbol: "arrow.clockwise", text: report, label: report, dismissible: true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: model.refreshReport) { _, new in
                guard let new else { return }
                Self.announce(KeywordRefreshText.announcement(new, stale: model.keywordFreshness))
            }
        }
    }

    private func row(symbol: String, text: String, label: String, dismissible: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10.5))
                .foregroundStyle(symbol == "exclamationmark.triangle" ? Theme.copper : Theme.textTertiary)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 4)
            if dismissible {
                Button { model.dismissRefreshReport() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel("Fermer le bilan de l'actualisation")
                .help("Fermer")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private static func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}

/// « Tout sélectionner » du menu Édition. L'action est livrée au premier répondeur :
/// la grille sélectionne le résultat affiché, un champ de texte sélectionne son texte.
enum EditSelectionCommand {
    static func selectAll() {
        NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: nil)
    }
}

/// Commande « Actualiser » (⌘R) du menu Fichier : active seulement quand une
/// bibliothèque est affichée et qu'aucune découverte ni lecture n'est en cours.
struct RefreshMenuItem: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Actualiser") { model.refresh() }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(!model.canRefresh)
    }
}
