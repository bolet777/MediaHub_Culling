# Plan : avancement de l'analyse publié à cadence bornée (100)

**Spécification** : [spec.md](spec.md). **Chantier** : [docs/08](../../docs/08-chantier-fluidite-galerie.md), §11.2, G7a.

## Approche

`SemanticSearchSession` reste la seule à publier `status`. Les deux rappels d'avancement de l'indexeur (`applyStatus`, `applyProgress`) passent par une nouvelle entrée, `publishProgress`, qui classe l'état reçu :

- **intermédiaire** (même total que l'état publié, compte non terminé) : le compte interne est mis à jour, la publication passe par `SemanticProgressThrottle` ;
- **tout le reste** : publication immédiate par `publish`, inchangée.

`publish` prévient le régulateur (`didPublish`) : l'échéance repart, et toute valeur en attente est abandonnée. Comme `start`, `cancel`, `finished` et `shutDown` publient tous le repos ou le départ, aucune valeur en attente ne survit à un changement de run. Les rappels d'un ancien run restent filtrés en amont par `applies(libraryID:token:scope:)`, comme avant.

Le régulateur publie tout de suite si l'intervalle est écoulé (front montant), sinon il garde la dernière valeur et la publie à l'échéance par une tâche unique, annulée par toute publication immédiate.

## Pièces

| Pièce | Rôle |
|---|---|
| `Sources/MediaHubCulling/SemanticProgressThrottle.swift` (nouveau) | Classement, attente, échéance, annulation. Horloge remplaçable pour les tests. |
| `SemanticSearchSession.swift` | `publishProgress`, appel de `didPublish` dans `publish`, rappels de l'indexeur branchés sur `publishProgress`, `hasLiveTasks` inclut la tâche du régulateur. |
| `Tests/MediaHubCullingTests/SemanticProgressThrottleTests.swift` (nouveau) | Classement, attente, dernière valeur, repos, changement de run, arrêt. |
| Banc 099 | `AnalysisPublisher` passe par `publishProgress`, l'entrée des rappels de l'indexeur ; intervalle réglable (`MEDIAHUB_BENCH_PROGRESS_INTERVAL`) pour le choix de la cadence. |

## Choix de la cadence

Mesuré sur le banc avant de fixer la valeur ([measures.md](measures.md), §2) : 0,1, 0,25 et 0,5 s. 0,5 s retenue : c'est la seule qui ramène les deux modes près du repos ; même cadence que le panneau d'analyse (`panelRefreshDue`, 044) ; à 20 photos/s, le compteur avance de 10 photos à chaque mise à jour.

## Contrôle de constitution

| Principe | Respect |
|---|---|
| V (fil principal) | Moins de travail sur le fil principal ; rien d'ajouté. La tâche d'échéance est sur l'acteur principal, annulée à chaque publication immédiate et à l'arrêt. |
| VI (tests) | Horloge de décision figée ; aucune durée assertée. Contrôle par mutation : sans l'abandon de l'attente à la publication immédiate, 4 tests sur 6 échouent. |
| VII (localisation) | Aucun texte visible. |
| VIII (publications, état) | Le régulateur a un propriétaire unique (la session), pas d'état global. Pas de nouveau cache. `SemanticSearchSession.swift` reste sous 500 lignes (499). Mesure avant/après sur le banc. |
