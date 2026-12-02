# Implementation Plan : Grandes bibliothèques, grille et écritures par lots

**Branch**: `012-large-library-performance` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/012-large-library-performance/spec.md`

**Statut** : close le 2026-12-02. Implémentée, mesurée, et validée manuellement par l'utilisateur le même jour (quatre contrôles, distincts des tests et des mesures : `verification.md`). Les seuils de départ de [measures.md](measures.md), § 6, sont **conservés** : aucun réglage. **Réserves** : données synthétiques ; comparaison d'indexation à 5 000 photos (référence à 20 000 interrompue au-delà de 120 s) ; latence des décisions en hausse ; pas de vraie photothèque. Commit local dédié, aucun push.

## Summary

Quatre changements bornés, sans fonction nouvelle : (1) la grille décide **en temps linéaire** de ce qu'elle met à jour (règle **pure**, rechargement au-delà d'une borne ou si l'ordre change) ; (2) la liste des photos n'est **publiée** que si elle diffère ; (3) la découverte écrit par lots de **taille croissante** ; (4) la lecture des mots-clés et des personnes écrit **par lots**, une transaction par lot, un point de sauvegarde par photo, avec quatre issues **distinctes**, des compteurs **validés seulement**, et une politique de rangement **décrite sans promesse de cadence**. Mesures avant / après **définies d'abord**, mesurées **à part** avec accord.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14. **Primary Dependencies** : SwiftUI, AppKit (`NSCollectionView`), GRDB (transactions, savepoints, `ValueObservation`). **Aucune dépendance nouvelle.**

**Storage** : catalogue SQLite `v7`, **inchangé**. Aucune migration.

**Testing** : XCTest ; catalogues et dossiers **temporaires** ; déclencheurs SQL et observateurs de transaction pour **provoquer** les échecs ; lecteur de métadonnées et horloge **injectés**.

**Stratégie de tests** (constitution, principe VI) : tests **ciblés** pendant le développement ; **une** passe complète et **une** compilation à la fin ; **au plus trois** mutations, sur copie jetable, **uniquement** sur les protections critiques d'écriture ; attentes asynchrones **bornées** avec échec explicite, aucune pause arbitraire ; mesures **sur demande**, sans assertion de durée ; **aucune** bibliothèque, image, sidecar ni application installée réels ; aucune installation dans `/Applications`.

**Target Platform** : macOS 14+, application sandboxée. **Project Type** : application de bureau (trois cibles).

**Performance Goals** : critères de [measures.md](measures.md), § 5 (comptes et rapports dans la même passe ; durées absolues indicatives).

**Constraints** : aucune écriture sur un fichier ; aucune écriture dans `cull_decision` / `cull_member` ; aucune modification de comportement visible ; paramètres nouveaux ajoutés **à la suite** des signatures existantes, avec valeur par défaut.

**Scale/Scope** : bibliothèques jusqu'à 50 000 photos (grille) et 20 000 photos (écritures), **mesurées sur données synthétiques** ; au-delà, **non vérifié**.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | **Conforme** : la slice rend les usages existants praticables sur de grandes bibliothèques ; elle se **voit** (changer de vue, ouvrir, lire les mots-clés) et s'essaie (quickstart). Aucune analyse. |
| II. Application native et autonome | **Conforme** : aucune dépendance, aucune intégration. |
| III. Originaux intacts | **Conforme** : aucun fichier écrit ; les mesures lisent des dossiers **temporaires**. |
| IV. Catalogue propre, données non confondues | **Conforme** : aucune migration ; aucune écriture dans `cull_*` ; une décision manuelle n'est jamais écrasée (W4 vérifié par relevé avant / après). |
| V. Lectures externes, interface réactive | **Conforme, avec une limite dite** : le travail lourd reste hors du fil principal ; le calcul de la grille (fil principal) devient **borné**. Les écritures de décision restent **synchrones** sur le fil principal (hors périmètre) : leur attente est **mesurée** (M-D). |
| VI. Essais proportionnés sur données temporaires | **Conforme** : voir la stratégie ; mesures **sur demande** ; les mutations sont limitées aux transactions et aux résultats périmés (listés par la constitution). |

Re-contrôle après conception : **inchangé**.

## Project Structure

### Documentation (this feature)

```text
specs/012-large-library-performance/
├── spec.md                          # 4 histoires, FR-001 à FR-026, SC-001 à SC-008
├── plan.md                          # ce fichier
├── research.md                      # vérification de l'analyse contre le code actuel ; écarts ; pistes écartées ; questions techniques
├── data-model.md                    # règles pures, issues de lot, invariants P1–P8 et K1–K9
├── contracts/ecritures-par-lots.md  # garanties W1–W8, issues, politique de rangement, évolution de la règle, plan de grille
├── measures.md                      # protocole M-A à M-D, conditions, critères A1–D4, règle de choix des plafonds
├── quickstart.md                    # démonstration et quatre contrôles manuels
├── tasks.md                         # T001 à T025
└── checklists/requirements.md
```

(`measures-before.md`, `measures-after.md` et `verification.md` seront **écrits plus tard** ; ils n'existent pas.)

### Source Code (prévu, **rien n'est écrit**)

```text
Sources/CullingMedia/
├── GridUpdatePlan.swift             # NOUVEAU, pur : plan de mise à jour de la grille
├── DiscoveryBatchSchedule.swift     # NOUVEAU, pur : calendrier des lots de découverte
├── IndexerBatchPolicy.swift         # NOUVEAU, pur : décision de rangement (taille, délai, fin)
├── Discovery.swift                  # MODIFIÉ : lots croissants ; paramètre de plafond ajouté à la suite
└── KeywordIndexer.swift             # MODIFIÉ : lots, politique de rangement, progression validée, annulation = abandon, horloge injectée

Sources/CullingCore/
├── Catalog.swift                    # MODIFIÉ : observePhotos + removeDuplicates
└── CatalogKeywords.swift            # MODIFIÉ : writeKeywordReads, storeKeywordRead (corps extrait), KeywordBatchOutcome ; writeKeywordRead inchangé pour ses appelants

Sources/MediaHubCulling/
└── PhotoGrid.swift                  # MODIFIÉ : update(to:) applique GridUpdatePlan ; éventuellement borner reflect / refreshSelectionChrome (research § 2)

Tests/
├── Support/PerformanceFixtures.swift            # NOUVEAU : jeux synthétiques (uniforme, varié), dossiers, observateurs de transaction
├── CullingMediaTests/                           # GridUpdatePlanTests, DiscoveryBatchScheduleTests, IndexerBatchPolicyTests, DiscoveryBatchTests, KeywordBatchIndexingTests, PerformanceCatalogMeasureTests (sur demande)
├── CullingCoreTests/                            # KeywordBatchWriteTests, PhotoObservationTests
└── MediaHubCullingTests/                        # GridReloadCharacterizationTests, GridUpdateTests, IndexingResponsivenessTests, PerformanceMeasureTests (sur demande)

Scripts/demo-library.sh                          # + --performance [dossier] [nombre] (petites images synthétiques, mêmes garde-fous)
```

## Conception

### Grille

`PhotoGridView.update(to:)` appelle `GridUpdatePlan.make(old:new:maximumIndividual:)` puis l'applique : `unchanged` → rien ; `cells` → `performBatchUpdates` (suppressions, insertions) puis `reloadItems` des cellules à identifiant constant et valeur différente ; `reload` → `reloadData()`. `apply(…)` continue d'appeler `reflect(…)` **après** : toute la sélection est reposée, la principale est distinguée, `isApplying` empêche toute publication de sélection.

**Défilement (règle précisée, FR-006)** : la position (origine de la zone visible) est **conservée**, bornée par la taille du contenu ; la grille ne défile **vers la principale** que si la principale a **changé** (`appliedSelectionID`, règle actuelle). T001 **caractérise** le comportement actuel de `reloadData()` et de `performBatchUpdates` sur l'origine : **si** un rechargement la déplace, l'implémentation **sauvegarde et restaure** l'origine autour du rechargement (bornée) ; **si** le comportement actuel diffère de cette règle, **il est consigné et gardé**.

**Borne** `maximumIndividual` : point de départ 2 000, constante nommée, **ajustable par la mesure** A1 à A5 (au-delà, `reloadData` est plus sûr et plus simple, au prix du clignotement des cellules conservées). Le clignotement pendant la découverte (peu de changements) reste évité.

### Publication

`observePhotos` reçoit `.removeDuplicates()` ; le reste (`.async(onQueue: .main)`, première valeur toujours publiée) est **inchangé**. Aucune limitation de cadence.

### Découverte

`scanPhotos` utilise `DiscoveryBatchSchedule` : premier lot = `batchSize` (20), taille doublée après chaque lot **validé** jusqu'à `maximumBatchSize` (paramètre ajouté **à la suite**, défaut = valeur retenue par la mesure). `flush()` ne change pas d'ordre : upsert, puis `found`, puis `progress`.

### Écritures de métadonnées

`writeKeywordReads` (contrat § 2) : `pool.write` unique ; par photo, `db.inSavepoint { storeKeywordRead }` ; issues `validated`, `photoFailed`, `batchFailed`, `commitFailed` ; corps de `writeKeywordRead` **extrait** en `storeKeywordRead` **sans changement de logique**, de sorte que les appels de test existants (plus de 90) restent verts. `KeywordIndexer` accumule `waiting`, applique `IndexerBatchPolicy` **après** la lecture d'une photo, vérifie l'annulation **juste avant** d'ouvrir la transaction, n'incrémente `done` qu'**après** une issue validée, et **abandonne** `waiting` à l'annulation.

### Mesure

Harnais **avant** l'implémentation (T004), exécuté sur `9c7918e` après accord (T006), relancé après (T022).

## Risques

| Risque | Réponse |
|---|---|
| **Sélection ou défilement perdus après un rechargement** (la 011 a changé la grille) | caractérisation **avant** (T001) ; tests **après** (A3) ; `reflect` reste le seul poseur de sélection |
| **Photo qui affiche le mauvais fichier** après un changement d'ordre | invariants P2, P3 ; séquences pseudo-aléatoires contre un modèle de référence ; T4 de M-A |
| **Arrêt sur identifiant en double** (`Dictionary(uniqueKeysWithValues:)`) | P6 ; test dédié |
| **Compteur qui annonce une photo non validée** | W2 ; test de **cohérence de `progress` avec `src_meta`** ; **mutation H01** |
| **Photo à moitié écrite** dans un lot | point de sauvegarde par photo ; K2 ; **mutation H02** |
| **Écriture après annulation / changement de bibliothèque** | W5, W6 ; lecteur bloqué puis annulation ; **mutation H03** |
| **Échec du lot confondu avec échec de validation** | quatre issues ; spike T003 ; tests dédiés par observateur de transaction et déclencheur SQL |
| **Comportement de GRDB différent de l'hypothèse** (auto-annulation, `inSavepoint`) | **T003 avant T008** ; contrat ajusté si besoin |
| **Décision plus lente pendant de gros lots** | M-D ; règle de choix des plafonds ; D2 bloquant |
| **Les mesures « avant » diffèrent de l'analyse** | attendu : état `9c7918e` et données variées ; l'analyse n'est pas une référence |
| **`reflect` / `refreshSelectionChrome` dominent après la correction** | mesurés par A2 ; bornés **seulement si** SC-001 n'est pas atteint (research § 2) |
| **Des tests existants dépendent de la taille des lots** (`DiscoveryTests`, `KeywordIndexingTests`) | relus en T013 et T015 ; une assertion ne change que si la **règle** change, et le changement est consigné |
| **Mémoire de l'observation** (dernière valeur gardée) | une copie de la liste ; dite ; non mesurée |

## Matrice de tests (tout est temporaire)

| Risque | Test (fichier) | Preuve |
|---|---|---|
| P1 à P8 | `GridUpdatePlanTests` | table ; 500 séquences à graine fixe (ajouts, retraits, inversions, doublons, états modifiés) contre un modèle de référence |
| Calendrier des lots | `DiscoveryBatchScheduleTests` | 20, 40, … 500 ; plafond < premier lot ; 44 lots à 20 000 |
| Politique de rangement (décision pure) | `IndexerBatchPolicyTests` | plein, délai, fin, rien en attente |
| Sélection multiple, principale, défilement après mise à jour | `GridReloadCharacterizationTests` (**avant**, vert sur le code inchangé) puis `GridUpdateTests` (**après**) | vraie grille hors écran ; 100 photos sélectionnées ; relevé de `selectionIndexPaths` et de l'origine de la zone visible ; `onSelectionChange` **jamais** appelé par `apply` |
| Rechargement après inversion d'ordre ; états modifiés ; borne franchie (n et n + 1) ; doublon | `GridUpdateTests` | cellule ↔ photo vérifiée pour **toutes** les cellules visibles ; pas d'arrêt |
| Filtres, périodes, personnes, collections, aperçu, comparaison, vue agrandie | suites **existantes** relancées **sans changement d'assertion** | `ScopeTransitionTests`, `ScopeTransitionPeriodTests`, `PeriodGridTests`, `KeywordGridTests`, `PeopleGridTests`, `ManualCollectionGridTests`, `GridKeyboardTests`, `GridScrollTests`, `DecisionGridTests`, `SelectionGridTests`, `SelectionTransitionTests`, `ViewerModelTests`, `CompareModelTests` |
| Publication unique d'une liste inchangée ; publication d'un changement ; dernière valeur | `PhotoObservationTests` | abonnement + compteur d'appels ; redécouverte inchangée en lots ; une photo modifiée → une publication ; changement de chemin (ordre) |
| Lots de découverte : calendrier, `found` validé, échec au milieu, annulation, identifiants et décisions conservés | `DiscoveryBatchTests` | transactions comptées par observateur ; déclencheur SQL ; relevé `cull_*` avant / après |
| **Succès d'un lot** | `KeywordBatchWriteTests` | N photos, **une** transaction ; toutes les tables complètes (K1, K2) |
| **Échec au milieu du lot** (une photo) | `KeywordBatchWriteTests` | déclencheur `RAISE(ABORT)` sur la photo k : précédentes validées, k et suivantes absentes (K2, K5) |
| **Annulation globale (échec du lot)** | `KeywordBatchWriteTests` | `RAISE(ROLLBACK)` : **aucune** ligne ; aucun compteur (K6) **(T003)** |
| **Échec de validation** | `KeywordBatchWriteTests` | observateur de transaction qui refuse la validation : aucune ligne, résultats jetés (K6) **(T003)** |
| **Résultat périmé** | `KeywordBatchWriteTests` | lecture plus récente en place : `.stale`, intacte ; autres photos écrites (K3) |
| Photo disparue, doublon dans le lot, lot vide, équivalence avec `writeKeywordRead` | `KeywordBatchWriteTests` | K1, K4, K8, K9 |
| Décisions et appartenances intactes | `KeywordBatchWriteTests`, `DiscoveryBatchTests` | relevé complet avant / après (K7) |
| Indexeur : lots, rangement final, compteurs validés | `KeywordBatchIndexingTests` | transactions comptées ; `progress.done ≤ photos validées` à **chaque** appel |
| **Annulation de la lecture** | `KeywordBatchIndexingTests` | lecteur bloqué ; annulation ; **aucune** transaction ensuite ; passe suivante complète les photos (W5, W6) |
| **Politique de rangement et délai** | `KeywordBatchIndexingTests` | horloge injectée : délai franchi **pendant** une lecture lente ⇒ **aucun** rangement pendant cette lecture ; rangement **après** elle ; pas de promesse de cadence |
| Échec du catalogue pendant la lecture | `KeywordBatchIndexingTests` | `.catalogFailed(read: n)`, `n` = photos validées ; lecture arrêtée |
| Changement de bibliothèque pendant la lecture ; décision pendant la lecture | `IndexingResponsivenessTests` | vrai `AppModel` hors écran ; résultats de l'ancienne portée **sans effet** ; décision écrite en entier et relue |
| Schéma inchangé | test de schéma existant | `v1` à `v7` identiques |
| Mesures M-A à M-D | `PerformanceMeasureTests`, `PerformanceCatalogMeasureTests` | **sur demande** ; aucune assertion de durée |

**Mutations (trois au plus, sur copie jetable du dépôt, jamais sur le dossier de travail ; somme SHA-256 de la copie avant et après)** — justifiées par la constitution (transactions, conflits) : **H01** le compteur `done` est incrémenté **avant** la validation (un échec de validation laisse des photos comptées) ; **H02** le point de sauvegarde par photo est retiré (une photo en échec laisse des lignes partielles) ; **H03** le lot en attente est rangé **après** l'annulation (écriture périmée). Chacune doit être **détectée** par un test **nommé** ; sinon on renforce le test, pas la mutation. **Aucune mutation sur la grille** : elle ne protège aucune donnée persistée ; ses garanties sont couvertes par des assertions précises et la comparaison à un modèle de référence.

## Ordre de réalisation

1. **Préparation** (T001 à T006) : caractérisation sur le code inchangé, spike GRDB, harnais de mesure, démonstration, **point d'arrêt « avant »** (accord pour la campagne).
2. **Fondations** (T007 à T009) : `GridUpdatePlan`, calendrier, politique de rangement (purs) ; écriture par lots du catalogue.
3. **US1** (T010, T011) : grille. **Essayable seule.**
4. **US2** (T012, T013) : publication et découverte.
5. **US3** (T014 à T016) : indexeur par lots.
6. **US4** (T017, T018) : décisions et changement de bibliothèque pendant les lots.
7. **Fin** (T019 à T025) : réglage des plafonds, mutations, passe complète, mesures « après », documents, **point d'arrêt** (contrôles manuels), clôture et commit **après** la validation.

## Complexity Tracking

Aucune violation de la constitution. **Complexités acceptées** : (1) trois **règles pures** (plan de grille, calendrier, politique de rangement) plutôt que du code dans la vue : testables sans AppKit ni catalogue, comme `SelectionRules` ; (2) **quatre issues** de lot plutôt qu'une erreur : la demande exige de distinguer photo, lot et validation ; (3) **horloge injectée** dans l'indexeur : sans elle, la politique de rangement ne se teste pas sans pause arbitraire (interdite) ; (4) **aucun** compteur de test dans le code de production.
