---
description: "Task list for the large-library performance slice (bounded grid update, fewer list publications, discovery batch sizes, grouped metadata writes)"
---

# Tasks: Grandes bibliothèques, grille et écritures par lots

**Input**: Design documents from `/specs/012-large-library-performance/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ecritures-par-lots.md, measures.md, quickstart.md

**Statut** : **closes le 2026-12-02** (T001 à T025). Implémentée, testée, mesurée, et validée manuellement par l'utilisateur le même jour. Quatre contrôles distincts des tests et des mesures. **Réserves** : données synthétiques ; comparaison d'indexation à 5 000 photos ; référence à 20 000 interrompue au-delà de 120 s ; latence des décisions en hausse ; pas de vraie photothèque. Commit local dédié, aucun push.

**Tests** : proportionnés aux risques (constitution, principe VI) : tests **ciblés** pendant le développement (le fichier touché et ses dépendances) ; **une** passe complète et **une** compilation à la fin (T021) ; **trois** mutations ciblées au plus, sur copie jetable (T020) ; attentes asynchrones **bornées** avec échec explicite ; aucune pause arbitraire ; tout est temporaire ; **aucune bibliothèque, image, sidecar ni application installée réels** ; aucune installation dans `/Applications` ; **aucun `pkill`** ni terminaison de processus d'une autre session. Les tests existants **ne sont pas affaiblis** : une assertion ne change que parce qu'une **règle** change, et le changement est consigné dans `verification.md`.

**Ordre des mesures** : le harnais est écrit **d'abord** (T004) ; la mesure « avant » (T006) porte sur le code de production **inchangé** (`9c7918e`, vérifié par `git diff 9c7918e -- Sources` vide) et exige l'**accord** de l'utilisateur ; la mesure « après » (T022) emploie le **même** harnais.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]** : US1 (grille), US2 (publication et découverte), US3 (indexeur), US4 (réactivité et changement de bibliothèque)

## Phase 1: Préparation (aucun code de production)

- [X] T001 [P] **Caractériser la grille actuelle**, sans toucher à la production : écrire `Tests/MediaHubCullingTests/GridReloadCharacterizationTests.swift`, **vert sur le code inchangé** : (a) 100 photos sélectionnées (dont une principale), ajout de photos au milieu de la liste puis retrait : sélection, principale ; (b) **origine de la zone visible** avant / après, pour une mise à jour par cellules et pour le chemin « bibliothèque changée » (`reloadData`) ; (c) inversion de l'ordre à identifiants constants ; (d) état modifié à identifiant constant ; (e) `onSelectionChange` jamais appelé par `apply`. **Consigner dans `research.md`, § 2** si `reloadData()` efface la sélection et si l'origine bouge. Lancer, verts : `GridKeyboardTests`, `GridScrollTests`, `DecisionGridTests`, `SelectionGridTests`, `SelectionCharacterizationTests`, `ScopeTransitionTests`, `ScopeTransitionPeriodTests`, `PeriodGridTests`, `KeywordGridTests`, `PeopleGridTests`, `ManualCollectionGridTests`, `ViewerModelTests`, `CompareModelTests`.
- [X] T002 [P] **Caractériser les écritures actuelles** : lancer, verts, `KeywordCatalogTests`, `PeopleCatalogTests`, `KeywordIndexingTests`, `KeywordRefreshTests`, `PeopleIndexerTests`, `DiscoveryTests`, `DecisionDiscoveryTests`, `RelocationDiscoveryTests` ; **consigner** dans `research.md` (nouvelle section « Comportement actuel relevé ») : quand `progress` avance (à la lecture), ce que fait l'annulation (aucune photo lue non écrite), ce que fait un échec du catalogue (`.catalogFailed`), et les tests qui dépendent de la taille des lots (`batchSize` 1, 5, 10, 20).
- [X] T003 [P] **Spike GRDB** (`research.md`, § 5), par un test **jetable** `Tests/CullingCoreTests/BatchWriteSpikeTests.swift` : (1) `RAISE(ROLLBACK)` dans un déclencheur pendant `inSavepoint` : erreur relancée, `isInsideTransaction == false` ? ; (2) `TransactionObserver` qui lève dans `databaseWillCommit` : issue distincte, aucune ligne ? ; (3) `RAISE(ABORT)` : seul le point de sauvegarde de la photo est annulé ? ; (4) `ValueObservation … removeDuplicates()` : une seule valeur lors d'une redécouverte inchangée en lots croissants ? **Consigner la conclusion** dans `research.md` **avant** T008 ; si une réponse contredit le contrat, **ajuster `contracts/ecritures-par-lots.md` et `plan.md` d'abord**. Le test jetable est converti en tests permanents (T008, T012) puis retiré.
- [X] T004 [P] **Harnais de mesure** (`measures.md`) : `Tests/Support/PerformanceFixtures.swift`, `Tests/MediaHubCullingTests/PerformanceMeasureTests.swift` (M-A, M-A′), `Tests/CullingMediaTests/PerformanceCatalogMeasureTests.swift` (M-B, M-C, M-D), tous **sur demande** (`CULLING_PERF_MEASURE=1`), **sans assertion de durée**, **n'utilisant que l'API publique de `9c7918e`** ; sortie `PERF|…` ; **essai de fumée à 500 photos** pour valider le harnais **sans charge** ; consigner la **commande exacte** de build et d'exécution dans `measures.md`.
- [X] T005 [P] Écrire l'étape `--performance [dossier] [nombre]` de `Scripts/demo-library.sh` (petites images synthétiques, **5 000 par défaut**, plafond documenté ; dossiers `AAAA/MM` ; quelques XMP avec mots-clés ; mêmes refus que les démonstrations précédentes : marqueur, lien symbolique, hors temporaire, non vide ; **aucun `rm -rf`**) et `Tests/CullingMediaTests/PerformanceDemoFixturesTests.swift` (refus, génération réduite, aucune écriture hors du dossier temporaire).
- [X] T006 **Point d'arrêt « avant »** : présenter à l'utilisateur le **périmètre minimal** (M-A, M-C jeu varié, M-D1), la campagne complète, le **budget** (durée estimée après l'essai de fumée, espace disque temporaire, aucun processus d'une autre session touché) et **attendre son accord**. Après accord : vérifier `git diff 9c7918e -- Sources` **vide**, lancer le protocole, consigner `measures-before.md` **avec ses conditions**. **Ne rien mesurer sans accord.**

**Checkpoint** : T001 à T005 faits ; T001 et T002 verts sur le code **inchangé** ; T003 consigné ; T006 : `measures-before.md` **ou** décision de l'utilisateur de ne pas mesurer.

---

## Phase 2: Foundational (pur, hors fenêtre)

**⚠️ CRITICAL** : aucune histoire ne commence avant T007 à T009.

- [X] T007 [P] Écrire `Sources/CullingMedia/GridUpdatePlan.swift` (`data-model.md`, § 1 ; P1 à P8) et `Tests/CullingMediaTests/GridUpdatePlanTests.swift` : la **table** (identique, ajout, retrait, ajout et retrait, inversion, déplacement d'une photo, état modifié, borne `n` et `n + 1`, doublon, listes vides) ; **500 séquences pseudo-aléatoires à graine fixe** comparées à un **modèle de référence** qui **applique** le plan et compare à la nouvelle liste (aucun appel à `difference(from:)` dans le modèle de référence **ni** dans le code).
- [X] T008 Dans `Sources/CullingCore/CatalogKeywords.swift` : **extraire** le corps de `writeKeywordRead` en `storeKeywordRead` (statique, **sans changement de logique**), puis `writeKeywordReads(_:)` et `KeywordBatchOutcome` (`contracts/ecritures-par-lots.md`, § 2 ; K1 à K9). Lancer **d'abord** `KeywordCatalogTests` et `PeopleCatalogTests` (verts sur le corps extrait, **sans changement d'assertion**). Écrire `Tests/CullingCoreTests/KeywordBatchWriteTests.swift` : **succès**, **échec au milieu du lot** (déclencheur `RAISE(ABORT)`), **annulation globale** (`RAISE(ROLLBACK)`), **échec de validation** (observateur de transaction), **résultat périmé**, photo disparue, doublon, lot vide, équivalence avec `writeKeywordRead`, **relevé complet `cull_decision` / `cull_member` / tables de lecture avant / après**, comptage des transactions. **Dépend de T003.**
- [X] T009 [P] Écrire `Sources/CullingMedia/DiscoveryBatchSchedule.swift` et `IndexerBatchPolicy.swift` (`data-model.md`, § 1) et `Tests/CullingMediaTests/DiscoveryBatchScheduleTests.swift`, `IndexerBatchPolicyTests.swift` (20, 40, … 500 ; plafond inférieur au premier lot ; 44 lots à 20 000 ; lot plein, délai, fin, rien en attente).

**Checkpoint** : T007 à T009 verts ; **aucun test existant modifié**.

---

## Phase 3: User Story 1 - Changer de vue sans geler la fenêtre (Priority: P1) 🎯 MVP

**Goal** : grille à coût **linéaire**, sélection, principale et défilement conservés. **Aucune écriture.**

**Independent Test** : `quickstart.md`, contrôle 1 ; `GridUpdateTests` ; M-A.

- [X] T010 [US1] Dans `Sources/MediaHubCulling/PhotoGrid.swift` : `update(to:)` applique `GridUpdatePlan` (`unchanged` / `cells` / `reload`) ; borne `maximumIndividual` en constante nommée (2 000, point de départ) ; `apply(…)` et `reflect(…)` **inchangés** dans leur rôle (la grille ne publie pas de changement de sélection). Écrire `Tests/MediaHubCullingTests/GridUpdateTests.swift` : sélection multiple et principale après chaque cas du plan ; **cellule ↔ photo** vérifiée pour toutes les cellules visibles après inversion ; état modifié ; borne franchie ; doublon sans arrêt ; `onSelectionChange` jamais appelé. Lancer **à chaque étape** les suites de T001 : **vertes sans changement d'assertion**.
- [X] T011 [US1] **Défilement et coûts linéaires** : (a) si T001 a montré qu'un rechargement déplace l'origine de la zone visible, sauvegarder et restaurer l'origine (bornée) **autour du rechargement**, avec test ; (b) **seulement si** une mesure intermédiaire **demandée à l'utilisateur** (M-A, périmètre minimal) montre que `reflect` / `refreshSelectionChrome` empêchent d'atteindre A1 / A2, les **borner** (par exemple aux cellules visibles) dans `PhotoGrid.swift`, avec test, et le dire dans `verification.md` ; sinon **ne rien changer** (hors périmètre).

**Checkpoint (jalon)** : US1 **essayable seule** (contrôle manuel 1) ; suites de T001 **toujours vertes**.

---

## Phase 4: User Story 2 - Redécouvrir sans republier inutilement (Priority: P2)

- [ ] T012 [US2] Dans `Sources/CullingCore/Catalog.swift` : `observePhotos` + `.removeDuplicates()` ; écrire `Tests/CullingCoreTests/PhotoObservationTests.swift` (première valeur toujours publiée, y compris `[]` ; redécouverte inchangée en lots : **une seule** publication ; une photo modifiée : une publication ; changement de chemin à identifiant constant : publication ; **dernière valeur = état final du catalogue**). Lancer **d'abord** `DecisionDiscoveryTests`, `KeywordFilterTests`, `ScopeTransitionTests`. **Dépend de T003 (4).**
- [X] T013 [US2] Dans `Sources/CullingMedia/Discovery.swift` : lots **croissants** par `DiscoveryBatchSchedule` ; paramètre de plafond ajouté **à la suite** des paramètres existants ; `batchSize` = taille du premier lot. **Relire** `DiscoveryTests`, `RelocationDiscoveryTests`, `RelocationProposalDiscoveryTests` (tailles de lot 1, 5, 10, 20) : une assertion ne change que si la **règle** change (consignée). Écrire `Tests/CullingMediaTests/DiscoveryBatchTests.swift` : calendrier **observé** par comptage de transactions, `found` validé seulement, **échec au milieu** (déclencheur SQL sur `src_asset`) : lots précédents conservés, lot en échec absent, `found` exact ; annulation : photos accumulées abandonnées, aucun lot après ; identifiants, décisions, appartenances conservés ; relevé `cull_*` avant / après.

**Checkpoint** : US2 essayable (contrôle manuel 2).

---

## Phase 5: User Story 3 - Lire les mots-clés par lots (Priority: P3)

- [X] T014 [US3] Dans `Sources/CullingMedia/KeywordIndexer.swift` : accumulation `waiting`, `IndexerBatchPolicy` **après** la lecture d'une photo, horloge et délai **injectés** (valeurs par défaut), annulation vérifiée **juste avant** d'ouvrir la transaction, `done` incrémenté **après** une issue validée seulement, **abandon** de `waiting` à l'annulation, `.catalogFailed(read: n)` avec `n` = photos validées, `progress` = validées + écartées (contrat § 4). `KeywordIndexing` (protocole) **inchangé**.
- [X] T015 [US3] Écrire `Tests/CullingMediaTests/KeywordBatchIndexingTests.swift` : lots formés (transactions comptées) ; **cohérence de `progress` avec `src_meta` à chaque appel** ; **annulation** (lecteur bloqué, aucune transaction ensuite, la passe suivante complète) ; **politique de rangement** avec horloge injectée (délai franchi **pendant** une lecture lente : **aucun** rangement pendant cette lecture, rangement **après** ; test **nommé** de façon à dire qu'il n'y a pas de cadence garantie) ; échec du catalogue ; fichier disparu (`notReread`) ; photos non lisibles (`failed`) ; décisions et appartenances intactes. Lancer **d'abord** `KeywordIndexingTests`, `KeywordRefreshTests`, `PeopleIndexerTests` : **sans changement d'assertion**, hors règle consignée (progression).
- [X] T016 [US3] Mettre à jour les **commentaires de code** de `KeywordIndexer` et de `writeKeywordRead` (« une photo par transaction » → renvoi à `contracts/ecritures-par-lots.md`, § 6). **Ne pas modifier** `specs/003-photo-keywords/*` ni `specs/006-people-from-metadata/*`.

**Checkpoint** : US3 essayable (contrôle manuel 3).

---

## Phase 6: User Story 4 - Garder la main pendant les lots (Priority: P4)

- [X] T017 [US4] Écrire `Tests/MediaHubCullingTests/IndexingResponsivenessTests.swift` : vrai `AppModel` hors écran (comme `SelectionTestHost`) ; décision posée **pendant** une lecture par lots (lecteur contrôlé) : écrite **en entier**, relue identique, lecture complétée sans perte ; **changement de bibliothèque** pendant la lecture : résultats de l'ancienne portée **sans effet** sur l'état de la nouvelle, **aucune transaction ne commence** après l'annulation constatée (lecteur bloqué).
- [X] T018 [US4] Vérifier de bout en bout les **gardes** : `decide` et décision de groupe (011) pendant une découverte par lots ; aucune décision perdue ni refusée ; message d'erreur non modal inchangé. Compléter `IndexingResponsivenessTests`. Lancer `DecisionSelectionTests`, `GroupActionModelTests`, `GroupUndoTests`.

**Checkpoint** : US1 à US4 essayables ; contrôle manuel 4.

---

## Phase 7: Réglage, mutations, mesures « après », documents

- [X] T019 **Réglage des plafonds** (`measures.md`, § 6) : avec l'**accord** de l'utilisateur, M-C / M-D / M-B aux candidats ; retenir les valeurs (plafond de découverte, taille de lot de l'indexeur, borne de la grille) **avec la machine et les conditions** ; si aucun candidat ne tient D3 ou B3 / C2 : **présenter les chiffres** à l'utilisateur (décision de produit).
- [X] T020 **Mutations ciblées (trois au plus), sur une copie jetable du dépôt** (jamais le dossier de travail ; somme SHA-256 de la copie avant et après) : **H01** compteur incrémenté avant la validation ; **H02** point de sauvegarde par photo retiré ; **H03** lot en attente rangé après l'annulation. Chacune détectée par un test **nommé** ; sinon **renforcer le test**. Consigner dans `verification.md`.
- [X] T021 **Une** passe complète (`swift test`) et **une** compilation ; **reconstruire explicitement** `.build/app-test/MediaHubCulling.app` (identifiant `com.mediahub.MediaHubCulling.test`, jamais d'installation dans `/Applications`) ; régénérer la démonstration `--performance` dans un dossier temporaire neuf.
- [X] T022 **Mesures « après »** : avec l'**accord**, **même** harnais, mêmes conditions, **sur le code final** ; consigner `measures-after.md` ; comparer aux critères de `measures.md`, § 5 : **tenu / non tenu / non mesuré**, sans changer un seuil après coup.
- [X] T023 Écrire `specs/012-large-library-performance/verification.md` : tests automatisés (comptes, passe complète), mutations, mesures (renvoi à `measures-before.md` et `measures-after.md`, **séparées** des essais de la personne), limites **non vérifiées**, écarts au plan, règles modifiées (progression, annulation, lots) ; mettre à jour `README.md`, `docs/README.md`, `specs/README.md` et `Tests/README.md` (ligne 012). **Ne pas réécrire** les validations historiques des slices 003 et 006.

---

## Phase 8: Point d'arrêt et clôture

- [X] T024 **Point d'arrêt** : checklist de `quickstart.md` présentée ; **validation manuelle de l'utilisateur le 2026-12-02**, quatre contrôles réussis, consignée dans `verification.md`, **séparée des tests et des mesures**, sans détail qu'il n'a pas rapporté. La checklist distingue désormais ⌘R dans la même vue (photos encore présentes) et le changement de vue (règle 011, sans promettre toute la sélection) : ce texte correspond au code (`afterRefresh` / `afterViewChange`), aucune contradiction de comportement.
- [X] T025 Après validation : statuts à jour (`spec.md`, `plan.md`, `tasks.md`, `quickstart.md`, `checklists/requirements.md`, `specs/README.md`, et les lignes d'état de `README.md`, `docs/README.md`, `Tests/README.md`), inspection du diff (ni build, ni cache, ni catalogue, ni donnée personnelle, **indépendants préservés**), commit local dédié, **aucun push**. Clôture documentaire : tests déjà verts **non relancés**.

---

## Dependencies & Execution Order

- **Phase 1** : T001 à T005 indépendantes ; **T006 après T004 et T005** ; T003 conditionne T008 et T012 ; T006 conditionne T019 et T022.
- **Phase 2** : T007, T009 en parallèle ; T008 **après T003**.
- **US1** (T010, T011) : après T007 et T001. **US2** (T012, T013) : après T003 ; T013 après T009. **US3** (T014 à T016) : après T008 et T009. **US4** (T017, T018) : après T014 et T013.
- **Phase 7** : T019 après US1 à US4 et T006 ; T020 après T019 ; T021 après T020 ; T022 après T021 ; T023 après T022.
- **T024, T025** : seulement après T023 et la réponse de l'utilisateur.

### Parallel Opportunities

- Préparation : T001, T002, T003, T004, T005 (fichiers distincts).
- Fondations : `GridUpdatePlanTests`, `DiscoveryBatchScheduleTests`, `IndexerBatchPolicyTests`.
- US1 (grille) et US2 (publication, découverte) n'ont aucun fichier commun.

## Implementation Strategy

1. **MVP = US1** : la grille ; arrêt possible ici (aucune écriture touchée).
2. **US2 puis US3 puis US4** : chacune **livrable seule** ; **US3 dépend du catalogue par lots (T008)**, pas de la grille.
3. **Les trois mutations et l'unique passe complète viennent à la fin** ; pendant le développement, **tests ciblés**.
4. **Aucune implémentation** avant la lecture de ces documents par l'utilisateur et l'**accord** de T006 pour toute mesure.

**Total** : 25 tâches (Préparation 6, Fondations 3, US1 2, US2 2, US3 3, US4 2, Réglage / mutations / mesures / documents 5, Arrêt et clôture 2).
