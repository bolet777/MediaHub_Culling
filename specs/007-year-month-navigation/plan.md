# Implementation Plan: Navigation par années et mois

**Branch**: `007-year-month-navigation` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/007-year-month-navigation/spec.md`

**Statut (2026-12-02)** : **périmètre validé par l'utilisateur le 2026-12-02** (années décroissantes, `0001` à `9999`, dossier parent à sélectionner, année jamais déduite du nom de la racine) ; **close le 2026-12-02 (T001 à T031), cinq contrôles manuels de l'utilisateur réussis, commit local dédié**. L'état réel des tâches est dans `tasks.md`, les résultats dans `verification.md`.

## Summary

Permettre de **parcourir une bibliothèque rangée en `AAAA/MM`** : un arbre repliable sous la ligne de la bibliothèque affichée (années de la plus récente à la plus ancienne, années `0001` à `9999`, mois du calendrier, « Sans mois » et « Hors structure » pour que **aucune photo ne soit cachée**), des nombres qui s'additionnent, la vue exclusive d'une année ou d'un mois (grille, sélection, aperçu, clavier, barre), le retour à la bibliothèque entière, et un arbre qui suit les actualisations. La période est celle des **dossiers**, jamais celle de la date de prise de vue.

Approche : (1) une **fonction pure** `chemin relatif → classement` et un **index** (arbre + classement par photo) construit en mémoire depuis `[Photo]`, **sans table, sans migration, sans lecture de fichier** ; (2) **une seule logique de choix de vue** (`ViewScope` + `replaceScope(with:)`) qui remplace les remises à zéro copiées dans quatre fonctions, introduite **d'abord**, sous des tests de caractérisation, **avant** d'ajouter la période ; (3) des lignes de barre latérale indentées, du style existant ; (4) une démonstration temporaire. **Aucune refonte d'identité, aucun rapprochement de fichiers, aucune écriture.**

## Technical Context

**Language/Version**: Swift 5.9, paquet SwiftPM existant, macOS 14

**Primary Dependencies**: aucune nouvelle (GRDB, ImageIO, SwiftUI, AppKit déjà présents) ; rien de neuf n'est importé

**Storage**: **aucun** : catalogue inchangé à `v6` ; rien n'est persisté (période, état déplié)

**Testing**: XCTest ; dossiers, catalogues et préférences temporaires ; fixtures synthétiques de dossiers (`research.md`, section 11), bâties sur `TemporaryLibrary` ; images minuscules générées, jamais de vraie image

**Target Platform**: macOS 14+, application sandboxée

**Project Type**: application macOS native (SwiftUI + AppKit pour la grille)

**Performance Goals**: aucun seuil promis ; objectif indicatif de l'ordre de 100 ms pour construire l'arbre et choisir une période sur 50 000 chemins, **à mesurer (T006)** ; interface réactive

**Constraints**: aucune lecture de fichier pour l'arbre, aucune écriture, aucune table ; ne toucher ni `cull_*`, ni `src_*` ; disposition inchangée (taille minimale, trois colonnes) ; **les huit points d'entrée et de sortie de vue existants gardent leur nom, leur signature et leur comportement** ; aucune capacité présentée comme acquise sans test qui la lit

**Scale/Scope**: quelques années, douze mois par an, jusqu'à ~40 années ; dizaines de milliers de photos en mémoire (celles de la bibliothèque affichée, déjà chargées par la grille)

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Retrouver par la période **déjà inscrite dans l'organisation des dossiers** ; aucune IA, aucune analyse. |
| II. Application native et autonome | Passe. Aucune dépendance, aucune intégration. |
| III. Originaux intacts et collections virtuelles | Passe. Lecture seule : aucun fichier ni dossier créé, déplacé, renommé (SC-005, empreinte du dossier). La période est une **vue**, pas une collection ; l'arbre ne réorganise rien. |
| IV. Catalogue propre et données non confondues | Passe. **Aucune table**, rien d'écrit ; la période (dérivée du chemin) n'est confondue ni avec une date de prise de vue, ni avec une décision, un mot-clé, une personne ou une collection. Une actualisation ne touche aucune décision. |
| V. Lectures externes et interface réactive | Passe, sous réserve de la mesure T006 : aucun accès disque ; le calcul est O(n) en mémoire ; repli prévu hors du thread principal si la mesure l'exige. |
| VI. Essais proportionnés sur données temporaires | Passe. Fixtures synthétiques ; chaque test vise un risque listé (voir « Matrice de tests ») ; la **mesure** (T006) et la **validation manuelle** (T030) restent distinguées des tests. |

Aucune violation à justifier. Hypothèses ouvertes de la constitution : **aucune ne concerne** cette slice.

Écart avec `docs/` à **signaler** (constitution, « Governance ») : `docs/02-architecture.md` section 5 dit « chaque racine se déplie en années et mois » ; la slice déplie la bibliothèque **affichée** seulement (`research.md`, sections 4 et 12, D2). Résolution proposée : le noter dans `docs/` **à la clôture, si l'utilisateur valide**, comme en 006.

Complexité réelle à surveiller :

- la **mise en commun de la logique de vue** : toucher quatre fonctions de ~1 400 lignes de `MediaHubCullingApp.swift` que ~600 tests exercent indirectement (piège connu : le retour anticipé de `clearKeywordFilter()` ; les observations tardives) ;
- **l'arbre qui n'additionne pas** (une photo comptée deux fois, ou aucune) : traité par un classement **total** (un seul cas par photo) et les invariants de `data-model.md` ;
- **la confusion période de dossier / date de prise de vue** : traitée dans les textes (FR-019) et le vocabulaire ;
- **le coût à chaque émission de `photos`** pendant une découverte (section « Risques ») ;
- **la disposition** : indentation, chevrons séparés des zones de clic, quarante années, libellés longs (« Septembre »).

## Project Structure

### Documentation (cette slice)

```text
specs/007-year-month-navigation/
├── spec.md
├── plan.md                              # ce fichier
├── research.md                          # décisions, mesures à faire, fixtures
├── data-model.md                        # valeurs en mémoire ; aucune table
├── quickstart.md                        # démonstration et cinq contrôles
├── analysis.md                          # cohérence des documents
├── tasks.md
├── contracts/
│   ├── periodes-barre-laterale.md       # arbre, barre, messages, gestes
│   └── vue-exclusive.md                 # une seule logique de choix de vue
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingCore/
└── FolderPeriod.swift               # nouveau : PeriodRules, Placement, PeriodSelection, PeriodIndex (purs)

Sources/MediaHubCulling/
├── MediaHubCullingApp.swift         # modifié : ViewScope + replaceScope(with:), activePeriod, periodIndex, selectPeriod, leavePeriod
├── PeriodTree.swift                 # nouveau : PeriodText (textes purs) et lignes de l'arbre
├── LibraryWindow.swift              # modifié : arbre sous la ligne de la bibliothèque, surbrillance, message de période vide
└── KeywordFilterBar.swift           # modifié : une branche « Période » dans la barre de vue

Scripts/demo-library.sh              # modifié : --years et --years-refresh

Tests/Support/
└── PeriodLibraryFixtures.swift      # nouveau : liste de fichiers, nombres attendus, changements d'actualisation
Tests/CullingCoreTests/
├── FolderPeriodRulesTests.swift     # nouveau
└── PeriodIndexTests.swift           # nouveau
Tests/CullingMediaTests/
├── PeriodFixtureExportTests.swift   # nouveau : écriture de la démonstration (sautée sans variable d'environnement)
└── PeriodDemoFixturesTests.swift    # nouveau : refus du script de démonstration
Tests/MediaHubCullingTests/
├── ScopeTransitionTests.swift       # nouveau, écrit D'ABORD, vert sur le code actuel
├── PeriodModelTests.swift           # nouveau
├── PeriodRefreshModelTests.swift    # nouveau
├── PeriodGridTests.swift            # nouveau (fenêtre hors écran)
└── PeriodLayoutTests.swift          # nouveau (vraie LibraryWindow hors écran)
```

**Structure Decision** : pas de nouveau module. La logique pure va dans `CullingCore` (testable sans interface, sans GRDB) ; l'état de vue reste dans `AppModel` ; les vues SwiftUI dans `MediaHubCulling`. **Aucun fichier de `CullingMedia` n'est modifié** (rien à lire sur le disque).

## Conception

### Règles et index (`CullingCore/FolderPeriod.swift`, pur)

`PeriodRules.parseYear`, `parseMonth`, `placement(ofRelativePath:)` ; `Placement` ; `PeriodSelection` ; `PeriodIndex.build(from: [Photo])` (arbre, `placements` par identifiant, `outsideCount`, `total`). Valeurs, invariants et exemples : `data-model.md`, `research.md` section 2. Les deux bornes d'année sont deux constantes (`PeriodRules.yearRange`).

### Mise en commun de la logique de vue (`AppModel`, **avant** la période)

Voir `contracts/vue-exclusive.md`. En résumé : `ViewScope` + `replaceScope(with:)` ; les huit points d'entrée et de sortie existants **gardent** leurs signatures ; leurs corps appellent `replaceScope` ; `recomputeDisplayedPhotos()` devient un `switch` ; les propriétés publiées existantes restent et traduisent la valeur unique. **Ordre imposé** : tests de caractérisation verts (T002) → mise en commun (T007 à T009) → suite complète verte sans assertion modifiée → période (T012).

### Période (`AppModel`)

- `@Published private(set) var periodIndex: PeriodIndex`, reconstruit **dans l'observation de `photos`** (une fois par émission) ; vidé au changement de bibliothèque.
- `activePeriod: PeriodSelection?` (traduction de `ViewScope.period`) ; `selectPeriod(_:)` : sans effet si déjà affichée, sinon `replaceScope(with: .period(…))` ; **aucune requête, aucune observation** ; `leavePeriod()` ; `leaveCollection()` quitte aussi la période (ligne de la bibliothèque, FR-010) ; la surbrillance de la ligne de la bibliothèque tient compte de `activePeriod`.
- `displayedPhotos` pour la période : `photos.filter { selection.contains(periodIndex.placements[$0.id]) }`.
- Affichage : `expandedYears: Set<Int>`, `isPeriodTreeCollapsed`, `togglePeriodTree()`, `toggleYear(_:)` ; l'année de la période affichée est dépliée d'office ; une année disparue sort de `expandedYears` ; remis à zéro au changement de bibliothèque.
- Nombres provisoires : `areCollectionCountsProvisional` (existant).
- Un test verrouille que **ni `selectPeriod`, ni `leavePeriod`, ni la construction de l'arbre** n'écrivent dans le catalogue ni n'ouvrent de fichier (I8).

### Interface (`MediaHubCulling`)

`PeriodText` (textes et libellés d'accessibilité, purs) ; lignes de l'arbre sous `SidebarRow` ; chevrons à zone de clic distincte ; branche « Période » de la barre de vue ; message « Aucune photo dans cette période. ». Règles de disposition de `contracts/periodes-barre-laterale.md`. Les vues existantes ne changent pas, sauf : une condition de plus pour la surbrillance de la ligne de la bibliothèque et pour son clic de sortie.

### Données de démonstration

`Scripts/demo-library.sh --years [dossier]` crée `/tmp/culling-demo-years` (29 photos de `research.md`, section 11) ; `--years-refresh [dossier]` applique **une fois** quatre ajouts (nouveau mois, nouvelle année, un fichier de plus). Mêmes garde-fous que `--people` : dossier temporaire créé par le script (marqueur `.culling-demo-fixtures`), refus d'un dossier non vide, d'un lien symbolique, hors des répertoires temporaires ; **aucune suppression ni déplacement** (le script n'écrit que dans le dossier de démonstration, et seulement des fichiers nouveaux). Écriture par un test Swift sauté sans variable d'environnement (`CULLING_EXPORT_YEARS`, `CULLING_YEARS_REFRESH`), comme `PeopleFixtureExportTests`.

## Risques

| Risque | Réponse |
|---|---|
| Régression d'une vue existante pendant la mise en commun | tests de caractérisation d'abord ; aucune assertion existante modifiée (SC-007) ; arrêt si une doit l'être |
| Coût de reconstruction pendant la découverte (100 000 photos, lots) | mesure T006 ; replis prévus mais non construits : calcul hors du thread principal, ou pas de reconstruction tant que l'arbre est replié et qu'aucune période n'est affichée (`research.md`, section 9) |
| Arbre qui ne s'additionne pas | classement total ; invariants de `data-model.md` testés sur jeux fixes **et** aléatoires (graine fixe) |
| Confusion avec la date de prise de vue | vocabulaire, infobulles, FR-019, test des textes (aucune occurrence de « prise le », « daté ») |
| Disposition (indentation, chevron, quarante années) | tests hors écran dans la vraie `LibraryWindow` ; jugement final par l'utilisateur (contrôle 1 et 5) |
| Fixtures qui ne ressemblent pas aux dossiers réels de l'utilisateur | déclaré (`research.md`, section 13) ; aucune bibliothèque réelle n'est regardée |
| Observation tardive d'une vue quittée | invariant I7, testé avec une observation retardée (comme `testAPersonViewOpenedWhileReadingIsPartialUntilTheReadingEnds`) |

## Matrice de tests (tout est temporaire)

| Risque | Test (fichier) | Preuve |
|---|---|---|
| Règles de forme (année, mois, ASCII, bornes, fichier ignoré, NFC) | `FolderPeriodRulesTests` | table de `research.md`, section 2, ligne par ligne |
| Classement total et sommes | `PeriodIndexTests` | nombres de SC-001 ; invariants 1 à 7 (listes fixes + aléatoires) |
| Ordre et libellés | `PeriodIndexTests`, `PeriodModelTests` | années décroissantes, mois 1 à 12, « Sans mois » puis « Hors structure » |
| Vue exacte, nombres égaux, ordre de la bibliothèque | `PeriodModelTests` | pour **chaque** ligne : ligne = barre = grille ; contenu exact |
| Sélection et aperçu au changement de période | `PeriodModelTests` | conservée si présente, vidée sinon, jamais déplacée |
| Retour : bouton et ligne de la bibliothèque ; filtre non touché par la ligne | `PeriodModelTests` | sélection conservée, grille entière |
| Exclusivité, huit transitions, aucune combinaison | `ScopeTransitionTests` | I1 à I7 |
| Aucune écriture, aucun disque (I8) ; dossier supprimé après découverte | `PeriodModelTests` | empreinte du dossier ; écritures du catalogue comptées ; navigation après suppression du dossier |
| Actualisation : nouveau mois, nouvelle année, fichier ajouté, mois disparu, période vide | `PeriodRefreshModelTests` | nombres de SC-006 ; vue qui reste ; état déplié conservé |
| Bibliothèque absente ou inaccessible | `PeriodRefreshModelTests` | arbre et vues d'après le catalogue ; aucune photo retirée ; texte « d'après le catalogue » |
| Relancement | `PeriodRefreshModelTests` | nouveau modèle, même catalogue : vue entière, années repliées, décisions et appartenances intactes |
| Nombres provisoires | `PeriodRefreshModelTests` | « … » pendant la découverte, absent après |
| Grille, flèches, `P` `R` `X` `U`, avance automatique dans une période | `PeriodGridTests` | fenêtre hors écran, comme `PeopleGridTests` |
| Disposition | `PeriodLayoutTests` | 40 années ; largeur minimale ; « Septembre », « Hors structure » ; chevrons ; surbrillance ; bibliothèque absente |
| Textes | `PeriodModelTests` | libellés d'accessibilité ; infobulles ; absence de « prise le » |
| Démonstration | `PeriodDemoFixturesTests` | refus (sans marqueur, autre marqueur, non vide, lien symbolique, hors temporaire), une seule application |
| Catalogue inchangé | `PeriodIndexTests` ou test de schéma existant | `v1` à `v6` identiques ; aucune table de plus |

**Mutations** (T026) : seize modifications ciblées sur des copies, contrôle de restauration par SHA-256, comme en 005 et 006 ; liste dans `tasks.md`.

## Ordre de réalisation

1. **Préparation** (T001, T002) : fixtures et tests de caractérisation **verts sur le code actuel**.
2. **Fondations** (T003 à T009) : règles pures, index, mesure, mise en commun de la logique de vue ; **suite complète verte sans assertion modifiée**.
3. **US1** (T010 à T015) : l'arbre, la vue, le retour. **Essayable seul** (jalon).
4. **US2** (T016, T017) : aucune photo cachée.
5. **US3** (T018 à T020) : actualisation, volume absent, relancement.
6. **US4** (T021, T022) : cohabitation avec les quatre autres vues.
7. **Disposition, démonstration, mutations, documents** (T023 à T028).
8. **Point d'arrêt** (T029) : checklist à l'utilisateur ; essais manuels (T030) ; clôture (T031) seulement après sa validation.

## Complexity Tracking

Aucune violation de la constitution. Une seule **complexité acceptée et justifiée** : la mise en commun de la logique de vue (cinq vues, une règle) est le travail le plus risqué de la slice ; la simplification qu'elle apporte (une remise à zéro au lieu de quatre) est la raison pour laquelle on la fait **maintenant** plutôt que de copier une cinquième fois.
