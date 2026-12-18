# Vérification — 087 Photos du même lieu

## Caractérisation (SC-001) — 2026-12-17

Écrite et lancée sur le code actuel, **avant tout changement de `Sources/`**. Fichier : `Tests/MediaHubCullingTests/NearbyFilterCharacterizationTests.swift` (8 tests).

| CT | Test | Ce qu'il fixe | Résultat |
|---|---|---|---|
| CT-1 | `testCT1_ADateAppliedDuringAContentSearchNarrowsTheRankingWithoutChangingTheQuery` | Date posée pendant une recherche par contenu : classement réduit à la vue filtrée (hors intervalle, sans date et non lues exclues), ordre relatif gardé, `entriesInView` = entrées de la grille, vecteur et texte inchangés, chips `[.captureDays, .content]` ; retrait : classement d'origine | vert |
| CT-1 | `testCT1_ADateSetBeforeTheContentSearchLimitsWhatIsRanked` | Date posée avant la recherche : seule la vue filtrée est classée | vert |
| CT-2 | `testCT2_ChangingLibraryClearsEveryFilterAndComingBackDoesNotRestoreThem` | Changer de bibliothèque remet **tous** les filtres à zéro (date comprise, plus d'observation des jours) ; rien n'est restauré au retour. Le lieu suivra cette règle (US4.3) | vert |
| CT-3 | `testCT3_ApplyingThePanelKeepsTheFileNameCriterion` | « Appliquer » du panneau garde le nom de fichier, absent du brouillon | vert |
| CT-4 | `testCT4_EachSavableCriterionAloneOffersTheSmartCollectionSave` | Décision, étoiles, mot-clé, nom, format, date : chacun seul rend l'enregistrement intelligent possible | vert |
| CT-4 | `testCT4_AContentSearchBlocksTheSmartCollectionSaveWithItsHelp` | Pendant une recherche par contenu : bouton présent (`offersSmartCollectionSave`), inactif (`canSaveCollection` faux), aide `smartCollectionBlocked` : modèle de Q5 | vert |
| CT-4 | existants : `DateFilterRuleCharacterizationTests` (encodages v1/v2 figés octet pour octet, v3 stricte) | inchangés | verts |
| CT-5 | `testCT5_TheDateChipComesAfterTheFormatAndBeforeTheSearchChips` | Ordre : décisions, format, date, puis `content` ou `similarPhoto` ; retrait de la date seule | vert |
| CT-6 | existants : `LocationLineTests` (texte, accessibilité, URL de Plans, absence sans position, observation) et `LocationLineLayoutTests` (place sous la ligne d'info, clic) | inchangés ; le bouton-menu ne devra rien en changer | verts |
| CT-7 | `testCT7_ACoupleWithOnlyOneMemberInTheDateRangeIsNoEntry` | Couple dont le DNG est sans date : le JPEG seul ; couple dont les deux passent : une entrée ; un « sans date » compté | vert |
| CT-7 | existant : `DateFilterCharacterizationTests.testCT3_…` (décision + format) | inchangé | vert |

Passe ciblée (nouveaux tests + `LocationLine*`, `DateFilter*Characterization*`, `ContentSearchModelTests`) : **36 tests, 0 échec**.

### Ce que CT-1 détecte (mutations temporaires, code remis à l'identique, comparé octet pour octet)

- Classement non refait quand un filtre change (`syncContentSearchRanking` qui sort tout de suite) : **CT-1 (pendant) échoue** (lignes 77 et 79).
- Même mutation, plus un instantané de recherche construit sans les filtres (`buildBrowseSnapshotForContentSearch`) : **CT-1 (avant) échoue** (lignes 95 et 97).
- Constat : l'instantané sans filtres **seul** ne fait échouer aucun test, car le recalcul de la grille reclasse aussitôt sur la vue filtrée (chemin synchrone). La combinaison tient donc par deux chemins. Ce n'est pas un défaut, c'est à savoir pour le lieu : le critère doit passer par `LibraryProjection.base`, et ces deux chemins le verront.

## Implémentation — 2026-12-17

Fichiers nouveaux : `CullingCore/NearbyArea.swift` (52 lignes), `MediaHubCulling/LocationFilterSource.swift` (58), `AppModel+NearbyFilter.swift` (31), `FilterNearbyChip.swift` (94), `PreviewSameLocationMenu.swift` (32). Touchés : `FilterCriteria.swift` 216 → 227, `CatalogLocation.swift` 137 → 188, `LibraryProjection.swift` → 158, `InspectorHeader.swift` 407 → 414, `FilterBar.swift` 1 256 → 1 257 (appel et cas de chip), `AppModel.swift` 5 086 → 5 124 (+38 : propriétés observées, `syncLocationObservation`, `setNearbyFilter`, cas de chip, état du bouton d'enregistrement ; le geste et les textes sont hors du fichier).

Écart à la spec : aucun sur le comportement. La comparaison au rayon passe par `NearbyRadius.contains(meters:)` pour qu'une mutation de la borne soit détectable (des points à ±1 m ne distinguent pas `<` de `<=`).

### Tests de la slice

- `NearbyAreaTests` (cœur, 7) : T-Distance (Paris–Brest 505 km, 1 m, antiméridien 2,2 km, bornes des trois rayons), T-Match, instantané des positions.
- `NearbyFilterModelTests` (18) : US1 à US6, T-Count, T-Combo, T-Observation, langue.
- `NearbyFilterLayoutTests` (2) : menu à droite de la ligne, seulement avec une position, clic vers Plans inchangé ; chip après « JPEG », titre et croix dans la fenêtre de 1 020 × 640, bouton d'enregistrement présent.
- Garde-fous : « %@ km » ajouté à la liste des valeurs identiques en fr et en en (raison écrite) ; nouveaux fichiers ajoutés au plafond de littéraux (0).

### Mutations (SC-002), fichiers restaurés depuis une copie

| Mutation | Détectée par |
|---|---|
| Borne exclue (`<` au lieu de `<=`) | `testTDistance_EachRadiusIncludesItsBoundToTheMetre` |
| Distance en degrés au lieu de haversine | `testTDistance_ParisBrest…`, `testTDistance_TheAntimeridian…` |
| Photo sans position incluse | `testUS3_PhotosWithoutPosition…` |
| « Appliquer » efface le lieu | `testUS4_ApplyingThePanelKeepsTheLocation` |
| Nombre compté après le critère | `testTCount_…`, `testUS3_…` |
| Collection intelligente enregistrée avec le lieu | `testTMatch_…NeverSavable`, deux tests US6 |

### Passe complète (SC-003)

`./Scripts/test.sh full` : **2 621 réussis, 88 sautés, 0 échec**. Une première passe avait 2 échecs, tous deux des garde-fous de traduction sur les ajouts (valeur « %@ km » identique en fr et en en ; `NearbyArea.swift` absent du plafond), corrigés comme ci-dessus.

### Mesure SC-004

Copie du catalogue : copie en lecture seule (scratchpad). Bibliothèque « Librairie » : 81102 photos, 39390 avec position. Centre : `2026/11/IMG_3182_EDITED.heic`.
Build debug (`swift test`), médiane de 15 calculs de `LibraryProjection.base`, portée « bibliothèque ».
Lecture des positions (`locationSnapshot`, une fois par observation) : 138 ms.

| Cas | Médiane (ms) | Entrées |
|---|---:|---:|
| Sans filtre, positions non observées (comme avant la slice) | 58.1 | 81102 |
| Lieu 1 km | 36.6 | 50 |
| Lieu 10 km | 39.0 | 4637 |
| Lieu 50 km | 50.7 | 27231 |
| Lieu 50 km + date 2022 → 2025 | 57.2 | 4011 |
| Date 2022 → 2025 seule (référence, 081) | 46.4 | 7591 |

Poser le lieu rend la grille plus rapide à calculer que sans filtre (moins d'entrées à regrouper). Lecture des positions : une fois par observation, hors du thread principal.

### Contrôle manuel (SC-005)

**Réussi**, fait par l'auteur le 2026-12-17 (huit points de la liste : menu avec et sans position, trois rayons, rayon changé dans la chip, combinaison date + recherche par contenu, aide de la chip, « Appliquer » qui garde le lieu, bouton d'enregistrement inactif et croix, clic vers Plans).
