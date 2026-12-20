import Combine
import CullingCore
import Foundation

/// Slice 098 : retrait des associations de mots-clés et historique ⌘Z / ⇧⌘Z des ajouts et retraits.
/// Ne touche que le catalogue (`cull_keyword`) : un fichier n'est jamais modifié par un retrait. Les vues transmettent
/// l'intention ; `AppModel` fournit la cible et décide d'écrire dans les fichiers après un ajout ou un rétablissement.
@MainActor
final class KeywordEditModel: ObservableObject {
    /// Ce qu'une entrée de l'historique rejoue, sur des photos figées au moment du geste.
    enum Step: Equatable {
        case remove(libraryID: Int64, pathKey: String, photoIDs: [Int64])
        case restore(libraryID: Int64, rows: [StoredKeywordAssociation])
    }

    /// Fait à montrer près des pastilles : un retrait qui laisse le mot-clé dans un fichier, un enregistrement refusé.
    @Published private(set) var notice: String?
    /// Avance à chaque changement du catalogue fait ici : les vues relisent pastilles et résultats.
    @Published private(set) var revision = 0
    /// Plusieurs niveaux, propres aux mots-clés. `AppModel.activeUndoManager` le donne au menu Édition.
    let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.levelsOfUndo = 50
        manager.groupsByEvent = false
        return manager
    }()

    private let catalog: @MainActor () -> Catalog?
    private var onRecorded: (@MainActor () -> Void)?
    private var onRestored: (@MainActor (_ libraryID: Int64, _ pathKey: String, _ components: [String], _ photoIDs: [Int64]) -> Void)?

    init(catalog: @escaping @MainActor () -> Catalog?) {
        self.catalog = catalog
    }

    /// `onRecorded` : un nouveau geste entre dans l'historique. `onRestored` : des associations encore locales
    /// reviennent ; l'application décide de les écrire, comme pour un ajout.
    func connect(
        onRecorded: @escaping @MainActor () -> Void,
        onRestored: @escaping @MainActor (_ libraryID: Int64, _ pathKey: String, _ components: [String], _ photoIDs: [Int64]) -> Void
    ) {
        self.onRecorded = onRecorded
        self.onRestored = onRestored
    }

    var hasHistory: Bool { undoManager.canUndo || undoManager.canRedo }

    /// Un ajout vient d'être enregistré. « Annuler » ne retire que ce qu'il a réellement ajouté.
    func recordAddition(libraryID: Int64, pathKey: String, displayText: String, inserted: [Int64]) {
        notice = nil
        guard !inserted.isEmpty else { return }
        register(.remove(libraryID: libraryID, pathKey: pathKey, photoIDs: inserted), name: KeywordEditText.addActionName(displayText))
        revision += 1
    }

    /// Croix d'une pastille : retire l'association des photos ciblées qui l'ont dans Culling.
    @discardableResult
    func remove(pathKey: String, displayText: String, photoIDs: [Int64], libraryID: Int64) -> KeywordRemovalOutcome? {
        perform(
            .remove(libraryID: libraryID, pathKey: pathKey, photoIDs: photoIDs),
            name: KeywordEditText.removeActionName(displayText)
        )
    }

    func undo() {
        guard undoManager.canUndo else { return }
        undoManager.undo()
    }

    func redo() {
        guard undoManager.canRedo else { return }
        undoManager.redo()
    }

    /// Une action groupée sur les décisions prend la main sur ⌘Z.
    func clearHistory() {
        undoManager.removeAllActions()
    }

    func clearNotice() {
        guard notice != nil else { return }
        notice = nil
    }

    /// Changement de bibliothèque : l'historique visait l'ancienne.
    func reset() {
        clearHistory()
        clearNotice()
    }

    @discardableResult
    private func perform(_ step: Step, name: String) -> KeywordRemovalOutcome? {
        guard let catalog = catalog() else { return nil }
        defer { revision += 1 }
        switch step {
        case let .remove(libraryID, pathKey, photoIDs):
            do {
                let outcome = try catalog.removeKeywordAssociations(
                    pathKey: pathKey, photoIDs: photoIDs, libraryID: libraryID
                )
                notice = outcome.keptInFile.isEmpty ? nil : KeywordEditText.keptInFile(count: outcome.keptInFile.count)
                if !outcome.removed.isEmpty {
                    register(.restore(libraryID: libraryID, rows: outcome.removed), name: name)
                }
                return outcome
            } catch {
                notice = KeywordEditText.notSaved
                return nil
            }
        case let .restore(libraryID, rows):
            do {
                let restored = try catalog.restoreKeywordAssociations(rows)
                notice = nil
                guard let first = restored.first else { return nil }
                register(.remove(libraryID: libraryID, pathKey: first.pathKey, photoIDs: restored.map(\.photoID)), name: name)
                let waiting = restored.filter { $0.relation == .local || $0.relation == .pending }
                if !waiting.isEmpty {
                    let components = first.displayPath.components(separatedBy: KeywordNormalization.componentSeparator)
                    onRestored?(libraryID, first.pathKey, components, waiting.map(\.photoID))
                }
            } catch {
                notice = KeywordEditText.notSaved
            }
            return nil
        }
    }

    /// Hors annulation, un geste ouvre son propre groupe : deux gestes du même tour restent deux entrées.
    /// Pendant « Annuler » ou « Rétablir », le gestionnaire a déjà ouvert le groupe inverse.
    private func register(_ step: Step, name: String) {
        let replaying = undoManager.isUndoing || undoManager.isRedoing
        if !replaying { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { _ = model.perform(step, name: name) }
        }
        undoManager.setActionName(name)
        if !replaying {
            undoManager.endUndoGrouping()
            onRecorded?()
        }
    }
}
