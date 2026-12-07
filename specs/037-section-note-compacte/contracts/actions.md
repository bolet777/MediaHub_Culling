# Contrat : actions de la note (menu « Options de la note »)

Entrées du menu « … ». Disponibilité = règles actuelles du code (décembre 2026). Aucune action nouvelle.

| ID | Libellé menu | Déclencheur actuel | Disponible quand | Effet (inchangé) |
|----|--------------|-------------------|------------------|------------------|
| A1 | Écrire dans le fichier | `FileWriteRow` / `DecisionCommandID.fileWrite` | `showWriteButton` via `NotePanelPresentation.showsManualWrite` | `writeSelectedFileRating()` |
| A2 | Réessayer l’écriture | `FileWriteCopy.retryButton` | `kind == .failed` et `FileWriteCopy.retries(reason)` | même que A1 |
| A3 | Annuler l’écriture | `FileWriteCopy.restoreButton` | `canRestoreSelectedFile` | `restoreSelectedFileRating()` |
| A4 | Choisir le dossier pour autoriser… | `FileWriteCopy.grantButton` | `needsWriteGrant` | `grantWriteAccess()` |
| A5 | Activer l’écriture | `FileWriteCopy.activateButton` | `showsNotesActivation` | `activateNotesWriting()` + modale `NotesWriteAlert` |
| A6 | Reprendre la note du fichier | `DecisionRatingCopy.releaseLabel` | `canReleaseSelectedNote` (ou groupe : `canReleaseGroupNote`) | `releaseNote()` |
| A7 | Écrire la note de Culling dans le fichier | Menu Résoudre | `resolveWriteEnabled` et différence | `writeSelectedFileRating()` |
| A8 | Reprendre la note du fichier / sidecar | Menu Résoudre | `releaseEnabled` | `releaseNote()` ; libellé `resolveTake(from:)` |
| A9 | Activer l’écriture des notes… / Désactiver… | Menu application `notesWriteMenuTitle` | Bibliothèque sélectionnée | `performNotesWriteMenu()` — **miroir optionnel** dans A5 si regroupé ; le menu bar reste source de vérité |

## Regroupement UI proposé

- Section **Écriture** : A1, A2, A3 (séparateurs entre entrées désactivées visibles ou masquées selon HIG — toutes les entrées pertinentes restent listées ou regroupées logiquement).
- Section **Autorisation** : A4, A5.
- Section **Synchronisation** : A6, A7, A8 (A7/A8 seulement si différence ou conflit).
- A9 : seulement si le produit décide de dupliquer sans retirer le menu principal (sinon hors menu inspecteur).

## Confirmations

- A5 : modale existante `NotesWriteAlert.confirm`.
- A4 : panneau macOS `grantWriteAccess` / texte `FileWriteCopy.grantPanel`.
- A3 : pas de nouvelle modale si le produit n’en avait pas ; comportement identique à aujourd’hui.

## Sélection multiple

- A1–A5, A7–A9 : **non proposées** (comme absence de `showsFileWrite` dans `GroupActionPanel`).
- A6 : proposée si `canReleaseGroupNote`.
- Étoiles : `rateGroup` via `DecisionCommandBar` existant.