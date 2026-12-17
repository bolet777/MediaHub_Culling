# Vérification : 081 Filtre par date de prise de vue

## Préalable

- Test instable de la 079 corrigé : commit `61da732`.
- Encodeur de test déterministe (graine sans date de modification), décidé par l'auteur : commit `594a219`. Passe complète verte, puis 10 passes `integration` vertes (détail dans la vérification de la 079).

## Tests de caractérisation (2026-12-16, code d'avant la slice, aucun changement de `Sources/`)

Commande : `swift test --filter "DateFilterRuleCharacterizationTests|DateFilterCharacterizationTests"`. Résultat : **7 tests, 0 échec** (SC-001).

| CT | Test | Fichier |
|---|---|---|
| CT-1 Encodage v1 et v2 figé, octet pour octet | `testCT1_EachFieldAloneIsEncodedExactlyAsBefore`, `testCT1_AllFieldsTogetherAreEncodedExactlyAsBefore` | `CullingCoreTests/DateFilterRuleCharacterizationTests.swift` |
| CT-2 Lecture stricte | `testCT2_ADateFieldInAVersionTwoRuleIsUnrecognized`, `testCT2_AVersionThreeRule…` | idem |
| CT-3 Portée puis deux critères ; couple à moitié retenu | `testCT3_ScopeThenTwoCriteriaGiveTheIntersectionAndAHalfCoupleIsNoEntry` | `MediaHubCullingTests/DateFilterCharacterizationTests.swift` |
| CT-4 Nombre d'une collection v2 = sa grille | `testCT4_AVersionTwoCollectionCountEqualsItsGrid` | idem |
| CT-5 Ordre et retrait des chips existantes | `testCT5_ChipsKeepTheirOrderAndEachOneIsRemovedAlone` | idem |

**Seule assertion changée par la slice** : dans CT-2, une règle v3 **avec date** bien formée était non reconnue avant la slice (ce que fera une ancienne version de l'app d'une collection v3 : conservée, jamais évaluée, jamais réécrite). La slice la reconnaît ; l'assertion est mise à jour et le test renommé `testCT2_AVersionThreeRuleWithoutADateIsUnrecognized`. Une v3 **sans** date reste non reconnue.

## Implémentation

| Fichier | Rôle | Lignes |
|---|---|---:|
| `Sources/CullingCore/CaptureDayRange.swift` (nouveau) | intervalle de jours, bornes incluses, échange des bornes inversées, une borne = ce jour | 37 |
| `Sources/CullingCore/FilterCriteria.swift` | critère `captureDays`, `matches(… captureDay:)` appelée seulement avec une date ; `FilterContext.captureDays` | 203 → 214 |
| `Sources/CullingCore/Collection.swift` | règle v3 : écrite seulement avec une date, dernière règle ; lecture stricte (clés exactes, jours valides, `from <= to`, v3 toujours datée, v2 jamais) | 378 → 401 |
| `Sources/CullingCore/CatalogCapture.swift` | `CaptureDaySnapshot` (jours, et photos lues sans jour), `observeCaptureDays` | 129 → 168 |
| `Sources/CullingCore/CatalogCollections.swift` | nombre d'une collection v3 : jours lus seulement s'il existe une règle datée | 234 → 240 |
| `Sources/MediaHubCulling/LibraryProjection.swift` | date de la barre appliquée en dernier ; `CaptureDayStats` mesuré sur la vue **avant** la date | 124 → 142 |
| `Sources/MediaHubCulling/CaptureDayFilterSource.swift` (nouveau) | observation des jours, active seulement pendant qu'un critère de date est posé ; `CaptureDayStats` | 66 |
| `Sources/MediaHubCulling/AppModel+CaptureDayFilter.swift` (nouveau) | intentions du panneau, jours d'ouverture, texte des photos exclues | 38 |
| `Sources/MediaHubCulling/AppModel.swift` | abonnement, passage des jours à la projection, chip, `setCaptureDayFilter`, résultat partiel | 5 036 → 5 083 |
| `Sources/MediaHubCulling/FilterDateSection.swift` (nouveau) | sous-partie « Date », `FilterDateText`, conversion jour ↔ `Date` en UTC fixe | 181 |
| `Sources/MediaHubCulling/FilterPanelSession.swift` | bornes du brouillon ; « identique » comparé une fois appliqué (une borne = deux bornes égales) | +7 |
| `Sources/MediaHubCulling/FilterBar.swift` | appel de la sous-partie, chip, aide de la chip, résumé de « Autres filtres » | 1 247 → 1 256 |
| `Sources/MediaHubCulling/CoreModelL10n.swift` | date dans le résumé des critères (feuille de collection, barre latérale) | +3 |
| `Localizable.xcstrings` | 12 clés fr et en, dont 2 pluriels | +280 |

`FilterBar.swift` (au-delà de 800 lignes avant la slice) ne reçoit que l'appel, le cas de chip et le résumé (+9). `AppModel` reçoit 47 lignes : l'état observé, la synchronisation de l'observation et le passage à la projection ; les intentions et les textes sont dans l'extension `AppModel+CaptureDayFilter.swift`.

### Décisions prises à l'implémentation

1. **Champ vide** : un champ sans date montre un bouton « Choisir une date ». Le clic pose le jour d'ouverture (Q1) et fait apparaître le sélecteur, avec un bouton pour l'effacer. Le `DatePicker` de SwiftUI ne sait pas être vide.
2. **Moment de la lecture des jours** : l'observation démarre quand la sous-partie « Date » devient visible (section « Autres filtres » dépliée), pour que « Choisir une date » ouvre déjà sur le premier et le dernier jour de la vue. Elle s'arrête quand le panneau se ferme sans date appliquée. Panneau ouvert sans déplier « Autres filtres » : aucune lecture.
3. **Pendant le chargement des jours** (quelques centaines de millisecondes sur Librairie) : une date appliquée n'a encore aucun jour, la grille est vide et le résultat est marqué partiel (`isFilterResultPartial`), comme un mot-clé pendant la lecture.
4. **Intervalle affiché** : formateur d'intervalles du système (`Date.IntervalFormatStyle`, forme courte, `AppLocale`, UTC). Il met une espace fine (U+2009) de chaque côté du tiret : « 28 juil. – 9 août 2024 ».
5. **Nombre de photos sans date** : compté sur la vue avant le critère de date de la **barre**. Dans une collection v3, la date de la règle fait partie de la portée.
6. **Textes identiques en français et en anglais** (« Date », « Date, format » et deux gabarits d'assemblage) : ajoutés à `shipped-translation-identity-allowlist.json` avec leur raison.

## Tests de la slice

| Test | Fichier | Nombre |
|---|---|---:|
| T-Range, T-Match, T-Rule | `CullingCoreTests/DateFilterRuleTests.swift` | 8 |
| T-US1 à T-US5, T-Count, T-Observation, langue, fuseau | `MediaHubCullingTests/DateFilterModelTests.swift` | 13 |
| T-UI (vraie fenêtre) : Date au-dessus de Format, champs vides, ouverture sur le premier jour, chip | `MediaHubCullingTests/DateFilterPanelInteractionTests.swift` | 1 |
| SC-004 (mesure sur demande) | `MediaHubCullingTests/DateFilterProjectionMeasureTests.swift` | 1 |

Profils : `DateFilterCharacterizationTests` ajouté à l'exclusion du profil `fast` (hôte d'application), `DateFilterPanelInteractionTests` au lot UI en série, comme `FilterPanelInteractionTests`. Ceilings de littéraux : les 4 nouveaux fichiers à 0.

Test existant adapté : `FilterCriteriaTests.testTheNoteIsOnlyComputedWhenTheStarsAreFiltered` passe `captureDay: { nil }` (nouveau paramètre obligatoire de `matches`).

## Mutations (SC-002)

Chaque mutation appliquée seule, tests relancés, fichier restauré (empreinte SHA-256 identique).

| Mutation | Tests rouges |
|---|---|
| M1 borne « au » exclue (`day < to`) | 9, dont T-Range, T-US1.1, T-US2, T-UI |
| M2 photo sans date incluse dans le filtre | 6, dont T-US1, T-US3 |
| M3 v3 écrite sans critère de date | 8, dont CT-1 (×2), CT-4, T-Rule, et 3 tests existants de la 024 |
| M4 jour converti avec le fuseau de l'ordinateur dans le sélecteur | `testTheDayNeverSlipsWhateverTheComputerTimeZone` (fuseaux forcés : Kiritimati, Pago Pago, Montréal, Calcutta) |
| M5 nombre « sans date » compté après le critère | `testUS3_UndatedAndUnreadPhotosAreExcludedAndCountedBeforeTheDateCriterion` |

## Mesure SC-004 (2026-12-16)

Copie du catalogue rempli lors de la mesure de la 080 (jamais celui de l'application). Bibliothèque Librairie : 81 102 photos, 78 061 datées. Build debug, médiane de 15 calculs de `LibraryProjection.base`, portée « bibliothèque ».

| Cas | Médiane (ms) | Entrées |
|---|---:|---:|
| Sans filtre, jours non observés (comme avant la slice) | 59,0 | 81 102 |
| Sans filtre, jours observés (sous-partie Date visible) | 73,6 | 81 102 |
| Date 01/07 → 31/08/2023 | 42,6 | 397 |
| Date + « Conserver » | 35,6 | 0 |
| « Conserver » seul (référence, filtre existant) | 33,9 | 70 |

Lecture des jours (une fois par observation, hors du thread principal) : 280 ms. Un filtre de date rend la grille plus rapide à calculer que sans filtre (moins d'entrées à regrouper). Le seul surcoût est le comptage des photos sans date pendant que la sous-partie est visible sans date posée : +15 ms en debug.

## Passe complète

Première passe : **2 498 réussis, 83 sautés, 2 échecs**.

- `AppLanguageInfrastructureTests.testShippedLanguagesHaveNoTestPrefixesOrUntranslatedDuplicates` : 4 textes identiques en français et en anglais, sans entrée dans la liste d'autorisation. Corrigé (décision 6).
- `NotesWriteActivationTests.testTheStatusLineDoesNotMoveDuringTheWrite` : un échantillon « note 2 étoiles » avant « note 4 étoiles ». Sans lien avec la slice : relancé seul 6 fois, vert. Ce test échantillonne l'état de façon asynchrone juste après `sampling = true` : course possible sous la charge de la passe en parallèle. Vert dans les 11 passes précédentes. Noté, non traité.

Seconde passe, après la correction : **2 500 réussis, 84 sautés, 0 échec**, `PROFILE full: OK`. Le saut de plus est la mesure SC-004, qui ne tourne que sur demande.

## Validation manuelle (SC-005)

Faite par l'auteur le 2026-12-17 : intervalle à cheval sur deux mois, un seul jour, combinaison avec un autre filtre, collection intelligente v3 enregistrée puis rouverte après relance : **conforme**.

Remarque de l'auteur : pas d'infobulle vue « pour un intervalle qui contient des images sans date ». Comportement prévu : le nombre de photos sans date est celui de la **vue** (portée et autres critères), affiché au survol de la puce « Date » et sous la section Date du panneau ; rien quand la vue n'a pas de photo sans date. Dans le catalogue réel, « Librairie » a 3 041 photos sans date, toutes sous un dossier `YYYY/MM/` (dont 941 sous `1970/`). L'auteur a validé la slice en l'état. Le repli sur le dossier reste écarté ; s'il revient, ce sera une slice séparée (précision au mois, cas `1970`).

## Non vérifié

- Saisie au clavier dans le `DatePicker` (champ) : pas de test automatique.
- VoiceOver sur la sous-partie « Date ».
- Une ancienne version de l'app ouverte sur un catalogue qui contient une collection v3 : couvert par CT-2 (non reconnue, conservée), pas essayé avec un vrai binaire ancien.
