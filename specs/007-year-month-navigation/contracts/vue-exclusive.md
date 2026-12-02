# Contrat : une seule logique de choix de vue

**Statut (2026-12-02)** : validé par l'utilisateur ; implémenté et clos le 2026-12-02 (voir `tasks.md`). Ce contrat est celui de la **mise en commun** (tâches T007 à T009) ; il ne change **aucun comportement visible** des slices 001 à 006 (SC-007).

## 1. Les vues

Une bibliothèque affichée a **une** vue à la fois :

| Vue | Entrée (point d'entrée public, **inchangé**) | Sortie (**inchangée**) | Données propres |
|---|---|---|---|
| Bibliothèque entière | `select(libraryID:)` ; sortie des autres | — | aucune |
| Filtre par mot-clé | `applyKeywordFilter(pathKey:components:)` | `clearKeywordFilter()` | `keywordFilter`, `filteredPhotoIDs`, observation du filtre |
| Collection intelligente | `selectCollection(id:)` | `leaveCollection()`, `clearKeywordFilter()` | comme le filtre + `activeCollectionID` |
| Collection manuelle | `selectManualCollection(id:)` | `leaveCollection()`, `clearKeywordFilter()` | `memberPhotoIDs`, observation des membres, `activeCollectionID` |
| Personne | `selectPerson(nameKey:displayName:)` | `leavePerson()`, `leaveCollection()` | `activePerson`, `personPhotoIDs`, observation |
| **Période (nouvelle)** | `selectPeriod(_:)` | `leavePeriod()`, `leaveCollection()` | `activePeriod` ; **aucune observation** |

Pas de combinaison : aucune entrée ne conserve la vue précédente.

## 2. Règle unique

Il existe **une** fonction privée, `replaceScope(with: ViewScope)`, par laquelle **passent toutes les entrées et toutes les sorties**. Elle fait, dans cet ordre, et **seulement** cela :

1. annuler les observations de la vue précédente (`filterSubscription`, `memberSubscription`, `personSubscription`) ;
2. remettre à zéro **tout** l'état de vue (`keywordFilter`, `filteredPhotoIDs`, `memberPhotoIDs`, `activePerson`, `personPhotoIDs`, `activeCollectionID`, `activePeriod`) ;
3. installer l'état de la nouvelle vue ;
4. recalculer la grille **une seule fois** (`recomputeDisplayedPhotos()`) : la sélection est conservée si sa photo est dans la grille, vidée sinon ;
5. rendre le clavier à la grille (`requestGridFocus()`).

Ce que les appelants gardent à leur charge, **avant** `replaceScope` : la **préparation** qui peut échouer (la requête des identifiants d'un filtre, des membres ou d'une personne). En cas d'échec, `replaceScope` n'est **pas** appelée : la vue précédente reste, une erreur est signalée (comportement existant : « pas de vue à moitié appliquée »). L'observation de la nouvelle vue est **installée après** `replaceScope`.

Ce qu'elle **ne** fait **pas** : décider des textes, lire le disque, écrire dans le catalogue, toucher aux décisions, aux collections, à leurs appartenances, aux mots-clés ou aux personnes.

## 3. Calcul de la grille

`recomputeDisplayedPhotos()` devient **un seul `switch`** sur la vue active :

| Vue | `displayedPhotos` |
|---|---|
| bibliothèque | `photos` |
| mot-clé / collection intelligente | `photos` filtrées par `filteredPhotoIDs` |
| collection manuelle | `photos` filtrées par `memberPhotoIDs` |
| personne | `photos` filtrées par `personPhotoIDs` |
| période | `photos` filtrées par `PeriodIndex.placements` et `PeriodSelection` (**en mémoire**, sans requête, sans disque) |

Toujours **dans l'ordre de `photos`**. Si la photo sélectionnée n'est pas dans le résultat, la sélection est vidée (elle ne passe jamais d'elle-même à une autre).

## 4. Invariants (testés)

- **I1** : à tout instant, au plus **une** vue est active ; les huit transitions (période → X) et (X → période) pour X dans {filtre, collection intelligente, collection manuelle, personne} ne laissent **que** la dernière active (état, barre, grille, observations).
- **I2** : chaque entrée ne recalcule la grille qu'**une fois** (pas de grille intermédiaire montrant la vue précédente moins un critère).
- **I3** : après `replaceScope(with: .library)`, `displayedPhotos == photos` et la sélection est conservée.
- **I4** : une entrée dont la préparation échoue ne change **rien** (vue, sélection, grille).
- **I5** : changer de bibliothèque remet **toute** la vue à `.library` et vide la période, comme il vide le filtre aujourd'hui ; une relance de la **même** bibliothèque garde sa vue (comportement actuel).
- **I6** : la vue affichée **ne se ferme jamais seule** (personne à « 0 », collection manuelle sans photo présente, période vide) ; elle se ferme par son bouton, par la ligne de la bibliothèque (collection, personne, période) ou par le choix d'une autre vue.
- **I7** : une observation d'une vue quittée ne modifie plus rien (aucun rappel tardif après `replaceScope`).
- **I8** : aucune écriture dans le catalogue, aucun fichier ouvert, par une entrée ou une sortie de **période**.

## 5. Garde-fou de réalisation

1. **Avant** de modifier `MediaHubCullingApp.swift` : écrire et **voir passer au vert, sur le code actuel**, `ScopeTransitionTests` (matrice des quatre vues existantes, I1 à I7 pour elles : T002).
2. Modifier le code (T007 à T009) : les tests de caractérisation et les ~600 tests existants restent verts **sans changer une assertion**.
3. Seulement ensuite : ajouter la période (T012 et suivantes).
4. Si un test existant doit changer, **s'arrêter**, consigner la raison dans `verification.md`, et la présenter à l'utilisateur.

## 6. Hors périmètre (volontairement)

Un système de critères combinables (ET/OU), l'historique des vues, la mémorisation de la vue au relancement, le retour « en arrière » entre vues, la refonte des propriétés publiées (`keywordFilter`, `memberPhotoIDs`, `activePerson`, `activeCollectionID` **restent**, lues par les vues et par les tests).
