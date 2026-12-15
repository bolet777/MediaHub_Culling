# Verification: Clic silencieux

## Passe complète (T008, 2026-12-15)

`./Scripts/test.sh full` : CullingCoreTests 496, CullingMediaTests 797 (62 sautés), MediaHubCullingTests 1220 (19 sautés). **2513 tests, 2432 réussis, 81 sautés, 0 échec.**

Une première passe avait 10 échecs, tous dans des tests d'interface : ils attendaient le menu « … » sur une photo sans note, ou le conflit comme exemple d'alerte. Correction : menu toujours présent pour une photo seule (« Sans note » grisé), et un échec d'écriture comme exemple d'alerte.

## Tests nouveaux

- `NoteCompactStatusTests` (réécrit) : la ligne dit la note quel que soit l'état d'écriture ; même ligne en file, en cours et vérifiée ; fraîcheur silencieuse ; échec seul message ; format non écrit = neutre + cadenas ; cinq cas à vérifier = une ligne ; aucune résolution proposée.
- `InspectorNoteStatusTests` (réécrit) : propriété sur toutes les combinaisons (enregistrement × relecture × conflit × fraîcheur × écriture) : note neutre, sauf échec ; liste d'attention = échec + à vérifier.
- `NotesWriteActivationTests.testTheStatusLineDoesNotMoveDuringTheWrite` (remplace le test 070 « Écriture en cours ») : après le clic, chaque état observé pendant l'écriture retenue puis vérifiée est « note · 4 étoiles ».
- `FileWriteModelTests.testAGroupFailureIsTheOnlyBalanceShown` : groupe avec un fichier verrouillé ; bilan d'échec nommant ce fichier, pas le fichier écrit.
- `CapturePairWriteReportTests` : pas de bilan sans dossier accordé, pas de bilan après JPEG écrit, bilan après un échec du JPEG (fichier verrouillé).

## Tests mis à jour

`InspectorNoteMenuTests`, `InspectorNoteMenuViewTests`, `InspectorModelsTests`, `InspectorNoteGroupTests`, `DecisionPanelStateTests`, `NoteDisplayFlowTests`, `NoteCompactMenuTests`, `NoteCompactLayoutTests`, `FileWriteModelTests` (bilan de groupe, format sans annonce), `InspectorAccessibilityTests`, `InspectorHeightBudgetTests`, `InspectorStatesTests` ; banc `InspectorComparisonBench.makeWriteFailure`.

## Localisation

Clé ajoutée : `NoteCompactPresentation.noteFichierAVerifier` (fr « Note du fichier à vérifier », en « File rating to check »). Dix clés devenues orphelines sont retirées du catalogue (attente, écriture en cours, écrite, fichier modifié, non confirmé, conflit, relecture différente, annexe, « Dans Culling uniquement », « Sans note » de la ligne).

## Reste pour 072

Champs de `NoteCompactInput` lus mais sans effet (`difference`, `conflictText`, `readAgrees`, `writtenFileFreshness`, `canRestore`, `showRestore`, `showGrant`, `resolveWriteEnabled`, `releaseEnabled`, `differenceSource`) ; méthodes du modèle sans appel depuis l'interface (`restoreSelectedFileRating`, `releaseNote` pour une photo seule, `canReleaseGroupNote`) ; textes `AppShellText.jpegChangedSinceWrite` et `jpegStateUnconfirmed`.

## Contrôle manuel (T009)

Réussi (auteur, 2026-12-15), sur copies : [quickstart.md](quickstart.md).
