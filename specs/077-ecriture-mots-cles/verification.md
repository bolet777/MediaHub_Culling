# Verification : Écriture des mots-clés hors d'`AppModel`

## Mesures (2026-12-15)

| | Avant | Après |
|---|---|---|
| `AppModel.swift` | 5 086 lignes | 4 991 lignes |
| `KeywordWriteCoordinator.swift` | — | 145 lignes |
| Propriétés publiées d'`AppModel` | 101 | 101 |
| Membres privés d'`AppModel` (déclarations `private var/let/func/static` en tête de ligne) | 174 | 172 |

Retirés d'`AppModel` : `scheduleKeywordFileWrite`, `resumePendingKeywordWrites`, `keywordWritesInFlight`. Ajouté : `private var keywordWrites: KeywordWriteCoordinator?`. Aucun `private` élargi.

Le diff d'`AppModel` ne contient, en dehors du code retiré, que : la propriété du coordinateur, sa création après `pickWrites`, sa remise à `nil` si le catalogue ne s'ouvre pas, et les deux appels dans `considerKeywordWrite`.

## Caractérisation

`KeywordWriteActivationTests.testQuickAddsWriteEachKeywordOnceAndLeaveTheOtherPhoto` : trois ajouts sans attendre (Reportage, Portrait, Reportage). Les deux relations deviennent vérifiées, chaque mot-clé apparaît autant de fois que l'autre dans le fichier, `Architecture` reste, la seconde photo est identique octet pour octet, le bilan est « 1 écrits, 0 en attente, 0 en échec. ». Verte sur le code d'avant, verte après.

## Tests ciblés

`KeywordWriteActivationTests`, `KeywordAssociationModelTests`, tests `KeywordAssociation*`, `KeywordPanel*`, `KeywordWrite*`, `LocalizationLiteral*` : verts.

## Sabotages (copie jetable des sources, supprimée ensuite)

| Sabotage | Résultat |
|---|---|
| `onTally` jamais appelé | attrapé : `testMixedTargetSummary…`, `testQuickAdds…` |
| `resumePending` vide | attrapé : `testActivationWritesThePendingAdd…`, `testMixedTargetSummary…` |
| garde `inFlight` retirée (un même couple photo + mot-clé écrit deux fois en même temps) | **pas attrapé**, trois exécutions |

Le troisième est un trou de couverture qui existait avant 077 : la garde n'a pas d'effet visible dans les tests actuels, l'écriture de fichier et le plan de réconciliation semblent déjà éviter le doublon. Noté, non corrigé.

## Passe complète

`./Scripts/test.sh full` du 2026-12-15 : **2 414 réussis, 82 sautés, 0 échec** (PROFILE full: OK).

## Écarts

- **Bilan.** Avant, `scheduleKeywordFileWrite` formait le texte du bilan. Le coordinateur rend un `Tally` ; `AppModel` forme le même texte avec `AppShellText.keywordWriteStatus`. Même condition (au moins une photo comptée).
- **Catalogue absent.** Avant, `guard let catalog else { return }` ; maintenant pas de coordinateur, l'appel optionnel ne fait rien. Même effet.

## Justification de taille

`AppModel.swift` reste à 4 991 lignes (audit F1). Le fichier ne grossit pas ; il perd une responsabilité. La suite reste celle notée en 076 : décisions et annulation de groupe, focus de l'inspecteur, glisser vers une collection et synchronisation de lecture, sélection et changement de bibliothèque. Mesures à refaire par responsabilité réelle, pas par balise « MARK ».
