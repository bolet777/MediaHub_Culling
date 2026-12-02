# Research : Grandes bibliothèques, grille et écritures par lots

**Date** : 2026-12-02. **Statut** : préparée, **rien d'implémenté, rien de mesuré**. Les constats viennent de la **lecture** du code au commit `9c7918e` (011 close). Le point de départ est [docs/04-analyze-architecture.md](../../docs/04-analyze-architecture.md), écrit sur `58c0952` : ses mesures, ses tests et son code de remplacement portaient sur **cet état antérieur** et ne valident **pas** la 011 intégrée.

## 1. Ce que l'analyse proposait et ce que le code actuel montre

| # | Proposition de l'analyse | Constat dans le code actuel (`9c7918e`) | Verdict |
|---|---|---|---|
| 1 | Différence de la grille « en une passe, par ensembles », rechargement au-delà de 2 000 cellules ou si l'ordre change | `PhotoGridView.update(to:)` (`PhotoGrid.swift`, ~467–496) est **inchangée** par la 011 : `difference(from:)` sur les identifiants (quadratique), puis `Dictionary(uniqueKeysWithValues:)` (**s'arrête** si un identifiant est en double). La 011 a **ajouté** autour : `reflect(_:reveal:)` repose **toute** la sélection après `apply`, `refreshSelectionChrome()` parcourt **toutes** les photos. | **Reprise du principe, code adapté** : règle **pure** `GridUpdatePlan` testable sans AppKit (comme `SelectionRules`) ; identifiant en double → rechargement, jamais d'arrêt ; sélection et défilement **caractérisés avant** (T001). Le seuil de 2 000 est un **point de départ**. |
| 2 | Lots de découverte croissants 20 → 500 | `LibraryDiscovery.scanPhotos` : `pending.count >= batchSize` avec `batchSize = 20` constant ; `flush()` appelle `catalog.upsertPhotos`, **déjà une transaction par lot**, avec les observations d'identité de la 008 dans la même transaction (lignes ~148–159, ~193). Les tests passent `batchSize` 1, 5, 10 et 20 (`DiscoveryTests`, `RelocationDiscoveryTests`, `RelocationProposalDiscoveryTests`) : `batchSize` doit garder son sens. | **Reprise** : `batchSize` = taille du **premier** lot, plafond en paramètre ajouté **à la suite** des paramètres existants. Le plafond de 500 n'est **pas validé** : `upsertPhotos` fait des requêtes **par photo** (008) ; la durée d'une transaction de 500 photos est **mesurée** (M-D), pas supposée. |
| 3 | `.removeDuplicates()` sur `observePhotos` ; « la seule observation sans `.removeDuplicates()` » | Confirmé pour `observePhotos` (`Catalog.swift`, ~453–465 : aucune suppression de doublons). **Inexact** : `observeLibraries` et `observePhotoCounts` n'en ont pas non plus (valeurs petites : liste de bibliothèques, dictionnaire de comptes). | **Reprise pour `observePhotos` seule.** Les deux autres : **hors périmètre** (coût négligeable, aucun symptôme mesuré). |
| 4 | Redécouverte inchangée : « rappels reçus : 0 » avec `removeDuplicates` | Vrai **si** l'`upsert` ne change aucune valeur de `Photo` (`ON CONFLICT … DO UPDATE` réécrit les mêmes valeurs ; `mtime` en `Double` : égalité exacte). L'observation **relit** quand même toute la table à chaque transaction (hors fil principal) : `removeDuplicates` supprime la **publication**, pas la **relecture**. | **Reprise**, avec une réserve écrite : le gain en durée vient surtout de **lots plus gros** (moins de relectures), pas de `removeDuplicates`. Les deux sont mesurés **séparément** (M-B). |
| 5 | `writeKeywordReads` : un point de sauvegarde par photo, une transaction par lot, arrêt au premier échec | `writeKeywordRead` (`CatalogKeywords.swift`, ~86) : **une transaction par photo**, avec les personnes (006 FR-017) dans la même transaction. Le code proposé range correctement lots et points de sauvegarde, mais : (a) il **fusionne** échec du lot et échec de validation (`return ([], error)`) ; (b) l'indexeur **compte la progression à la lecture** (`progress(index + 1, …)`), donc avant la validation ; (c) l'annulation **range** les photos lues après coup. | **Reprise de la structure, trois écarts** (§ 3) : trois issues distinctes, progression = écritures validées, annulation = abandon. |
| 6 | `maximumWriteDelay` 0,25 s : « pour que l'interface reste à jour pendant une lecture lente » | Le contrôle n'est exécuté **qu'après la lecture d'une photo** : pendant une lecture lente, **rien** n'est rangé. L'affirmation est **trop forte**. | **Reformulée** (contrat § 4) : pas de promesse de cadence. |
| 7 | `KeywordIndexer.batchSize` « déclarée mais jamais lue » ; défaut 50 | Confirmé : `batchSize` existe (`KeywordIndexer.swift`, ~34–39), défaut **20**, jamais lu. | **Reprise** ; la valeur par défaut est **fixée par la mesure M-C / M-D**, 50 n'est qu'un point de départ. |
| 8 | « 9 observations de bibliothèque que pose `AppModel.select` » | `select(libraryID:)` en pose **8** par bibliothèque : photos, limites de lecture des mots-clés, personnes, limites des personnes, collections intelligentes, collections manuelles, décisions, aperçu des rapprochements. | **À recompter** au moment de la mesure ; le harnais utilise le **vrai** `AppModel.select`, pas une copie de la liste. |
| 9 | « Les écritures de décision sont synchrones sur le fil principal » | Confirmé : `decide` appelle `catalog.setDecision` directement (`MediaHubCullingApp.swift`, ~1650–1660) ; la 011 a gardé l'écriture groupée **synchrone** (seuil de 100 ms, jamais mesuré à grande échelle : `011/verification.md`). | **Hors périmètre** (les sortir du fil principal) ; **mesurée** (M-D) car des lots plus gros allongent l'attente. |
| 10 | « Aucun test nouveau n'a été écrit pour `writeKeywordReads` » ; « le disque plein n'a pas été provoqué » | Aucun test de lot n'existe (le code n'existe pas). `KeywordIndexingTests.testCancellationLeavesWholePhotosOnlyAndTheNextRunFinishes` couvre l'annulation à **une photo par transaction**. | **Tests dédiés** prévus (plan, matrice) ; échec du lot et de validation **provoqués** par déclencheur SQL et observateur de transaction (spike T003). |
| 11 | Mesures : 4,5 s (50 000), 17 s → 1 s (20 000), 281 s → 9 s | Mesures sur `58c0952`, une machine, données synthétiques, **catalogue seul**, build optimisé ; réserves de l'analyse elle-même (jeu de données exagérant, lecture des fichiers non mesurée). | **Aucune reprise comme preuve.** Protocole `measures.md`, état « avant » remesuré sur `9c7918e`. |

## 2. Ce que la 011 a changé autour de la grille (non couvert par l'analyse)

- `PhotoGridView.apply(…)` s'exécute à **chaque** `updateNSView`, donc à chaque publication du modèle. Il appelle désormais `reflect(…)` à chaque fois : parcours de **toutes** les photos pour reposer la sélection, puis `refreshSelectionChrome()` qui interroge `collectionView.item(at:)` pour **chaque** photo. Ce sont des coûts **linéaires** sur le fil principal, **non mesurés**. Ils ne sont **pas** le calcul quadratique visé.
- **Règle de décision** : la mesure M-A les inclut (durée de `apply` entière). Si, une fois la différence corrigée, ces parcours empêchent d'atteindre SC-001, la tâche T011 les **borne** (par exemple en ne parcourant que les cellules visibles) **dans la même fonction** et le dit dans `verification.md` ; sinon ils restent **hors périmètre**. Ce n'est pas une décision à demander.
- `reloadData()` **efface** la sélection d'`NSCollectionView` (d'après l'analyse, **à confirmer** par T001) ; `reflect` la repose ensuite (`selectionIndexPaths = target`). La sélection multiple, la principale et le défilement après un rechargement sont donc **observables aujourd'hui** (chemin « bibliothèque changée ») : T001 les **caractérise** pour le chemin « même bibliothèque, liste très différente », qui ne passe pas par `reloadData()` aujourd'hui.
- `recomputeDisplayedPhotos()` (modèle) refait une liste filtrée **O(n)** et applique `SelectionRules.afterViewChange` / `afterRefresh` : linéaire, conservé.

## 3. Écarts décidés par rapport à l'analyse (aucun n'est bloquant)

| Écart | Analyse | Cette slice | Raison |
|---|---|---|---|
| Progression | `progress(index + 1, total)` à la **lecture** | à la **validation** du lot, plus les photos écartées sans écriture | « Les compteurs n'annoncent que les écritures validées » (demande de l'utilisateur). |
| Annulation | « range les photos déjà lues » | **abandonne** les photos lues non rangées | « annulation et changement de bibliothèque n'introduisent pas d'écritures périmées » ; aujourd'hui, une photo lue annulée n'est **pas** écrite (contrôle avant l'écriture). Coût : au plus un lot à relire. |
| Issues d'un lot | `([results], failure)` ou `([], error)` | quatre issues **nommées** | distinguer échec d'une photo, du lot et de la validation. |
| Défilement après rechargement | « la mesure vérifie la sélection » | caractérisation **avant**, test **après** | la 011 a modifié la grille. |
| Plafonds | 500, 2 000, 50 | **points de départ**, règle de choix dans `measures.md` | pas de valeur « mesurée une fois sur une machine ». |

**Défaut retenu quand deux lectures sont possibles** (pas de question à l'utilisateur) : **abandon** à l'annulation ; **arrêt au premier échec** du catalogue (comportement actuel : `.catalogFailed`) ; **ne pas** limiter la cadence de publication.

## 4. Pistes examinées et écartées

| Piste | Raison de l'écart |
|---|---|
| Ne pas réécrire une ligne `src_asset` identique (`ON CONFLICT … DO UPDATE … WHERE` différence) pour éviter la relecture des observations | Efficace peut-être, mais **change la sémantique de l'`upsert`** et du sidecar 008 ; hors des quatre points demandés. À reprendre **seulement** si M-B montre que `removeDuplicates` + lots ne suffisent pas, et alors comme décision séparée. |
| Limiter la cadence de publication (au plus une toutes les 0,25 s) | Ajoute un état et une promesse que le code ne peut pas tenir ; le besoin est couvert par moins de transactions et moins de publications **inutiles**. |
| `removeDuplicates` sur `observeLibraries` et `observePhotoCounts` | Valeurs petites, aucun symptôme. |
| Sortir `decide` du fil principal | Refonte du flux de décision (002, 011). |
| Réutiliser l'état connu d'un fichier à la découverte (taille, date inchangées) pour éviter `ImageDecoder.isReadable` | Réduit le temps de **lecture des fichiers**, hors des quatre points ; à décider après mesure M-B (temps de fichiers), dans une autre slice. |

## 5. Questions techniques à trancher par un essai avant de figer le contrat (T003)

1. Après un échec **auto-annulant** (déclencheur `RAISE(ROLLBACK)`), GRDB `inSavepoint` relance-t-il une erreur exploitable, et `db.isInsideTransaction` vaut-il `false` ? L'analyse le suppose et ne l'a **pas** provoqué.
2. Un `TransactionObserver` qui lève une erreur dans `databaseWillCommit` produit-il bien un échec de **validation** distinct, sans écriture ? C'est le moyen retenu pour **tester** l'échec de validation sans modifier le code de production.
3. Un échec d'**une photo** (`RAISE(ABORT)` dans un déclencheur) annule-t-il bien **seulement** le point de sauvegarde de cette photo ?
4. L'observation `ValueObservation … .removeDuplicates()` reçoit-elle bien **une seule** valeur lors d'une redécouverte inchangée avec des lots croissants ?

Si une de ces réponses contredit le contrat, **ajuster le contrat et le plan avant** T008.

## 6. Évolution de la règle « une photo par transaction »

Les textes historiques disent **une photo par transaction** ou **une transaction par photo** : `specs/003-photo-keywords/tasks.md` (T017), `specs/003-photo-keywords/spec.md` (cas limite « arrêt de l'application »), `data-model.md` (V5), `contracts/lecture-mots-cles.md` (« l'écriture d'une photo est une transaction »), le commentaire de `KeywordIndexer`, et, pour la 006, FR-017 (« une seule transaction »). **Ils restent tels quels** : ils décrivaient l'état validé à leur date. Le tableau de correspondance est dans [contracts/ecritures-par-lots.md](contracts/ecritures-par-lots.md), § 6. L'invariant « une photo n'est jamais à moitié lue » est conservé ; seule la **granularité de la transaction** change, avec l'accord explicite de l'utilisateur sous les garanties de la demande.

## 7. Limites déclarées d'avance

Bibliothèques réelles de 50 000 photos ; disques lents ou réseau ; coût de lecture des fichiers (non réduit, non mesuré directement : il est **attribué par différence**, [measures.md](measures.md), § 3) ; mémoire des miniatures ; coût de redessin de SwiftUI ; VoiceOver ; rendu réel ; fermeture brutale de l'application pendant un lot (comportement attendu : lot absent en entier, **non éprouvé** par un arrêt réel).

## 8. Comportement actuel relevé (T001 et T003) et réponses aux questions du § 5

Relevé par `GridReloadCharacterizationTests` (6 tests verts sur `9c7918e`, code inchangé) :

- Sélection (100 photos dont une principale), puis ajouts et retraits : exacte dans les trois chemins (`apply` avec ajouts, avec retraits, rechargement complet par changement de bibliothèque).
- **Défilement** : l'origine de la zone visible (1200) est conservée **dans les trois chemins**, y compris `reloadData()` ; T011(a) (sauvegarde et restauration de l'origine) **n'est donc pas nécessaire** tant que ce relevé reste vrai (il reste couvert par ce test).
- `reloadData()` **seul** laisse 0 photo sélectionnée : confirmé ; c'est `reflect` qui repose la sélection.
- Inversion de l'ordre : chaque cellule correspond à la bonne photo (contrôle par `toolTip`). Modification d'une photo à identifiant constant : seule cette cellule change (`alphaValue` 0,55 → 1), les autres gardent leur identité d'objet.
- `onSelectionChange` n'est **jamais** publié par `apply` (0 publication).

Spike GRDB (`BatchWriteSpikeTests`, 4 tests verts) : les quatre réponses **confirment** le contrat, aucun ajustement :

1. `RAISE(ROLLBACK)` : l'erreur est relancée, `isInsideTransaction == false` ensuite, le `inSavepoint` suivant échoue (« Transaction was aborted ») ; l'implémentation lève donc une erreur dédiée sur `!isInsideTransaction` pour classer `batchFailed`.
2. Un `TransactionObserver` dont `databaseWillCommit` lève : `write` lève, **0** ligne écrite ; l'implémentation distingue `commitFailed` par un indicateur « fermeture terminée ».
3. `RAISE(ABORT)` annule **seulement** le point de sauvegarde de la photo en échec.
4. `removeDuplicates` : **une** seule publication pour une redécouverte inchangée.

Mesure « avant » : voir `measures-before.md` (grille quadratique, 1 000 publications et transactions à 20 000 en redécouverte inchangée, indexation plus que linéaire).
