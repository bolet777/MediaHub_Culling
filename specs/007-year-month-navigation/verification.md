# Bilan de vérification : 007-year-month-navigation (2026-12-02)

**Statut : close le 2026-12-02. Implémentée, vérifiée par des contrôles automatisés (section 2), une mesure (section 3) et des mutations (section 4), puis validée à la main par l'utilisateur sur cinq contrôles le même jour (section 5). Commit local dédié, aucun push. Réserves conservées : VoiceOver n'a pas été vérifié ; un vrai démontage de volume n'a pas été essayé ; la forme réelle de vos dossiers n'est pas couverte ; la performance de l'application entière n'est pas validée (la mesure ne porte que sur l'index).**

Ce document distingue quatre choses, qu'il ne faut pas confondre :

1. ce qui est **implémenté** (section 1) ;
2. les **contrôles automatisés** exécutés par l'agent (`swift test`, compilation, mutations, mesure) ;
3. les **essais manuels de l'utilisateur** : **cinq contrôles, le 2026-12-02** (section 5) ;
4. ce qui **n'est pas prouvé**, y compris par les tests (section 6).

Un test vert ne remplace pas un essai manuel. **L'agent n'a émis aucune touche ni aucun clic système, n'a lancé aucune application, n'a rien installé dans `/Applications`, n'a ouvert aucune bibliothèque réelle, et n'a pas poussé ; il n'a commité qu'après la validation de l'utilisateur.** Les tests, le script de démonstration et les mutations n'ont utilisé que des dossiers temporaires, des images minuscules inventées et des catalogues jetables ; les mutations ont été appliquées à une **copie** du dépôt, jamais au dépôt.

## 1. Ce qui est implémenté

| Fonctionnalité | Où |
|---|---|
| Classement **par nom de dossier** : année = premier segment de dossier de quatre chiffres ASCII, de `0001` à `9999` (aucune borne historique) ; mois = deuxième segment, deux chiffres ASCII de `01` à `12` ; le nom du fichier n'est jamais un segment ; « Sans mois » ; « Hors structure ». **Pas une validation de date de prise de vue.** | `Sources/CullingCore/FolderPeriod.swift` (`PeriodRules`, `Placement`, `PeriodIndex`) |
| Arbre repliable sous la ligne de la **bibliothèque affichée** : années de la plus récente à la plus ancienne, mois croissants ; nombres qui s'additionnent (mois + « Sans mois » = année ; années + « Hors structure » = en-tête) ; aucune ligne à zéro ; absent si aucune année n'est reconnue | `PeriodTree.swift`, `LibraryWindow.swift` |
| Vue **exclusive** d'une période (année, mois, « Sans mois », « Hors structure »), barre « Période (dossiers) », bouton « Toute la bibliothèque » ; sélection conservée si sa photo est dans la période, vidée sinon (aperçu compris) ; ligne de la bibliothèque : quitte la période | `MediaHubCullingApp.swift`, `KeywordFilterBar.swift` |
| **`ViewScope` partagé** : `replaceScope(with:)` est l'unique point d'entrée et de sortie des cinq vues (bibliothèque, filtre, collection intelligente ou manuelle, personne, période) ; `recomputeDisplayedPhotos()` est un `switch` | `ViewScope.swift`, `MediaHubCullingApp.swift` |
| Actualisation et catalogue : l'index se déduit des chemins relatifs déjà connus du catalogue ; **aucun accès disque au clic** ; bibliothèque absente : mêmes nombres, mention « D'après le catalogue » ; relance : bibliothèque entière, arbre replié | `MediaHubCullingApp.swift` |
| Aucune table, aucune migration (`v6` inchangé), aucun fichier lu ni écrit | — |
| Démonstration : `Scripts/demo-library.sh --years [dossier]` (29 photos) et `--years-refresh [dossier]` (quatre ajouts, une fois ; ni suppression ni déplacement) | `Scripts/demo-library.sh`, `PeriodFixtureExportTests`, `PeriodDemoFixturesTests` |
| Documentation : **il faut sélectionner le dossier parent qui contient les années** ; l'année n'est jamais déduite du nom de la racine (si `Photos/2024` est choisi, tout est « Hors structure ») | `README.md`, `quickstart.md`, `spec.md`, `research.md`, messages du script |

## 2. Contrôles automatisés (2026-12-02)

- **`swift test` complet : 694 tests exécutés** (`MediaHubCullingTests` 330, `CullingMediaTests` 150, `CullingCoreTests` 214), **7 sautés par construction** (3 de la 005, 2 de la 006, 2 de `PeriodFixtureExportTests`), **0 échec**. La 007 en ajoute **88** (10 + 11 + 1 + 9 + 10 + 17 + 8 + 7 + 6 + 2 + 7).
- **`swift build`** : réussi ; aucune ligne `warning:` dans les journaux de `swift build` et de `swift test`.
- **Mise en commun de `ViewScope`** : les **9 tests de caractérisation** (`ScopeTransitionTests`) ont été écrits et passés **au vert sur le code d'avant le refactor**, puis **n'ont pas été modifiés** ; ils passent encore. `git diff --stat -- Tests/` ne montre que `Tests/README.md` : **aucun test existant n'a été modifié** (SC-007). Aucune assertion n'a été relâchée pour faire passer un test.
- **Copie isolée reconstruite** : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` → `.build/app-test/MediaHubCulling.app`. **Ni lancée ni installée** ; rien dans `/Applications`.
- **Dossier de démonstration créé** : `/tmp/culling-demo-years` (`Scripts/demo-library.sh --years`, 29 photos synthétiques), **non actualisé**.

### Ce que prouvent les tests, famille par famille

| Famille | Preuve | Limite |
|---|---|---|
| Règles année / mois / fichier / segments vides / chiffres non ASCII | `FolderPeriodRulesTests` (10) | cas écrits par nous |
| Nombres, ordre, additions et exclusivité (7 invariants, fixture **et** listes aléatoires à graine fixe) | `PeriodIndexTests` (11) | idem ; la graine est fixe |
| Sous-dossiers profonds, chemins invalides, fichiers hors structure, ligne = barre = grille | `PeriodModelTests` (17) | les chemins de la fixture |
| Retour à la bibliothèque depuis toutes les vues, une seule vue à la fois | `ScopeTransitionTests` (9), `ScopeTransitionPeriodTests` (10), `PeriodModelTests` | — |
| Sélection, aperçu, avance automatique dans une période | `PeriodGridTests` (8), fenêtre hors écran | **clavier simulé** (pas d'événement système) |
| Actualisation, période vide, volume absent, relance | `PeriodRefreshModelTests` (7) | « volume absent » = dossier **déplacé** d'un dossier temporaire, pas un vrai volume externe débranché |
| Disposition (40 années, largeur minimale, libellés longs, zones) | `PeriodLayoutTests` (6) | **géométrie seulement : rien n'est vu** ; ni troncature, ni surbrillance, ni zones de clic constatées à l'œil |
| Aucune écriture, aucun fichier ouvert | tests d'empreinte de tables et de dossier | l'absence d'accès disque **au clic** n'est prouvée qu'indirectement (bibliothèque absente : les nombres sortent du catalogue) |

## 3. Mesure T006 (50 000 chemins) : conditions et limites

`PeriodIndexMeasureTests` (aucune assertion de temps) ; **build release**, 18 cœurs, macOS 26.7.3 (25G342), chemins **synthétiques en mémoire**, **sans interface, sans base de données, sans tri de la liste** ; 7 passages.

| Opération | 50 000 chemins | 100 000 chemins |
|---|---|---|
| Construction de l'index (`PeriodIndex.build`) | min 2,3 ms, médiane 2,3 ms, max 2,5 ms | médiane 4,6 ms |
| Filtre d'un mois | médiane 0,5 ms | médiane 0,9 ms |
| Filtre d'une année | médiane 0,6 ms | médiane 1,2 ms |
| Filtre « Hors structure » | médiane 0,5 ms | médiane 1,1 ms |

Historique honnête : la première version de l'analyse d'un chemin coûtait environ **40 ms** à 50 000 chemins en release ; elle a été **réécrite** (passage unique sur les octets UTF-8) pour **2,3 ms**. En build de **débogage**, la même construction prend environ **121 ms** à 50 000 chemins : c'est ce que `swift test` exécute, d'où l'absence de seuil dans la suite. Le repli « calcul hors du thread principal » de `research.md`, section 9, n'a donc pas été nécessaire.

**Cette mesure ne valide pas la performance de l'application.** Elle ne couvre ni la lecture du catalogue, ni la découverte des fichiers, ni l'observation GRDB, ni le rendu de la grille, ni le défilement. Une machine plus lente, un build de débogage ou un thread chargé donneront d'autres chiffres.

## 4. Contrôle par mutation (T026)

Méthode : **copie du dépôt** (`/tmp/culling-mutation`, sans `.build` ni `.git`), préconstruite ; pour chaque mutation, une seule modification textuelle exacte (le texte à remplacer doit exister **une seule fois**), `swift test --filter` sur neuf suites (`FolderPeriodRulesTests`, `PeriodIndexTests`, `PeriodModelTests`, `PeriodGridTests`, `PeriodRefreshModelTests`, `ScopeTransitionTests`, `ScopeTransitionPeriodTests`, `PeriodLayoutTests`, `PeriodDemoFixturesTests`), restauration, **vérification par empreinte SHA-256** du fichier restauré contre le dépôt, puis contrôle final des quatre fichiers modifiables : **intégrité confirmée**. Le dépôt n'a jamais été modifié. Le script est jetable et n'est **pas** dans le dépôt.

| # | Mutation | Verdict | Détectée par (extraits) |
|---|---|---|---|
| M01 | borne haute des années 9999 → 2099 | **détectée** (13) | `FolderPeriodRulesTests.testAYearIsExactlyFourASCIIDigitsFrom0001To9999`, `FolderPeriodRulesTests.testNoHistoricalBoundIsInventedTheOldAndTheFarAreYearsToo` |
| M02 | borne basse des années 1 → 1826 | **détectée** (13) | `FolderPeriodRulesTests.testAYearIsExactlyFourASCIIDigitsFrom0001To9999`, `FolderPeriodRulesTests.testNoHistoricalBoundIsInventedTheOldAndTheFarAreYearsToo` |
| M03 | mois : longueur non vérifiée (un chiffre accepté) | **détectée** (10) | `FolderPeriodRulesTests.testPlacementTableFromTheResearchNote`, `FolderPeriodRulesTests.testWhatIsNotAMonthIsNotRecognized` |
| M04 | mois 13 accepté | **détectée** (12) | `FolderPeriodRulesTests.testPlacementTableFromTheResearchNote`, `FolderPeriodRulesTests.testWhatIsNotAMonthIsNotRecognized` |
| M05 | le fichier compte comme segment | **détectée** (1) | `FolderPeriodRulesTests.testTheFileIsNeverASegmentAFileNamedLikeAYearOrAMonthIsJustAFile` |
| M06 | « Sans mois » absent du compte de l'année | **détectée** (12) | `PeriodDemoFixturesTests.testTheChangesDoWhatTheDemoPromises`, `PeriodIndexTests.testAnEmptyFolderAndUnsupportedFilesHaveNoPhotoSoNoLine` |
| M07 | « Hors structure » jamais compté | **détectée** (14) | `PeriodIndexTests.testAFolderChosenAtTheLevelOfAYearIsEntirelyOutsideTheStructure`, `PeriodIndexTests.testALibraryWithoutAYearHasNoTree` |
| M08 | années en ordre croissant | **détectée** (8) | `PeriodDemoFixturesTests.testTheChangesDoWhatTheDemoPromises`, `PeriodIndexTests.testTheReferenceLibraryGivesTheFrozenNumbers` |
| M09 | la sélection passe à la première photo quand sa photo sort de la vue | **détectée** (4) | `PeriodGridTests.testChangingPeriodClearsTheSelectionAndThePreviewWhenItsPhotoIsNotInTheNewOne`, `PeriodModelTests.testTheSelectionIsKeptIfItsPhotoIsInThePeriodAndClearedOtherwiseNeverMoved` |
| M10 | la période conserve le filtre (vue non exclusive) | **détectée** (2) | `ScopeTransitionPeriodTests.testEveryTransitionBetweenAPeriodAndAnotherViewLeavesOnlyTheLastViewActive`, `ScopeTransitionPeriodTests.testTheSelectionIsKeptIfItsPhotoIsInTheNewViewAndClearedOtherwiseNeverMoved` |
| M11 | selectPeriod dépend du disque (dossier absent : refus) | **détectée** (1) | `PeriodRefreshModelTests.testAnAbsentFolderStillAnswersEveryRowFromTheCatalogWithoutReadingAnyFile` |
| M12 | la période vide se ferme toute seule | **détectée** (3) | `PeriodLayoutTests.testThePeriodBarAndTheEmptyPeriodMessageKeepTheLayoutAtTheNarrowestWindow`, `PeriodModelTests.testCountsAddUpAndAreExclusive` |
| M13 | la ligne de la bibliothèque (leaveCollection) ne quitte pas la période | **détectée** (3) | `PeriodModelTests.testEveryExitReturnsTheWholeLibraryAndASimpleFilterIsNotTouchedByLeavingACollection`, `ScopeTransitionPeriodTests.testALongSeriesOfNavigationsLeavesDecisionsMembershipsKeywordsAndPeopleIdentical` |
| M14 | expandedYears remis à zéro à chaque reconstruction (actualisation) | **détectée** (2) | `PeriodRefreshModelTests.testAMonthWhoseFilesAllDisappearLosesItsRowAndAYearWhoseFilesAllDisappearIsForgotten`, `PeriodRefreshModelTests.testARefreshAddsTheNewMonthTheNewYearAndTheNewFileAndKeepsTheViewAndTheFoldState` |
| M15 | chiffres non ASCII acceptés (pleine chasse, arabo-indiens) | **détectée** (1) | `FolderPeriodRulesTests.testPlacementTableFromTheResearchNote` |
| M16 | suffixe « … » des nombres provisoires absent | **détectée** (1) | `PeriodModelTests.testTheTextsOfTheContract` |
| U1 | [UI] ligne « Hors structure » jamais rendue | **non détectée** (0) : attendu, voir note | — |
| U2 | [UI] la ligne de la bibliothèque reste surlignée pendant une période | **non détectée** (0) : attendu, voir note | — |
| U3 | [UI] le chevron d'une année choisit aussi la période | **non détectée** (0) : attendu, voir note | — |
| R1 | replaceScope n'annule pas l'observation de la personne | **non détectée** (0) : voir note | — |
| R2 | replaceScope ne rend pas le clavier à la grille | **détectée** (6) | `PeriodModelTests.testChoosingAPeriodPublishesTheGridOnceAndGivesTheKeyboardBack`, `PeriodModelTests.testEveryExitReturnsTheWholeLibraryAndASimpleFilterIsNotTouchedByLeavingACollection` |

**16 mutations sur 16 détectées.** Écarts de formulation avec `tasks.md` (même intention) : M07 retire « Hors structure » **du compte** (et non seulement de l'affichage), M09 sélectionne la première photo au lieu de vider, M11 **refuse** la période si le dossier n'existe pas sur le disque.

Cinq mutations **supplémentaires** : U1 à U3 (interface) et R1, R2 (refactor).

- **U1, U2, U3 : non détectées, comme attendu.** Elles ne changent que le rendu de la vue SwiftUI (une ligne jamais dessinée, la ligne de la bibliothèque encore surlignée pendant une période, un chevron qui choisit aussi la période). Les tests hors écran mesurent une géométrie et le modèle ; ils **ne voient pas** ces défauts. **Ils ne sont couverts que par le regard de l'utilisateur** (contrôles 1, 2 et 4 de la section 5) : ce n'est pas une preuve automatique.
- **R1 : non détectée, et sans effet observable.** La mutation ne remet pas à zéro `personSubscription` dans `clearScopeState()`. Le rappel de cette observation garde déjà `activePerson?.nameKey == nameKey` : quitter la personne vide `activePerson`, le rappel retardataire ne fait donc rien, et le réabonnement remplace l'ancienne observation. C'est une défense en profondeur redondante, pas un trou de comportement ; **je n'ai pas ajouté de test** qui ne vérifierait qu'un détail interne.
- **R2 : détectée** (6 tests) : le clavier est bien rendu à la grille à chaque changement de vue.

## 5. Validation manuelle réalisée par l'utilisateur (2026-12-02)

**Ces essais sont ceux de l'utilisateur, faits avec son propre clavier et sa propre souris ; l'agent n'a émis aucune touche ni aucun clic.** Ils sont distincts des tests automatisés des sections 2 à 4. L'utilisateur a déclaré, le 2026-12-02, que les **cinq contrôles manuels passent** :

1. arbre et compteurs ;
2. sélection des périodes ;
3. sélection et décisions ;
4. exclusivité des vues ;
5. actualisation et relance.

Aucun détail supplémentaire (valeurs observées, captures, durées) n'a été communiqué : aucun n'est consigné ici. Le contrôle 5 comprend l'actualisation : contrairement aux slices 004 à 006, elle **a donc été essayée à la main**, selon la déclaration de l'utilisateur.

**Ce que ces essais ne disent pas** : ils n'établissent ni VoiceOver (jamais écouté), ni le comportement avec un **vrai volume externe démonté** (non essayé), ni la forme réelle des dossiers de l'utilisateur, ni la performance de l'application sur de grandes bibliothèques. L'utilisateur n'a rien déclaré sur ces points.

## 6. Ce qui n'est pas prouvé

- Le **rendu détaillé** : troncature au milieu, indentation, défilement de la barre latérale avec quarante années (géométrie mesurée hors écran). Les contrôles manuels de la section 5 passent, mais l'utilisateur n'a communiqué aucun détail sur ces points.
- La **forme réelle de vos dossiers** : `AAAA-MM`, `AAAA/MM-Nom`, `AAAA/AAAA-MM-JJ` sont « Hors structure » ou « Sans mois » par la règle stricte, par choix.
- Un vrai **volume externe démonté ou débranché** : **non essayé** ; seul un dossier temporaire déplacé est testé.
- La **performance de l'application** sur de grandes bibliothèques (section 3 : la construction de l'index seule).
- **VoiceOver** : libellés d'accessibilité testés comme textes, jamais écoutés ; **non vérifié**.
- Un dossier choisi au niveau d'une année est entièrement « Hors structure » (limite déclarée, documentée, jamais devinée d'après le nom de la racine).

## 7. Rien n'a été fait au-delà du périmètre

Pas de push. Le commit local de clôture (T031) a été fait **après** la validation de l'utilisateur ; l'écart « arbre de la bibliothèque affichée » est consigné dans `docs/02-architecture.md` à ce moment. Aucune bibliothèque réelle touchée, aucune application installée ni lancée, aucune touche système synthétique.
