# Feature Specification: Le dernier changement gagne pour les décisions

**Feature Branch**: `092-dernier-changement-decisions` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Close le 2026-12-18 (contrôle manuel réussi)

**Input**: décision de l'auteur du 2026-12-18 : appliquer aux décisions (`digiKam:PickLabel`) la règle des notes de la slice [072](../072-regle-unique-relecture/spec.md), « la règle seule ». Tout le code des conflits de décisions est retiré, dans `AppModel` et ailleurs. `pickSync` (passe de lecture séparée) et `writeSelectedPick` restent. La lecture des étiquettes pendant la découverte n'est pas dans cette slice. Dans la même slice : retrait de `selectedClearHighlighted` (code mort) et du cas `.conflict` de `ratingSync`, s'il est un reste de l'ancien système de notes.

**Constat avant** (2026-12-18) :

- `PickSyncRules.reconcile` produit `.hold(.conflict)` dans deux cas. Premier cas : Culling et le fichier ont changé tous les deux, vers des valeurs explicites différentes, depuis le dernier couple synchronisé. Second cas : première lecture, une décision locale et une étiquette explicite différente.
- `PickSyncRules.writeGate` produit `.conflict` quand le fichier a changé ailleurs avec une autre valeur explicite, ou quand il porte une valeur invalide. Le coordinateur enregistre alors `notePickConflict`.
- Un conflit affiche dans l'inspecteur « L'image indique … » avec « Garder Culling » (écriture forcée, `keepLocalPick`) et « Prendre celle de l'image » (`adoptFilePick`). La barre d'état de la bibliothèque affiche « N conflits » et un bouton « Voir » (`showNextPickConflict`, `nextPickConflict`).
- `force` ne sert qu'à « Garder Culling ».
- `RatingRelation.conflict` n'est plus produit depuis la 072. La migration v21 a rapproché les lignes anciennes. `AppModel.agreedButNotRecorded` le teste encore.
- `AppModel.selectedClearHighlighted` n'a aucun appelant. `PickSyncText.decisionName` non plus.
- Le principe IV (exception `digiKam:PickLabel`, version 2.5.0) dit encore : « les deux restent visibles et aucun n'est choisi à la place de la personne ».

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une décision changée ailleurs est adoptée sans question (Priority: P1)

Une photo est « à revoir » dans Culling, puis la personne la passe à « conserver ». Avant l'écriture, digiKam la marque « rejeter ». À la relecture, Culling montre « rejeter ». Il n'y a ni conflit ni choix à faire.

**Independent Test**: règles pures `PickSyncRules.reconcile` ; catalogue `applyPickReads`.

**Acceptance Scenarios**:

1. **Given** un couple synchronisé (conserver, conserver), une décision locale « à revoir » pas encore écrite et un fichier passé à « rejeter », **When** la relecture a lieu, **Then** la décision de Culling devient « rejeter » et l'état est « synchronisé ».
2. **Given** le même couple, une décision locale « à revoir » et un fichier passé à « à revoir », **When** la relecture a lieu, **Then** rien ne change pour la décision et l'état est « synchronisé » (comportement actuel).
3. **Given** une décision locale changée et un fichier dont l'étiquette n'a pas changé, **When** la relecture a lieu, **Then** la décision locale reste et attend d'être écrite (comportement actuel).
4. **Given** un fichier dont l'étiquette devient absente ou invalide, **When** la relecture a lieu, **Then** la décision locale n'est pas remplacée (comportement actuel).

### User Story 2 - Première lecture : la décision posée dans Culling reste (Priority: P1)

Une photo reçoit une décision dans Culling avant que son étiquette ait été lue. Son fichier porte une autre valeur explicite. La décision de Culling reste et attend d'être écrite, comme une note en 072. La valeur vue dans le fichier devient la référence : si elle change ensuite ailleurs, c'est cette nouvelle valeur qui gagne.

**Independent Test**: règles pures ; catalogue.

**Acceptance Scenarios**:

1. **Given** une décision locale « à revoir » sans couple synchronisé et un fichier lu à « conserver », **When** la première lecture a lieu, **Then** la décision reste « à revoir », l'état est « à écrire », et « conserver » est retenu comme dernière valeur du fichier.
2. **Given** cet état, **When** une relecture voit « rejeter », **Then** la décision devient « rejeter ».
3. **Given** cet état, **When** la personne choisit « Enregistrer dans l'image », **Then** « à revoir » est écrit (le fichier n'a pas changé depuis la lecture).

### User Story 3 - Une écriture ne passe jamais sur une version plus récente (Priority: P1)

Juste avant d'écrire, Culling relit l'étiquette. Le fichier a pu changer depuis la dernière valeur connue, vers une autre valeur explicite. Dans ce cas, rien n'est écrit et cette valeur devient celle de Culling, sans échec ni choix.

**Independent Test**: `PickSyncRules.writeGate` ; `PickWriteModelTests` (fichier réel, modèle).

**Acceptance Scenarios**:

1. **Given** une décision « conserver » écrite, puis un fichier réécrit ailleurs à « à revoir », **When** la personne pose « rejeter », **Then** le fichier garde « à revoir », la décision de Culling devient « à revoir », aucun avis n'est affiché et aucune écriture ne reste en attente.
2. **Given** un fichier changé ailleurs dont l'étiquette est invalide, **When** une écriture se présente, **Then** rien n'est écrit et l'échec « Le fichier a changé pendant l'écriture » est noté, avec « Réessayer » (comme aujourd'hui pour un changement externe sans valeur à adopter).
3. **Given** un fichier inchangé depuis la dernière lecture, qui porte une valeur invalide, **When** la personne pose une décision, **Then** la décision est écrite : le geste est le dernier changement.
4. **Given** plusieurs décisions rapides, ou un fichier que cette file vient d'écrire, **Then** le comportement actuel ne change pas (`testRapidDecisionsOnOnePhotoLeaveTheLastOneInTheFile`, `testNextDecisionFollowsTheFileThisQueueWroteWhenItCouldNotBeObserved`).

### User Story 4 - Plus aucune trace de conflit à l'écran (Priority: P2)

Disparaissent :

- l'avis « L'image indique … » et ses boutons « Garder Culling » et « Prendre celle de l'image » ;
- dans la barre d'état, « N conflits » et le bouton « Voir ».

Restent :

- les autres avis de décision (à écrire, absente du fichier, valeur invalide, format non modifié, image illisible, échec avec « Réessayer ») ;
- la progression de la vérification ;
- le décompte des échecs d'écriture.

**Independent Test**: compilation (les symboles disparaissent) ; `LocalizationCatalogTests` (clés retirées en français et en anglais) ; contrôle manuel.

### User Story 5 - Les conflits déjà enregistrés sont rapprochés (Priority: P2)

Un catalogue ouvert après la mise à jour ne garde aucune ligne en conflit. Une étiquette de fichier explicite est adoptée. Une étiquette invalide laisse la décision locale, avec l'état « invalide ».

**Independent Test**: migration v26, rejouée sur un catalogue de test (même méthode que v21).

## Requirements *(mandatory)*

- **FR-001** : `PickSyncRules.reconcile` ne produit plus de conflit. Quand le fichier a changé vers une valeur explicite depuis le couple synchronisé, cette valeur est adoptée, même si la décision locale a changé aussi.
- **FR-002** : à la première lecture, une décision locale différente d'une valeur explicite du fichier reste, avec l'état « à écrire ». Le couple retenu est (valeur du fichier, décision qu'elle porte).
- **FR-003** : `PickSyncRules.writeGate` ne produit plus de conflit. Les cas suivants changent :
  - fichier changé depuis le geste avec une autre valeur explicite, différente de la valeur retenue : pas d'écriture, la valeur du fichier est adoptée (`adoptFile`) ;
  - fichier changé avec une valeur invalide : `externalChange` ;
  - fichier inchangé avec une valeur invalide : écriture ;
  - fichier inchangé, jamais synchronisé, valeur explicite différente : écriture.

  Le paramètre `force` disparaît.
- **FR-004** : l'adoption à l'écriture met la décision du catalogue à la valeur du fichier et le couple à « synchronisé ». Elle n'a lieu que si aucun geste plus récent n'attend pour cette photo (époque courante).
- **FR-005** : `PickRelation.conflict` et `PickWriteGate.conflict` disparaissent. La contrainte `CHECK` de `cull_pick_sync` garde `'conflict'`, sans recréer la table, comme la 072 pour les notes.
- **FR-006** : la migration `v26-pick-conflicts-adopt` rapproche chaque ligne `relation = 'conflict'`. Une étiquette explicite est adoptée (décision et couple). Une étiquette invalide passe à `invalid`. Toute autre ligne passe à `needsWrite`. Aucun fichier n'est lu.
- **FR-007** : retirés : `notePickConflict`, `nextPickConflict`, `adoptPickFile` (remplacé par l'adoption interne de FR-004), `PickAttention.conflicts` et ses requêtes, `AppModel.keepLocalPick`, `adoptFilePick` et `showNextPickConflict`. Le second bouton de l'avis de décision, `PickSyncText.conflicts`, `fileName` et `decisionName` sont retirés aussi, ainsi que le bandeau de conflits de `LibraryWindow` et les clés de traduction devenues inutiles.
- **FR-008** : `RatingRelation.conflict` disparaît. `agreedButNotRecorded` ne teste plus que `.needsWrite`. Une ligne ancienne encore à `'conflict'` se lit `unreadable` (repli existant), mais v21 les a déjà rapprochées.
- **FR-009** : `AppModel.selectedClearHighlighted` est retiré.
- **FR-010** : constitution 4.0.0 (MAJOR, une règle change de sens). L'exception `digiKam:PickLabel` du principe IV adopte la règle de la note : le dernier changement gagne, Culling n'écrit jamais sur une version plus récente, une valeur absente ou invalide ne remplace pas la décision locale.

## Hors périmètre

- La lecture des étiquettes pendant la découverte (la passe `pickSync` reste séparée).
- Les conflits de mots-clés (`KeywordWriteReconcile`, `cull_keyword.relation = 'conflict'`) : autre exception du principe IV, non modifiée.
- La forme de l'avis de décision (il reste dans `DecisionPanel`).

## Success Criteria *(mandatory)*

- **SC-001** : aucun symbole de conflit de décision dans `Sources/` (`grep -n "conflict" ` ne trouve plus rien lié aux décisions, hors `ON CONFLICT` SQL, CHECK historique et migration).
- **SC-002** : tests de caractérisation verts avant et après ; nouveaux tests rouges avant, verts après.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : nombre de lignes retirées et ajoutées, par fichier, consigné dans `verification.md`.
- **SC-005** : contrôle manuel par l'auteur (quickstart dans `tasks.md`), sur des copies, jamais sur un original.
