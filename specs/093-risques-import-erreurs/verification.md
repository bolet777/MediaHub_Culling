# Vérification : 093 course de l'import du modèle et erreurs muettes

Date : 2026-12-18.

## Phase 1 : prise d'injection

`SemanticModelImportRunner.production` reprend mot pour mot le travail qui était dans la tâche d'import. `ContentSearchModelAvailabilityTests` (9 tests) est vert avant et après.

## Phase 2 : tests rouges d'abord (SC-001)

`SemanticModelImportRaceTests`, sur le code d'avant (seuls la prise d'injection, la propriété et les deux chaînes étaient posés) : **9 échecs sur 6 tests**.

| Test | Constat sur le code d'avant |
|---|---|
| `testCancelThenRestartWaitsForTheFirstImportToStop` | **2 imports lancés** au lieu d'1 : la course est reproduite |
| `testAStepFromAFinishedImportIsIgnored` | la fin de l'import annulé remet l'état à « absent » alors que le second tourne |
| `testARefusalAfterCancellationShowsNoMessage` | « Ce dossier ne contient pas un modèle complet. » affiché après une annulation |
| `testRestoreIsRefusedWhileImporting` | marqueur et paquet retirés pendant l'import |
| `testAFailedRestoreIsReported` | aucun message |
| `testASuccessAfterCancellationIsApplied` | non attendu, faute de place gardée : la place était déjà libérée par l'annulation |

Après le code : 6 sur 6, sur cinq passes de suite.

## Sabotages

| Sabotage | Résultat |
|---|---|
| L'annulation libère la place, sans garde d'identité à la fin | 3 échecs (deux imports, succès perdu) |
| `catch {}` remis dans la restauration | 1 échec (`testAFailedRestoreIsReported`) |

## Passe complète (SC-003)

`./Scripts/test.sh full`, 2026-12-18 : **2 676 réussis, 89 sautés, 0 échec**. Le premier passage avait échoué sur `LocalizationLiteralCeilingTests` : les deux nouveaux fichiers n'étaient pas inscrits dans `localization-literal-ceiling.json`. Ils y sont, avec 0.

## SC-002

Plus aucun `catch {}` vide dans `AppModel*.swift`. Il en reste un dans les sources : `SemanticIndexingCoordinator.swift:70`, l'échec de `recoverAbandonedInProgress`. Il est hors de la liste de la slice et noté.

## Lignes

| Fichier | + | − |
|---|---|---|
| `AppModel+ContentSearchModel.swift` | 44 | 51 (557 → 550) |
| `AppModel.swift` | 5 | 0 |
| `ContentSearchSettingsRow.swift` | 11 | 0 |
| `ContentSearchText.swift` | 3 | 1 |
| `SemanticModelImportRunner.swift` (nouveau) | 41 | — |
| `CatalogDiagnostics.swift` (nouveau) | 7 | — |
| `Localizable.xcstrings` (2 clés) | 32 | 0 |

## Écarts

- Après une annulation, le panneau reste sur « import en cours » jusqu'à l'arrêt réel. Pendant ce temps, « Remplacer le modèle » est grisé. Si la tâche ne s'arrêtait jamais (encodeur bloqué), aucun autre import ne serait possible avant le relancement de l'application. C'est le prix de « un seul import à la fois ».
- Un succès rendu après une annulation est appliqué : le paquet est déjà en place sur le disque, et l'état dit la vérité.

## Contrôle manuel

Fait par l'auteur le 2026-12-18 : OK (T008).
