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
    /// Photos relues dont l'image n'a pas pu être lue.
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
                ? L10n.text("KeywordRefreshText.progress.indexing", L10n.number(done), L10n.number(total))
                : L10n.text("KeywordRefreshText.actualisationLectureMotsClesPersonnes")
        }
        if case let .running(found) = discovery {
            return found > 0
                ? L10n.plural("KeywordRefreshText.progress.discovery", count: found, arguments: L10n.number(found))
                : L10n.text("KeywordRefreshText.actualisationRecherchePhotos")
        }
        return L10n.text("KeywordRefreshText.actualisationCours")
    }

    /// Avertissement quand les mots-clés affichés peuvent être anciens ; `nil` sinon.
    static func stale(_ freshness: KeywordFreshness) -> String? {
        guard case let .stale(reason) = freshness else { return nil }
        switch reason {
        case let .libraryUnavailable(state):
            switch state {
            case .missing: return L10n.text("KeywordRefreshText.stale.missing")
            case .inaccessible: return L10n.text("KeywordRefreshText.stale.inaccessible")
            case .online: return L10n.text("KeywordRefreshText.stale.online")
            }
        case let .discoveryFailed(message):
            return L10n.text("KeywordRefreshText.donneesAnciennesRecherchePhotosEchoueMots", message)
        case .readStopped:
            return L10n.text("KeywordRefreshText.donneesPartieAnciennesLectureMotsCles")
        case let .filesNotReread(count):
            return L10n.plural("KeywordRefreshText.stale.filesNotReread", count: count, arguments: L10n.number(count))
        }
    }

    /// Bilan d'une actualisation terminée.
    static func report(_ report: KeywordRefreshReport) -> String {
        let reread = L10n.number(report.reread)
        let unreadable = L10n.number(report.unreadablePhotos)
        switch (ReportCount(report.reread), ReportCount(report.unreadablePhotos)) {
        case (.none, .none): return L10n.text("KeywordRefreshText.report.none.noUnreadable")
        case (.none, .one): return L10n.text("KeywordRefreshText.report.none.oneUnreadable")
        case (.none, .many): return L10n.text("KeywordRefreshText.report.none.manyUnreadable", unreadable)
        case (.one, .none): return L10n.text("KeywordRefreshText.report.one.noUnreadable", reread)
        case (.one, .one): return L10n.text("KeywordRefreshText.report.one.oneUnreadable", reread)
        case (.one, .many): return L10n.text("KeywordRefreshText.report.one.manyUnreadable", reread, unreadable)
        case (.many, .none): return L10n.text("KeywordRefreshText.report.many.noUnreadable", reread)
        case (.many, .one): return L10n.text("KeywordRefreshText.report.many.oneUnreadable", reread)
        case (.many, .many): return L10n.text("KeywordRefreshText.report.many.manyUnreadable", reread, unreadable)
        }
    }

    private enum ReportCount {
        case none, one, many

        init(_ value: Int) {
            self = value == 0 ? .none : (value == 1 ? .one : .many)
        }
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
        let stale = KeywordRefreshText.stale(model.libraryRun.keywordFreshness)
        let report = model.libraryRun.refreshReport.map(KeywordRefreshText.report)
        if stale != nil || report != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let stale {
                    row(symbol: "exclamationmark.triangle", text: stale, label: L10n.text("KeywordRefreshStatusLine.avertissement", stale), dismissible: false)
                }
                if let report {
                    row(symbol: "arrow.clockwise", text: report, label: report, dismissible: true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: model.libraryRun.refreshReport) { _, new in
                guard let new else { return }
                Self.announce(KeywordRefreshText.announcement(new, stale: model.libraryRun.keywordFreshness))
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
                .accessibilityLabel(L10n.text("KeywordRefreshStatusLine.fermerBilanActualisation"))
                .help(L10n.text("KeywordRefreshStatusLine.fermer"))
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
        Button(L10n.text("RefreshMenuItem.actualiser")) { model.refresh() }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(!model.canRefresh)
    }
}
