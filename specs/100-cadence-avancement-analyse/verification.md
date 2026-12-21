# Vérification : avancement de l'analyse publié à cadence bornée (100)

État au 2026-12-20 : **validée par l'auteur sur les mesures du banc**, commit local unique. L'essai manuel avec une vraie analyse reste à faire (§3) ; la régression des retards de reprise sans défilement reste ouverte ([measures.md](measures.md), §3.4).

## 1. Tests automatisés

- `swift build` : réussi.
- Nouveaux : `SemanticProgressThrottleTests` (6 tests) : classement des états, attente d'une étape, fin et premier avancement publiés tout de suite, dernière valeur publiée à l'échéance, repos qui abandonne l'attente, étape d'un run terminé qui n'atteint jamais le run suivant, arrêt sans tâche restante. Horloge de décision figée ; aucune durée assertée.
- Contrôle par mutation : si une publication immédiate n'abandonne plus l'attente, 4 tests sur 6 échouent ; code restauré ensuite.
- `SemanticSearchSessionTests` : 15 tests verts. `FakeSemanticSessionHost` y passe de `private` à interne pour être partagé avec les nouveaux tests.
- `./Scripts/test.sh full` : 2 849 cas réussis, 91 sautés, **1 échec**, le même que pour la 099 et sur `3aa0e20` : `LocalizationLiteralCeilingTests.testVisibleLiteralCountsRespectCeilings` sur `ToolbarSegmentedControl.swift`, préexistant, hors périmètre, plafond non modifié. Suites de l'analyse et de la recherche par contenu vertes (`AppModelSemanticIndexingTests`, `SemanticPauseResumeTests`, `SemanticBackgroundRobustnessTests`, `SemanticAutoStartTests`, `ContentSearchAnalysisTests`, `ContentSearchExplorationIndexingTests`).

## 2. Mesures

[measures.md](measures.md) : choix de la cadence, comparaison entrelacée avant/après à 10 000, 100 000 et 500 000, instrumentation éteinte, et l'effet observé sans défilement (§3.4).

## 3. Non fait

- Essai à la main dans l'application, analyse réelle en cours : le compteur d'avancement doit avancer deux fois par seconde, la fin et la pause doivent s'afficher sans délai. Non fait ; il demande l'auteur.
- Mesure sur la bibliothèque réelle : non faite.
