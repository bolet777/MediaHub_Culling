# Vérification : 097 Dates reconnues dans la recherche par contenu

## Tests de caractérisation (2026-12-19, code d'avant la slice, aucun changement de `Sources/`)

Commande : `swift test --filter 'ContentQueryDateRangeCharacterizationTests|ContentQueryDateCharacterizationTests'`. Résultat : **11 tests, 0 échec** (SC-001). Toujours verts après la slice, **sans aucune assertion changée**.

| CT | Test | Fichier |
|---|---|---|
| CT-1 Requête sans date envoyée telle quelle | `testCT1_AQueryWithoutADateIsSentAsTypedAndSetsNoDate` | `MediaHubCullingTests/ContentQueryDateCharacterizationTests.swift` |
| CT-2 Date posée, puis requête du champ | `testCT2_ADateAlreadySetLimitsWhatTheFieldQueryRanks` | idem |
| CT-3 Retrait indépendant des pastilles | `testCT3_RemovingTheDateChipKeepsTheSearchAndItsText`, `testCT3_RemovingTheContentChipKeepsTheDate` | idem |
| CT-4 Nouvelle requête sans date : date gardée | `testCT4_ANewQueryWithoutADateKeepsTheDateAlreadySet` | idem |
| CT-5 « Tout effacer » | `testCT5_ClearAllRemovesTheDateAndTheSearch` | idem |
| CT-6 Mode Nom | `testCT6_InNameModeAYearIsAFileNameCriterion` | idem |
| CT-7 « Réessayer » | `testCT7_RetryRunsTheActiveTextAgainAndLeavesTheDate` | idem |
| CT-8 Bornes ouvertes, années entières, mois de dossier | 3 tests `testCT8_…` | `CullingCoreTests/ContentQueryDateRangeCharacterizationTests.swift` |

La classe du modèle est ajoutée à la liste d'exclusion du profil `fast` de `Scripts/test.sh`, comme celles des slices 081 et 087.

## Tests rouges d'abord (2026-12-19)

Tests écrits avant le code, lancés sur une coquille de `ContentQueryDate` qui ne reconnaît rien (même API, `read` rend le texte sans date) et sur l'ancien `FilterDateText.title`.

| Classe | Tests | Rouges | Verts sur la coquille (attendu : cas « rien à reconnaître ») |
|---|---:|---:|---|
| `ContentQueryDateTests` (T-Gram) | 14 | 11 (187 assertions) | `testAQueryWithoutADateComesBackIdentical`, `testDigitsStuckToOtherCharactersAreNotAYear`, `testR4TwoExplicitFormsOrTwoBareYearsGiveNothing` |
| `ContentQueryDateModelTests` (T-Model) | 11 | 9 | `testFR006_TheNameModeReadsNoDate`, `testUS2_AnAmbiguousQueryIsSentWhole` |
| `FilterDateTitleTests` (T-Title) | 4 | 3 | `testOtherRangesKeepTheTitleOf081` |

Après le code : **29 tests, 0 échec**. `ContentQueryDateModelTests` relancé 20 fois de suite : 20 fois vert.

## Implémentation

| Fichier | Rôle | Lignes |
|---|---|---:|
| `Sources/CullingCore/ContentQueryDate.swift` (nouveau) | grammaire, règles R1 à R7, guillemets ; type pur, année en cours injectée | 222 |
| `Sources/CullingCore/CaptureDay.swift` | `CaptureDay.earliest`, `CaptureDay.latest` (bornes ouvertes) | +4 |
| `Sources/MediaHubCulling/AppModel+ContentQueryDate.swift` (nouveau) | Entrée en mode Contenu : lecture, date d'abord, reste validé, Q2 | 30 |
| `Sources/MediaHubCulling/AppModel.swift` | corps de `submitContentSearchFromField` sorti dans l'extension | **3 978 → 3 964** (SC-004) |
| `Sources/MediaHubCulling/FilterDateSection.swift` | `FilterDateText.title` (Q4), `FilterDateText.year` | 202 → 231 |
| `Localizable.xcstrings` | 5 clés fr et en : `untilYear`, `untilDay`, `sinceYear`, `sinceDay`, `yearSpan` | +80 |
| `Tests/Support/localization-literal-ceiling.json` | plafond 0 pour les deux fichiers nouveaux | +2 |
| `Tests/Support/shipped-translation-identity-allowlist.json` | `%1$@ – %2$@` (deux années, identique en fr et en en) | +4 |

`ContentSearchController`, `LibraryProjection`, `FilterCriteria`, `CollectionRule` : inchangés (FR-014).

### Exemption de localisation : accordée, non utilisée

Le cliquet de la slice 052 ne relève **aucun** littéral dans `ContentQueryDate.swift` : le vocabulaire est rangé sous sa forme lue, en minuscules et sans accents (`apres`, `jusqu'a`). Constaté en ajoutant le fichier au plafond 0 sans exemption : `LocalizationLiteralCeilingTests` vert. L'exemption n'est pas ajoutée, pour ne pas cacher un vrai libellé futur dans ce fichier.

## Tests de pastille qui attendaient l'ancien format (Q4)

**Aucun.** Aucun test existant ne vérifiait le titre d'une année entière ou d'une borne ouverte : la première passe complète après le changement de `FilterDateText.title` n'a fait échouer aucun test de pastille, de résumé ou de collection. Les tests de la 081 (`DateFilterModelTests`, `DateFilterPanelInteractionTests`, `DateInfoLineTests`) portent sur des jours seuls ou des intervalles non alignés sur l'année ; ils restent inchangés et verts. Le seul échec de cette passe venait de la liste des traductions identiques (`AppLanguageInfrastructureTests`, `FilterDateText.yearSpan`, même texte en fr et en en). Corrigé par une entrée de la liste blanche avec sa raison.

## Sabotages (SC-002)

Chaque sabotage est appliqué seul, la classe de tests visée est relancée, puis le fichier est remis en état. Script : `scratchpad/sab/run.py` (hors dépôt).

| # | Sabotage | Résultat | Tests qui échouent |
|---|---|---|---|
| S1 | « avant » inclusif | détecté | `ContentQueryDateTests` : 4 tests, 9 assertions |
| S2 | forme nue acceptée pour une année future | détecté | 3 tests, 12 assertions (`testABareYear…`, `testR3…`, `testReferenceExamples`) |
| S3 | deuxième forme explicite prise au lieu de R4 | détecté | `testR4TwoExplicitFormsOrTwoBareYearsGiveNothing` |
| S4 | guillemets ignorés | détecté | `testR5…`, `testReferenceExamples` (15 assertions) |
| S5 | année laissée dans le texte envoyé | détecté | 6 tests de `ContentQueryDateModelTests` |
| S6 | date posée **après** la validation du contenu | **non détecté : mutation équivalente** | aucun |
| S7 | titres Q4 retirés (hors spec, ajouté) | détecté | 3 tests de `FilterDateTitleTests` |
| S8 | Q2 : recherche active gardée (hors spec, ajouté) | détecté | `testUS3_AQueryMadeOfADateOnlySetsTheDateAndEndsTheContentSearch` |

**S6, pourquoi rien ne le voit.** `validate` lance une tâche. Le classement lit la vue dans `AppModel.rankContentSearch`, au bout de cette tâche, après la préparation et l'encodage du texte. Les deux appels (`setCaptureDayFilter`, `validateContentSearch`) sont faits dans le même tour du fil principal : quel que soit leur ordre, la date est posée quand la vue est lue. La propriété visée par FR-002 (le premier classement publié porte sur la vue datée) est vérifiée par `testFR002_TheFirstPublishedRankingIsAlreadyLimitedToTheDate`. L'ordre « date d'abord » est gardé dans le code : il resterait juste si le corpus était un jour figé au moment de `validate`.

**Course possible, examinée.** Les jours datés arrivent par une observation asynchrone (`observeCaptureDays`, `.async(onQueue: .main)`). Si un classement lisait la vue avant leur arrivée, la vue datée serait vide. Quand les jours arrivent, la grille est recalculée et `ContentSearchRanking.reconcile` reclasse, puisque les entrées ne sont plus couvertes par le classement précédent (`covers`). C'est le chemin de la 087 (date changée pendant une recherche, `NearbyFilterCharacterizationTests.testCT1_…`). En tests, les jours arrivent toujours avant (20 passes sur 20). Dans l'app, l'encodeur de texte réel est bien plus lent que la lecture des jours.

## Passes complètes

- Passe 1 (`./Scripts/test.sh full`, 2026-12-19) : 2 828 réussis, 90 ignorés, **1 échec** : `AppLanguageInfrastructureTests.testShippedLanguagesHaveNoTestPrefixesOrUntranslatedDuplicates` (`FilterDateText.yearSpan`, voir plus haut).
- Passe 2 (`./Scripts/test.sh full`, 2026-12-19), après l'entrée de liste blanche et la mise en forme des lignes longues : **2 829 réussis, 90 ignorés, 0 échec. `PROFILE full: OK`** (SC-003).

## Contrôles manuels (SC-005, validés par l'auteur le 2026-12-20)

Dans l'app (`./Scripts/run-app.sh`), bibliothèque Librairie, champ de recherche en mode **Contenu**, Entrée après chaque saisie :

1. « anniversaire en 2024 » : pastille « 2024 » puis pastille de contenu « anniversaire » ; grille limitée à 2024, classée ; le champ garde « anniversaire en 2024 ».
2. « plage avant 2022 » : pastille « jusqu'en 2021 ». « plage après 2022 » : « depuis 2023 ».
3. « anniversaire -2022 » : pastille « jusqu'en 2022 ».
4. « anniversaire entre 2022 et 2025 » : pastille « 2022 – 2025 ».
5. Une requête anglaise, « beach before 2022 » : même comportement, app en français.
6. « affiche 1984 » : pastille « 1984 » ; croix de la pastille de date → la recherche « affiche » reste, la date part (Q3). Puis `affiche "1984"` → pas de pastille de date, recherche « affiche 1984 ».
7. « 2024 » seul, une recherche « mer » étant active : la recherche « mer » disparaît, seule la pastille « 2024 » reste (Q2).
8. Photos sans date : avec une date venue de la requête, le message « N photos sans date de prise de vue, exclues » s'affiche dans l'aide de la pastille.
9. Panneau « Filtres » : choisir du 01/01/2023 au 31/12/2023 → pastille « 2023 » (Q4, aussi pour le panneau). Après « plage avant 2022 », ouvrir le panneau : « Du » montre le 01/01/1800 (borne rangée telle quelle, attendu).
10. App en anglais (`CULLING_FORCE_LANGUAGE=en`) : « until 2021 », « since 2023 », « 2022 – 2025 ».
11. Mode **Nom** : « 2024 » reste un filtre de nom de fichier.
