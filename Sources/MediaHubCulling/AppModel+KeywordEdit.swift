import AppKit
import CullingCore
import Foundation

/// Ce que la section « Mots-clés » montre pour la cible, lu une fois par affichage : pastilles, couverture en
/// sélection multiple, et photos d'où la croix retire vraiment chaque mot-clé (slice 098).
struct KeywordSectionState: Equatable {
    var keywords: [PhotoKeyword]
    var presences: [PresenceMotCle]
    var removableCounts: [String: Int]
    var targetCount: Int

    static let empty = KeywordSectionState(keywords: [], presences: [], removableCounts: [:], targetCount: 0)

    func presence(of pathKey: String) -> PresenceMotCle? {
        presences.first { $0.pathKey == pathKey }
    }

    func isPartial(_ pathKey: String) -> Bool {
        presence(of: pathKey)?.coverage == .partial
    }

    func removableCount(_ pathKey: String) -> Int {
        removableCounts[pathKey] ?? 0
    }

    var coverages: [String: KeywordCoverage] {
        Dictionary(uniqueKeysWithValues: presences.map { ($0.pathKey, $0.coverage) })
    }
}

/// Slice 098 : intentions des pastilles et du menu d'ajout. `AppModel` fournit la cible et l'écriture des fichiers ;
/// le catalogue et l'historique restent dans `KeywordEditModel`.
extension AppModel {
    /// Photos visées par les pastilles et le menu : celles figées à l'ouverture du menu, sinon la sélection.
    var keywordTargetIDs: [Int64] {
        keywordPicker.isOpen ? keywordPicker.targetIDs : actionTargetPhotoIDs()
    }

    /// Gestionnaire que le menu Édition consulte sur la grille. L'historique des mots-clés a la main tant qu'il a
    /// une entrée : une annulation groupée de décisions l'efface, un geste sur les mots-clés fait expirer celle-ci.
    var activeUndoManager: UndoManager {
        keywordEdit.hasHistory ? keywordEdit.undoManager : groupActions.undoManager
    }

    func keywordSection() -> KeywordSectionState {
        let ids = keywordTargetIDs
        guard let catalog, !ids.isEmpty else {
            return KeywordSectionState(keywords: selectedKeywordInfo.keywords, presences: [], removableCounts: [:], targetCount: 0)
        }
        let infos = ids.map { (try? catalog.keywordInfo(forPhoto: $0)) ?? .pending }
        let byPhoto = infos.map(\.keywords)
        let pending = infos.contains { $0.state == .pending || $0.state == .unread }
        return KeywordSectionState(
            keywords: ids.count < 2 ? selectedKeywordInfo.keywords : Self.mergedKeywords(byPhoto),
            presences: KeywordSelectionRules.presences(keywordsByPhoto: byPhoto, pendingBlocksCommon: pending && ids.count > 1),
            removableCounts: KeywordSelectionRules.removableCounts(keywordsByPhoto: byPhoto),
            targetCount: ids.count
        )
    }

    /// Un ajout enregistré entre dans l'historique : « Annuler » retire ce qu'il a ajouté, rien d'autre.
    func recordKeywordAddition(_ added: KeywordPickerModel.Association) {
        keywordEdit.recordAddition(
            libraryID: added.libraryID, pathKey: added.pathKey,
            displayText: added.components.joined(separator: " › "), inserted: added.inserted
        )
    }

    /// Croix d'une pastille : retire l'association des photos ciblées qui l'ont dans Culling. Le mot-clé reste
    /// dans la bibliothèque, et aucun fichier n'est modifié.
    func removeKeywordFromTargets(pathKey: String, displayText: String) {
        let ids = keywordTargetIDs
        guard !ids.isEmpty, let library = selectedLibraryID else { return }
        keywordEdit.remove(pathKey: pathKey, displayText: displayText, photoIDs: ids, libraryID: library)
    }

    /// Une pastille par mot-clé ; l'état d'écriture retenu est le plus grave des photos.
    static func mergedKeywords(_ byPhoto: [[PhotoKeyword]]) -> [PhotoKeyword] {
        var byKey: [String: PhotoKeyword] = [:]
        for keywords in byPhoto {
            for keyword in keywords {
                if var existing = byKey[keyword.pathKey] {
                    existing.writeRelation = SuiviRelation.plusGrave(existing.writeRelation, keyword.writeRelation)
                    if keyword.addedInCulling { existing.addedInCulling = true }
                    existing.sources.formUnion(keyword.sources)
                    byKey[keyword.pathKey] = existing
                } else {
                    byKey[keyword.pathKey] = keyword
                }
            }
        }
        return byKey.values.sorted { $0.pathKey < $1.pathKey }
    }
}

// MARK: - Menu d'ajout

extension AppModel {
    /// Clic ou Entrée sur une ligne. Ajoute aux photos ciblées qui n'ont pas le mot-clé ; une coche ne fait rien.
    /// Le menu reste ouvert et garde sa recherche.
    func chooseKeywordPickerRow(_ row: KeywordPickerList.Row) {
        guard row.isActionable else { return }
        switch row.kind {
        case let .create(name):
            createKeyword(from: name)
        case let .keyword(keyword):
            addKnownKeyword(
                pathKey: keyword.pathKey,
                displayPath: keyword.components.joined(separator: KeywordNormalization.componentSeparator),
                components: keyword.components
            )
        }
    }

    /// Échap : ferme le menu et rend le clavier à la grille.
    func closeKeywordPicker() {
        guard keywordPicker.isOpen else { return }
        keywordPicker.close()
        requestGridFocus()
    }

    /// ⌘Z dans la recherche du menu : `false` laisse le champ annuler sa saisie.
    func undoKeywordEdit() -> Bool {
        guard keywordEdit.undoManager.canUndo else { return false }
        keywordEdit.undo()
        return true
    }

    func redoKeywordEdit() -> Bool {
        guard keywordEdit.undoManager.canRedo else { return false }
        keywordEdit.redo()
        return true
    }
}
