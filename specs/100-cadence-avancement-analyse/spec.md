# Feature Specification: Avancement de l'analyse publié à cadence bornée

**Feature Branch**: `100-cadence-avancement-analyse` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-20

**Status**: Close le 2026-12-20, validée par l'auteur sur les mesures du banc. Restent explicitement ouverts : la **régression des retards de reprise sans défilement** (chaque mise à jour publiée retarde les tâches du fil principal de 17 à 21 ms ; 6 à 21 retards au-delà de 17 ms par 11 s contre 0 à 2 avant ; [measures.md](measures.md), §3.4) et l'**absence d'essai manuel avec une vraie analyse** ([verification.md](verification.md), §3). Les « intervalles du pilote » cités sont ceux des rappels du défilement par programme, pas des images présentées.

**Input**: slice G7a du [chantier fluidité](../../docs/08-chantier-fluidite-galerie.md) (§11.2), engagée seule par l'auteur le 2026-12-20, après la 099 :

- borner les publications d'avancement intermédiaires ;
- préserver les résultats, les erreurs, les transitions importantes et l'état final ;
- assurer l'annulation et empêcher toute publication retardée d'une ancienne analyse d'affecter la suivante ;
- choisir la cadence à partir des mesures et de la réactivité attendue, sans valeur arbitraire ;
- comparer avant et après au même réglage d'instrumentation, sur les trois tailles et dans les deux modes ;
- rapporter le gain et les saccades résiduelles, sans exiger l'égalité avec le repos ;
- ne commencer ni G2 ni aucune autre slice.

## Problème

Mesuré par la 099 ([measures.md](../099-banc-fluidite-galerie/measures.md), §4.4) : l'indexeur publie trois états par photo analysée (`.encoding`, l'avancement, `.running`), chacun par une tâche distincte. Chacun change `SemanticSearchSession.status`, relayé par `AppModel` : la fenêtre est réévaluée, la grille réappliquée, le relais de la barre d'outils remesuré. À 20 photos/s, cela fait environ 76 publications par seconde ; le défilement « Contenu » perd sa cadence de 120 Hz environ une fois sur vingt dès 10 000 entrées, « Nom » aussi à 500 000.

## Comportement attendu

- Un avancement **intermédiaire** (même run, même total, compte non terminé) est publié au plus une fois par intervalle ; la dernière valeur en attente l'emporte et est publiée à l'échéance.
- Sont publiés **tout de suite**, et abandonnent toute attente : le repos (fin, annulation, blocage), le premier avancement d'un run (total qui change), la fin (`completed == total`), tout état publié hors des rappels de l'indexeur (démarrage, disponibilité du modèle, pause, reprise).
- Les résultats de l'analyse (fin du run, `applyFinished`), les erreurs et les messages de blocage suivent leurs chemins actuels, sans délai.
- Le compte interne (`progressSnapshot`, débit et estimation de durée) suit **chaque** rappel ; seule la publication `@Published` est bornée.
- Un avancement en attente ne survit à aucune publication immédiate : un run annulé, terminé ou remplacé ne peut plus rien publier. Les rappels d'un ancien run restent filtrés par son jeton (inchangé).
- Aucun texte visible ajouté ni modifié.

## Requirements

- **FR-001** : l'intervalle est une constante de l'application, justifiée par les mesures (`measures.md`) et par la réactivité attendue d'un compteur.
- **FR-002** : les cas du « Comportement attendu » sont couverts par des tests sans assertion de durée.
- **FR-003** : mesure avant/après sur le banc 099, instrumentation éteinte dans les deux cas, 10 000, 100 000 et 500 000 entrées, « Nom » et « Contenu », trois exécutions.
- **FR-004** : suites existantes de l'analyse et de la recherche par contenu vertes.

## Success Criteria

- **SC-001** : publications d'`AppModel` pendant l'analyse simulée divisées par au moins 5.
- **SC-002** : intervalles du pilote au-delà de deux périodes pendant l'analyse nettement réduits dans les deux modes ; écart résiduel au repos rapporté tel quel.
- **SC-003** : aucune régression des tests de l'analyse (pause, reprise, annulation, rappels périmés, changement de bibliothèque).

## Hors périmètre

G2 (coût d'une réévaluation en « Contenu »), G7b (`coupleIdentities`, isolation de la grille), toute autre publication que l'avancement de l'analyse.
