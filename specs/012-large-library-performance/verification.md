# Vérification : Grandes bibliothèques, grille et écritures par lots

**Date** : 2026-12-02. **Statut** : **close le 2026-12-02**. Tests automatisés faits (§ 2), mutations faites (§ 3), mesures de machine faites (§ 5). **Quatre contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02** (§ 8), à distinguer des tests et des mesures : ils ne les remplacent pas et ne comptent pas dans leurs totaux. Commit local dédié, aucun push.

## 1. Ce qui a changé dans la production

| Fichier | Changement |
|---|---|
| `Sources/CullingMedia/GridUpdatePlan.swift` (nouveau) | règle pure `unchanged` / `cells` / `reload`, linéaire, sans `difference(from:)` |
| `Sources/CullingMedia/DiscoveryBatchSchedule.swift`, `IndexerBatchPolicy.swift` (nouveaux) | calendrier des lots de découverte (20, 40, … plafond) ; règle de rangement de l'indexeur |
| `Sources/MediaHubCulling/PhotoGrid.swift` | `update(to:)` applique le plan ; borne `maximumIndividualCellChanges = 2 000` ; pas de double rechargement |
| `Sources/CullingCore/Catalog.swift` | `observePhotos` + `.removeDuplicates()` |
| `Sources/CullingCore/CatalogKeywords.swift` | corps extrait en `storeKeywordRead` (sans changement de logique) ; `writeKeywordReads` et `KeywordBatchOutcome` (quatre issues) |
| `Sources/CullingMedia/Discovery.swift` | lots croissants ; paramètre `maximumBatchSize` ajouté **à la suite** (défaut 500) |
| `Sources/CullingMedia/KeywordIndexer.swift` | rangement par lots ; paramètre `batchSize` (inutilisé) remplacé par `policy` et `clock` ; progression = photos validées ou écartées ; lots en attente abandonnés à l'annulation |
| `Scripts/demo-library.sh` | étape `--performance [dossier] [nombre]` |
| `Package.swift` | la cible `MediaHubCullingTests` dépend aussi de GRDB (harnais de mesure et observateurs de transaction) |

**Aucune table, aucune migration** (catalogue `v7`), aucun fichier de photo touché, aucune dépendance ajoutée. `specs/003-photo-keywords/*` et `specs/006-people-from-metadata/*` **non modifiés** (la correspondance est dans `contracts/ecritures-par-lots.md`, § 6). Le commit documentaire `88acd75` et le fichier `specs/README.md` (ligne 012, préparée avant l'implémentation) sont préservés.

## 2. Tests automatisés

**Une** passe complète (`swift test`, 2026-12-02, build debug) : **1 214 tests** (`MediaHubCullingTests` 542, `CullingMediaTests` 371, `CullingCoreTests` 301), **37 sautés par construction** (8 + 29 : les mesures sur demande, sans `CULLING_PERF_MEASURE`, et les exports de démonstration), **0 échec**. Avant : 1 128 tests, 30 sautés. La slice en ajoute **86** (dont 7 sautés par construction : 6 de mesure, 1 d'export).

| Fichier (nouveau) | Tests | Garanties |
|---|---|---|
| `CullingMediaTests/GridUpdatePlanTests` | 10 | table (identique, ajout, retrait, inversion, déplacement, état modifié, bornes `n` / `n − 1` / 0, doublon, vides) ; **500 séquences à graine fixe** contre un modèle de référence qui **applique** le plan ; liste de 50 000 sans coût quadratique |
| `CullingMediaTests/DiscoveryBatchScheduleTests`, `IndexerBatchPolicyTests` | 5 + 5 | 20, 40, … 500 ; plafond inférieur au premier lot ; 44 lots à 20 000 ; lot plein, délai, fin, rien en attente |
| `CullingCoreTests/KeywordBatchWriteTests` | 12 | succès (une transaction), échec au milieu (`RAISE(ABORT)`), lecture invalide au milieu, **annulation d'office** (`RAISE(ROLLBACK)`), **échec de validation** (observateur de transaction), échec de validation **après** un échec de photo, périmé, photo disparue, doublon, lot vide, équivalence avec `writeKeywordRead`, relevé complet `cull_*` et tables de lecture avant / après |
| `CullingCoreTests/PhotoObservationTests` | 7 | première valeur toujours publiée (même `[]`) ; redécouverte inchangée en lots croissants : **aucune** publication de plus ; photo modifiée, état changé, chemin changé : une publication ; dernière valeur = état final ; relance |
| `CullingMediaTests/DiscoveryBatchTests` | 6 | calendrier **observé** (progression et transactions comptées), plafond sous le premier lot, valeurs par défaut, **échec au milieu** (déclencheur sur `src_asset`), **annulation** (photos accumulées abandonnées, aucune transaction après), identifiants, décisions et appartenances conservés |
| `CullingMediaTests/KeywordBatchIndexingTests` | 12 | lots formés et transactions comptées ; **progression jamais supérieure aux lignes `src_meta`** à chaque appel ; délai (horloge injectée) ; annulation avec bilan exact et reprise ; annulation pendant la lecture qui remplit un lot ; lecture périmée ; premier échec du catalogue ; annulation d'office ; échec de validation ; fichier disparu |
| `MediaHubCullingTests/GridReloadCharacterizationTests` | 6 | **verts sur le code inchangé** (T001) et restés verts : sélection (100 + principale), défilement, `reloadData()`, ordre inversé, état modifié à identifiant constant, aucune publication de sélection |
| `MediaHubCullingTests/GridUpdatePathsTests` | 6 | les trois chemins de la vraie grille : au-delà de la borne (sélection, principale, origine, cellule ↔ photo), dans la borne (cellules conservées), inversion avec défilement, déplacement + état modifié, doublon, liste inchangée |
| `MediaHubCullingTests/IndexingResponsivenessTests` | 4 | vrai `AppModel` hors écran, lecteur et observateur **bloqués** à un numéro précis : décision pendant une lecture par lots (écrite, relue identique, rien perdu), **changement de bibliothèque** (aucune transaction pour l'ancienne portée, nouvelle intacte), décisions simple et de groupe pendant une découverte par lots (rien perdu ni refusé), échec de décision : message non modal inchangé, lecture poursuivie |
| `CullingMediaTests/PerformanceDemoFixturesTests`, `PerformanceFixtureExportTests` | 6 + 1 | étape `--performance` : dossiers `AAAA/MM`, sidecars, plafond 50 000, refus (dossier non vide, lien symbolique, hors temporaire, nombre invalide), aucun `rm -rf` |
| `MediaHubCullingTests/PerformanceMeasureTests`, `PerformanceCatalogMeasureTests` | 2 + 4 | harnais de mesure, **sautés sans `CULLING_PERF_MEASURE=1`**, aucune assertion de durée |

Les suites existantes demandées (`KeywordCatalogTests`, `PeopleCatalogTests`, `KeywordRefreshTests`, `PeopleIndexerTests`, `DiscoveryTests`, `DecisionDiscoveryTests`, `RelocationDiscoveryTests`, `RelocationProposalDiscoveryTests`, `KeywordFilterTests`, `ScopeTransitionTests`, `DecisionSelectionTests`, `GroupActionModelTests`, `GroupUndoTests`) sont vertes **sans changement d'assertion**, à une exception près (§ 4).

## 3. Mutations (T020)

Copie jetable de `Sources`, `Tests`, `Scripts`, `Package.swift` dans le répertoire temporaire (supprimée ensuite) ; somme SHA-256 du dossier de travail **identique avant et après**.

| Mutation | Test nommé qui la détecte |
|---|---|
| **H01** progression annoncée **avant** la validation | `KeywordBatchIndexingTests.testProgressNeverExceedsTheRowsOfValidatedPhotosAtEveryCall`, `testACommitFailureCountsNothingOfTheBatch`, `testAnEngineRollbackLeavesTheBatchAbsentAndKeepsEarlierBatches`, `testBatchesAreFormedByCountAndEachBatchIsOneTransaction`, `testAFrozenClockAndAHugeBatchWriteOnlyAtTheEnd` |
| **H02** point de sauvegarde par photo retiré | `KeywordBatchWriteTests.testAFailureInTheMiddleKeepsThePreviousPhotosAndStopsTheBatch` (sans point de sauvegarde, une photo en échec ne se retire plus seule du lot) |
| **H03** lot en attente rangé **après** l'annulation | `KeywordBatchIndexingTests.testCancellationDuringTheReadThatFillsABatchStartsNoTransactionForIt` et `KeywordIndexingTests.testCancellationLeavesWholePhotosOnlyAndTheNextRunFinishes` |

**H03 n'était pas détectée au premier passage** par les tests de lots : l'annulation y survenait pendant une lecture qui ne remplissait pas le lot, donc la garde « juste avant d'ouvrir la transaction » n'était jamais atteinte (le test d'origine, lui, la détectait avec un lot d'une photo). On a **renforcé le test** (annulation pendant la lecture qui remplit le lot), pas la mutation. Aucune mutation sur la grille (voir `plan.md`).

## 4. Règles modifiées (consignées, pas cachées)

- **Progression** (`progress(done, total)`) : avant, une photo était annoncée dès sa lecture ; maintenant, **seulement** après la validation de son lot, ou si elle est écartée sans écriture (fichier disparu). `done` ne dépasse **jamais** les photos validées (W2).
- **Annulation de la lecture** : avant, les photos lues étaient déjà rangées une à une ; maintenant, celles du lot **en attente** sont **abandonnées** (relues à la passe suivante, bilan exact `cancelled(read:)` = photos validées). **Un test existant a dû changer** : `KeywordIndexingTests.testCancellationLeavesWholePhotosOnlyAndTheNextRunFinishes` utilise désormais une politique d'**une photo par lot** (`IndexerBatchPolicy(batchSize: 1, maximumWriteDelay: 0)`), ses **assertions sont inchangées**. Le comportement avec la politique standard est couvert par `KeywordBatchIndexingTests`. Le helper `index(…)` de ce fichier accepte un paramètre `policy` (défaut : standard).
- **Lots** : une transaction par lot, une photo par point de sauvegarde (correspondance avec les documents des slices 003 et 006 : `contracts/ecritures-par-lots.md`, § 6, **non réécrits**).
- `KeywordIndexer.init` : le paramètre `batchSize` (jamais utilisé) est remplacé par `policy` et `clock`. Remplacement fait à la source ; les suites existantes compilent et passent.

## 5. Mesures (T006, T022), séparées des tests

`measures-before.md` (code d'avant, `9c7918e`) et `measures-after.md` (code final), même harnais, mêmes conditions, **sans changer un seuil**. Résumé, avec les verdicts détaillés dans `measures-after.md` :

- **Tenus** : A1 à A6 (grille à 50 000 : T1 4,5 s → 10 ms, T4 28 s → 31 ms), B1 à B5 (1 000 publications et 1 000 transactions → 0 et 44 ; découverte réelle 20,8 s → 3,6 s, **5,7×** pour un seuil de 5×, marge étroite), C1 à C3 et C5, D1 à D3. **Publiés** : B6, C4, D4.
- **Non évalué comme prévu** : C2 à 20 000 (l'« avant » dépassait 120 s dès la première passe, borne basse seulement) ; évalué à **5 000** (7,8× et 10,1× pour un seuil de 3×).
- **Publié, pas un verdict** : l'attente d'une décision **pendant** un rangement **augmente** (p95 2,5 → 17,9 ms à 5 000 ; 16,5 → 32,4 ms en découverte à 20 000), sous le seuil D2, avec de petits échantillons et du bruit signalé (« à répéter »).
- **Aucun réglage** (T019) : les valeurs de départ (20, 500, 50, 0,25 s, 2 000) satisfont les critères ; elles sont valables pour **cette machine et ces conditions**.

## 6. Écarts au plan

- **M-B, M-C, M-D** vivent dans `MediaHubCullingTests` (et non `CullingMediaTests`) : le harnais a besoin de l'`AppModel` et du catalogue du modèle (obtenu par réflexion, aucun accès ajouté à la production).
- **T011** : (a) la sauvegarde et la restauration de l'origine de défilement n'étaient **pas nécessaires** (constat de T001 : l'origine est conservée dans les trois chemins) ; (b) les parcours linéaires de `reflect` / `refreshSelectionChrome` **restent hors périmètre** (30 ms à 50 000, bien sous le critère A6). Aucune modification.
- **T003** : l'essai jetable a été converti en tests permanents (`KeywordBatchWriteTests`, `PhotoObservationTests`) puis **supprimé**. Un enseignement de l'essai : GRDB **ne retient pas** un observateur de transaction ; un test doit garder une référence vivante, sinon l'échec de validation « provoqué » n'a pas lieu.
- **Campagne « avant »** : 20 min 29 s au total, soit juste au-dessus des 20 minutes annoncées par l'essai de fumée ; réductions et reprises dites dans `measures-before.md`.
- `CULLING_PERF_OUTPUT` doit désigner un dossier **existant** (sinon aucune sortie fichier) ; une compilation optimisée lancée en arrière-plan détaché a été interrompue : elle se lance au premier plan.
- Une passe complète (`swift test`), la reconstruction de `.build/app-test/MediaHubCulling.app` (identifiant `com.mediahub.MediaHubCulling.test`, rien dans `/Applications`) et la régénération de `--performance` (`/tmp/culling-demo-performance`, 5 000 photos, 50 sidecars) ont été faites.

## 7. Non vérifié

Les très grandes bibliothèques **réelles** ; les disques lents, externes ou réseau ; la lecture réelle de fichiers à l'échelle (échantillon de 2 000 : 0,8 s) ; la **mémoire** ; VoiceOver ; les **vraies photos** ; la fermeture brutale de l'application pendant un lot ; les performances sur une autre machine. Les mesures restent des mesures de machine sur des données **synthétiques** de très petites images. L'utilisateur n'a pas rapporté d'essai sur une vraie photothèque.

## 8. Contrôles manuels (T024)

**Réalisés par l'utilisateur le 2026-12-02 et rapportés comme réussis, quatre contrôles sur quatre.** Ils sont **séparés des tests automatisés et des mesures** et ne les remplacent pas. Aucune durée, aucun compteur ni capture n'a été communiqué : rien de tout cela n'est ajouté ici. Les quatre constats, tels que l'utilisateur les a énoncés :

1. actualisation dans la même vue, sélection multiple conservée ;
2. ouverture et actualisation sans clignotement ni blocage manifeste ;
3. changement de bibliothèque pendant l'indexation, sans mélange des résultats ;
4. décisions pendant la lecture conservées, clavier utilisable.

La procédure de `quickstart.md` a été **corrigée le même jour** pour ne plus promettre que ⌘R garde toujours les mêmes photos, ni qu'un changement de vue conserve toute la sélection. Le comportement du code correspond à cette correction : `refresh()` ne pose pas `pendingViewChange`, donc `recomputeDisplayedPhotos` applique `SelectionRules.afterRefresh` (intersection, photos encore affichées, rien ajouté) ; `replaceScope` et un changement de bibliothèque posent `pendingViewChange`, donc `afterViewChange` (photo principale seule si elle est affichée, sinon aucune). La grille reflète ensuite cette sélection et n'en publie pas une autre. **Aucune contradiction de code** n'a été relevée ; la clôture n'a pas été retenue pour cela. Un commentaire de `recomputeDisplayedPhotos` parle encore d'une sélection vidée dès que « la photo » n'est plus affichée : le chemin exécuté est celui des deux règles ci-dessus (`SelectionModelTests.testViewChangesKeepOnlyThePrimaryAndRefreshKeepsTheIntersection`).

**Réserves conservées** (elles ne sont pas levées par ces contrôles) :

- mesures sur **données synthétiques**, une machine, très petites images ;
- comparaison du critère d'indexation **réduite à 5 000 photos** (C2 : 7,8× et 10,1× pour un seuil de 3×) ;
- référence à **20 000 interrompue au-delà de 120 secondes** (borne basse seulement ; l'« après » à cette taille n'a pas de pendant terminé) ;
- **hausse mesurée** de la latence des décisions pendant un rangement (p95 2,5 → 17,9 ms à 5 000 ; 16,5 → 32,4 ms en découverte à 20 000), sous le seuil, échantillons petits ;
- **aucune validation sur une vraie photothèque**.
