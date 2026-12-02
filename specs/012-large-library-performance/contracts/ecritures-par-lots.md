# Contrat : écritures par lots, publication et mise à jour de la grille

**Date** : 2026-12-02. **Statut** : appliqué et clos avec la slice le 2026-12-02. Ce contrat fixe les **garanties** observables et le **vocabulaire d'issue**. Les noms de types (`KeywordBatchOutcome`, `GridUpdatePlan`, etc.) sont ceux du code. Chaque garantie a un test nommé dans `plan.md` (matrice). L'essai T003 est consigné dans `research.md`, § 5, et dans `verification.md`.

## 1. Garanties communes à tout lot

| # | Garantie | Test (famille) |
|---|---|---|
| W1 | **Une photo est écrite entièrement ou pas du tout** : toutes ses lignes (`src_meta`, `src_sidecar`, `src_keyword`, `src_tag`, personnes) ou aucune. | échec au milieu |
| W2 | **Une photo non validée n'est jamais comptée.** Aucun compteur (lues, rangées, en échec, progression, `found`) ne dépasse le nombre de photos d'**écritures validées**, plus les photos écartées **sans écriture** quand le compteur le dit. | échec du lot, échec de validation |
| W3 | **Une lecture périmée est refusée dans la transaction** : `src_meta.read_at` postérieur à `read.readAt` → `.stale`, rien d'écrit pour cette photo, pas comptée. | résultat périmé |
| W4 | **Aucune écriture dans `cull_decision` ni `cull_member`**, aucun fichier touché. Relevé complet avant / après. | décisions et appartenances |
| W5 | **Aucune transaction ne commence après qu'une annulation a été constatée.** Une transaction déjà commencée se termine (validée ou annulée) entièrement. | annulation |
| W6 | **Aucune lecture d'une portée abandonnée n'est écrite** (annulation, relance, changement de bibliothèque). | annulation, changement de bibliothèque |
| W7 | **La dernière valeur du catalogue est toujours publiée** ; une valeur égale à la précédente ne l'est pas. | publication |
| W8 | **Un lot vide n'ouvre aucune transaction.** | lot vide |

## 2. Issues d'un lot de lectures

`writeKeywordReads(_:)` (nom proposé) renvoie une issue parmi quatre. **Aucune** n'est « un tableau de résultats ou une erreur » sans distinction.

| Issue | Ce qui s'est passé | Photos écrites | Compteurs |
|---|---|---|---|
| `validated(results)` | toutes les photos traitées, transaction validée | toutes celles dont le résultat est `.written` | + `.written` seulement (`.stale` et `.photoNotFound` ne comptent pas) |
| `photoFailed(validated: results, photoID, error)` | l'écriture de **cette** photo a échoué ; son point de sauvegarde est annulé ; la transaction **reste ouverte**, les photos **précédentes** sont **validées avec le lot** ; les **suivantes** ne sont pas traitées ; le lot s'arrête | les précédentes seulement | + les `.written` des précédentes ; la photo en échec et les suivantes : **non comptées** |
| `batchFailed(error)` | le moteur a **annulé toute la transaction** (disque plein, annulation d'office : `db.isInsideTransaction == false`) **(T003)** | **aucune** | **aucune** photo du lot |
| `commitFailed(error)` | toutes les photos ont été écrites **dans** la transaction, mais la **validation** a échoué **(T003)** | **aucune** | **aucune** photo du lot ; **les résultats calculés dans la transaction sont jetés** |

Règles :

- L'issue `photoFailed` n'est produite que **si la transaction est encore vivante** après l'erreur **ET** si elle est ensuite **validée**. Si la validation échoue après un `photoFailed`, l'issue **finale** est `commitFailed` (aucune photo écrite, aucun compteur).
- Une **erreur de validation d'entrée** (`invalidRead`, lecture d'image non lue avec valeurs d'image, etc.) est un **échec d'une photo** : elle est détectée **avant** toute écriture de cette photo et **dans** la transaction du lot.
- Au **premier** échec d'une photo le lot s'arrête et l'indexeur renvoie `.catalogFailed(read: n, message:)` où `n` ne compte que des photos **validées** (comportement actuel conservé : un échec du catalogue arrête la lecture ; les photos validées restent).
- Les photos d'un lot qui sont **déjà** dans le catalogue avec une lecture plus récente donnent `.stale` : **pas un échec**.
- `writeKeywordRead(_:forPhoto:)` (une photo) reste **tel quel** pour ses appelants : signature, erreurs levées, résultats. Il peut être réalisé comme un lot d'**une** photo seulement si ses tests existants passent **sans changement d'assertion** (`KeywordCatalogTests`, `PeopleCatalogTests`).

## 3. Découverte

- `catalog.upsertPhotos` **reste** « un lot = une transaction, tout ou rien », avec les observations d'identité (008) dans la **même** transaction.
- Tailles de lot : premier lot = `batchSize` (20 par défaut) ; ensuite la taille **double** après chaque lot validé jusqu'à `maximumBatchSize` (point de départ 500, **fixé par la mesure M-D**). Un plafond inférieur à `batchSize` vaut `batchSize`.
- `found` n'augmente qu'**après** la validation d'un lot. Un échec de lot : la découverte renvoie `.failed`, **les lots précédents restent**, `found` ne compte pas le lot en échec.
- À l'annulation : les photos accumulées non écrites sont **abandonnées** (comportement actuel). Aucun lot ne commence après l'annulation constatée (W5).
- La réconciliation de fin de découverte (retrait des photos disparues, rapprochements 008) est **inchangée** et reste en **une** transaction après une découverte **complète**.

## 4. Politique de rangement de l'indexeur (formulation précise)

Constantes (points de départ, fixés par la mesure) : `batchSize` = nombre maximal de photos par lot (50) ; `maximumWriteDelay` = 0,25 s ; instant de référence `lastWrite` = **début de la lecture**, puis la **fin** de chaque rangement.

Le lot en attente est rangé **si et seulement si** l'une de ces conditions est vraie à l'**un des points de contrôle** :

1. **Lot plein** : le lot contient `batchSize` photos ;
2. **Délai dépassé** : au moment du contrôle, `maintenant − lastWrite ≥ maximumWriteDelay` ;
3. **Fin de la lecture** : toutes les photos à lire ont été traitées.

**Points de contrôle** : **uniquement** après qu'une photo a été lue et ajoutée au lot. Il n'y a **aucune minuterie**, **aucun rangement pendant la lecture d'un fichier**, **aucun contrôle pendant une écriture**.

Conséquences, **dites telles quelles** :

- Le délai de 0,25 s est un **seuil de déclenchement évalué entre deux lectures**, **pas une garantie de publication toutes les 0,25 s**.
- L'intervalle maximal entre deux rangements est d'environ **0,25 s + la durée de lecture d'une photo + la durée d'une écriture**. Avec un disque lent ou une grosse image, il peut être **beaucoup plus long**.
- Si la lecture d'une photo est très lente, **rien** n'est rangé ni publié pendant cette lecture.
- Une publication à l'interface suit la **validation** (observation asynchrone) ; son instant **n'est pas garanti**.
- À l'annulation constatée à un point de contrôle ou avant l'écriture : les photos du lot en attente sont **abandonnées** ; **aucune** transaction ne commence (W5, W6). Elles sont relues à la passe suivante (la règle de relecture de la 003 s'applique : pas de ligne `src_meta`).
- Un **échec** (§ 2) arrête la lecture ; les photos lues du lot en attente après l'échec ne sont **pas** écrites.

**Progression** : `progress(done, total)` annonce `done` = photos dont l'issue est **définitive** : photos d'**écritures validées** + photos écartées sans écriture (fichier disparu : `notReread`). Une photo lue mais dont le lot n'est pas encore validé **n'est pas** dans `done`. La progression avance donc **par à-coups** (lot, ou délai) ; l'interface la lisse déjà (`ProgressThrottle`).

Seam de test (aucune modification du comportement) : l'indexeur reçoit l'**horloge** et la **durée maximale** en paramètres avec des valeurs par défaut ; le lecteur de métadonnées est déjà injectable (`KeywordMetadataReading`).

## 5. Publication de la liste des photos

- `observePhotos(inLibrary:onChange:)` ne publie une valeur que si `[Photo]` **diffère** de la valeur précédemment publiée (`Equatable` sur **tous** les champs).
- La **première** valeur est **toujours** publiée (y compris `[]`), pour que `photosLoaded` passe à `true`.
- Une relance de l'observation (nouvelle bibliothèque, relance de la même) republie sa valeur initiale.
- Aucun filtrage de cadence (FR-011).
- Les observations `observeLibraries` et `observePhotoCounts` **ne changent pas**.

## 6. Évolution de la règle « une photo par transaction »

**Sans réécrire** les documents historiques. Tableau de correspondance :

| Où | Texte historique (conservé) | État sous la 012 |
|---|---|---|
| `specs/003-photo-keywords/tasks.md`, T017 | « lots de 20, une photo par transaction » | **Remplacé** par « un lot par transaction, une photo par point de sauvegarde ». Le lot de 20 n'est plus la taille écrite. |
| `specs/003-photo-keywords/data-model.md`, V5 | « l'écriture d'une photo … est **une transaction** : une photo n'est jamais à moitié lue » | **Invariant conservé** (W1). La **transaction** contient désormais plusieurs photos ; chacune est protégée par son point de sauvegarde. |
| `specs/003-photo-keywords/contracts/lecture-mots-cles.md`, atomicité | « l'écriture d'une photo est une transaction » | idem |
| `specs/003-photo-keywords/spec.md`, cas « arrêt de l'application » | « les lignes déjà écrites sont complètes (une transaction par photo) » | **Vrai encore** : aucune photo à moitié écrite. **Différence** : un lot **non validé** est absent **en entier** ; jusqu'à un lot de photos est relu à la passe suivante. |
| `specs/006-people-from-metadata/spec.md`, FR-017 | « la lecture d'une photo (mots-clés **et** personnes) … **une seule transaction** » | **Invariant conservé** : mots-clés et personnes d'une photo sont dans le **même point de sauvegarde**, donc dans la **même** transaction de lot. |
| Commentaires de `KeywordIndexer` et de `writeKeywordRead` | « une photo par transaction » | à **mettre à jour** à l'implémentation (T016) ; la trace de la décision est ici. |

Raison de l'évolution : chaque transaction fait relire leurs requêtes aux observations actives du catalogue ; une transaction par photo, avec ces observations, a coûté environ **70 fois plus** que le même travail sans observation dans la mesure de l'analyse (281 s contre 3,9 s, **état antérieur, données synthétiques, non reproduite ici**). La slice la **remesure** (M-C) avant et après.

## 7. Mise à jour de la grille

Règle **pure**, sans AppKit : `plan(old, new, maximumIndividual) →` l'un de :

| Décision | Condition | Effet |
|---|---|---|
| `unchanged` | listes **égales** (mêmes identifiants, même ordre, mêmes valeurs) | rien |
| `cells(removals, insertions, reloads)` | les identifiants communs gardent le **même ordre relatif** ; `|removals| + |insertions| ≤ maximumIndividual` ; pas de doublon | suppression et insertion de ces cellules ; rechargement des cellules **à identifiant constant et valeur différente** |
| `reload` | ordre relatif des communs différent ; **ou** trop de changements ; **ou** doublon d'identifiant | rechargement complet |

Garanties : le **résultat appliqué** (suppressions, insertions, rechargements) donne **exactement** la nouvelle liste, dans l'ordre ; coût **linéaire** ; **aucun arrêt** sur doublon ; **jamais** une cellule affichant une autre photo que la sienne.

Effets sur l'état **hors de la règle** (testés sur la vraie grille) : la **sélection** du modèle est reposée en entier après toute mise à jour ; la **principale** est distinguée ; la **grille ne publie pas** de changement de sélection pendant `apply` ; le défilement ne suit que **la nouvelle principale** (FR-006).
