# Verification : Couvrir les deux gardes des files d'écriture

## Périmètre

`git diff --stat` : seuls `Tests/MediaHubCullingTests/PickWriteModelTests.swift` et `Tests/MediaHubCullingTests/KeywordWriteActivationTests.swift` changent. Aucun fichier de `Sources/`.

## Tests ajoutés

| Test | Garde couverte |
|---|---|
| `PickWriteModelTests.testNextDecisionFollowsTheFileThisQueueWroteWhenItCouldNotBeObserved` | `PickWriteCoordinator.writtenIdentity` (076) |
| `KeywordWriteActivationTests.testAPhotoAlreadyBeingWrittenIsNotWrittenAgainByASecondPass` | `KeywordWriteCoordinator.inFlight` (077) |

Le premier remplace l'observateur de fichiers par un observateur qui ne rend rien (`BlindFileObserver`, privé au fichier de test). Il vérifie aussi que le catalogue a bien gardé l'ancienne taille et l'ancienne date, pour que le test reste valable si l'adoption change un jour.

Trois exécutions de suite des deux classes : vertes.

## Sabotages (copie jetable des sources, supprimée ensuite)

| Sabotage | Résultat |
|---|---|
| `writtenIdentity[assetID] = produced` retiré | attrapé : le fichier garde « conservée », un avis « l'écriture dans l'image a… » s'affiche |
| `guard inFlight.insert(token).inserted else { continue }` retiré | attrapé : le bilan dit « 2 écrits, 0 en attente, 0 en échec. » au lieu de « 1 écrits… » |

Deux exécutions, même résultat. Seuls les deux nouveaux tests échouent ; les autres tests des deux classes restent verts, comme en 076 et 077.

## Passe complète

`./Scripts/test.sh full` du 2026-12-15 : **2 417 réussis, 82 sautés, 0 échec** (PROFILE full: OK).

La 077 comptait 2 414 réussis. L'écart de 3, pour 2 tests ajoutés, vient du journal : d'une passe à l'autre, il ne liste pas toujours les mêmes cas d'interface (`InspectorModelsTests`, `LibraryPresentationOptionsTests`). Aucun échec, aucun saut de plus.

## Écarts

Aucun.
