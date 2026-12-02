# Implementation Plan: Sélection multiple et actions groupées

**Branch**: `011-multi-selection` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/011-multi-selection/spec.md`

**Statut** : close le 2026-12-02. Cinq contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02, distincts des tests (`verification.md`). Commit local dédié, aucun push.

## Summary

La personne sélectionne plusieurs photos de la grille (clic, ⌘-clic, ⇧-clic, ⌘A), voit combien, puis applique **une décision** ou **un ajout à une collection manuelle** à **toutes** en **une transaction**, sur une **cible d'identifiants fixée au déclenchement**. `selectedPhotoID` reste la **photo principale** (aucun lecteur des slices 009 et 010 ne change) ; l'ensemble vit à côté, en règles **pures** testables. Le catalogue gagne **deux fonctions** sur des tables **existantes** (`setDecisions`, `addPhotos`), sans migration. Retrait groupé, ⇧ + flèches et « nouvelle collection avec la sélection » sont **reportés** (D1 à D3).

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14.

**Primary Dependencies** : SwiftUI (panneau, bandeaux), AppKit (`NSCollectionView` : gestes, `selectAll(_:)`, `undoManager`), GRDB (transactions). Aucune dépendance nouvelle.

**Storage** : catalogue SQLite `v7`, **inchangé** : écritures dans `cull_decision` et `cull_member` existantes.

**Testing** : XCTest ; fixtures **temporaires** (catalogue et dossier créés par le test) ; événements `NSEvent` remis **directement** à la vue.

**Stratégie de tests** (constitution, principe VI) : tests **ciblés** sur ce qui change (règles pures, catalogue, grille, modèle) pendant le développement ; **une** passe complète et **une** compilation à la fin ; **trois** mutations ciblées sur copie jetable (cible fixée, transaction, sélection masquée), SHA-256 avant et après, **aucune** campagne systématique ; attentes asynchrones **bornées** avec échec explicite ; essais graphiques et limites **dits à part**.

**Target Platform** : macOS 14+, application sandboxée.

**Project Type** : application de bureau (SwiftPM, trois cibles de production).

**Performance Goals** : **aucun seuil asserté**. Mesures **sur demande** (T004) : ⌘A et résumé à 20 000 photos, écriture groupée de 20 000 décisions ; seuil de décision : 100 ms pour garder l'écriture synchrone (`research.md`, section 6).

**Constraints** : aucune écriture sur un original, un sidecar ou un dossier de la bibliothèque ; sélection **non persistée** ; aucune modification du comportement pour 0 ou 1 photo (FR-030).

**Scale/Scope** : de 2 à 20 000 photos sélectionnées ; au-delà **non vérifié**.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | **Conforme** : trier un lot se **voit** et s'essaie ; aucune analyse. |
| II. Application native et autonome | **Conforme** : SwiftUI + AppKit, aucune dépendance externe. |
| III. Originaux intacts, collections virtuelles | **Conforme** : seules `cull_decision` et `cull_member` sont écrites ; test d'empreinte du dossier (SC-010). |
| IV. Catalogue propre, données non confondues | **Conforme** : aucune migration ; une décision manuelle n'est **jamais** écrasée par autre chose qu'une action explicite (et reversible par « Annuler »). |
| V. Lectures externes, interface réactive | **Conforme** : aucune lecture externe ; mesure T004 décide de sortir l'écriture du fil d'interface. |
| VI. Essais proportionnés sur données temporaires | **Conforme** : voir la stratégie ci-dessus ; mutations limitées aux protections critiques (décisions, transactions). |

Re-contrôle après conception (section « Conception ») : **inchangé**.

## Project Structure

### Documentation (this feature)

```text
specs/011-multi-selection/
├── spec.md                         # quatre histoires, FR-001 à FR-030, SC-001 à SC-012
├── plan.md                         # ce fichier
├── research.md                     # constats, choix, D1 à D6, découpage, mutations, démonstration
├── data-model.md                   # SelectionState, règles pures, invariants S1 à S8, API du catalogue K1 à K9
├── contracts/selection-groupee.md  # gestes, touches, textes exacts, panneau, états
├── quickstart.md                   # démonstration et cinq contrôles manuels
├── tasks.md                        # T001 à T033
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingMedia/
├── SelectionRules.swift            # NOUVEAU, pur : SelectionState, SelectionGesture, règles, plages, afterViewChange / afterRefresh
└── GroupDecisionSummary.swift      # NOUVEAU, pur : comptes par état, uniforme / mixte

Sources/CullingCore/
├── Catalog.swift                   # MODIFIÉ : corps de setDecision extrait en fonction statique ; signatures et comportement inchangés
├── CatalogDecisionsGroup.swift     # NOUVEAU : DecisionChange, GroupDecisionResult, setDecisions
└── CatalogMembers.swift            # MODIFIÉ : addPhotos (boucle sur insertMember) + GroupMemberAddResult

Sources/MediaHubCulling/
├── GroupActionText.swift           # NOUVEAU, pur : pluriels, accords, textes du contrat
├── GroupActionPanel.swift          # NOUVEAU : panneau de groupe (compteur, état, boutons, menu d'ajout) et bandeau de résultat
├── DecisionShortcut.swift          # MODIFIÉ : selectAllKey (⌘ seul), même Environment ; isAllowed inchangée
├── PhotoGrid.swift                 # MODIFIÉ : multi-sélection, gestes de souris, principale (plus de `.first`), selectAll(_:), undoManager, pastille
├── PhotoPreview.swift              # MODIFIÉ : panneau de groupe à la place de DecisionPanel et CollectionMembershipPanel si ≥ 2 ; titre « Photo principale »
├── DecisionPanel.swift             # MODIFIÉ : case d'avance grisée (explication) si ≥ 2
├── LibraryWindow.swift             # MODIFIÉ : bandeaux (compteur, résultat), « Retirer » de la barre grisé si ≥ 2
└── MediaHubCullingApp.swift        # MODIFIÉ (minimum) : selection, applySelection, drapeau de changement de vue, decide → decideGroup, undoManager

Tests/
├── Support/SelectionFixtures.swift # NOUVEAU : catalogue temporaire de N photos, décisions variées, collections manuelles
├── CullingMediaTests/              # SelectionRulesTests, GroupDecisionSummaryTests, SelectionMeasureTests (sur demande), SelectionDemoFixturesTests
├── CullingCoreTests/               # GroupDecisionTests, GroupMembershipTests
└── MediaHubCullingTests/           # SelectionCharacterizationTests, SelectionModelTests, SelectionGridTests, GroupShortcutTests, GroupActionTextTests, GroupActionModelTests, GroupUndoTests, GroupCollectionModelTests, SelectionTransitionTests, SelectionLayoutTests

Scripts/demo-library.sh             # + --selection, --selection-move disparition
```

## Conception

### Règles pures (`CullingMedia`)

`SelectionState` (ordre d'ajout, ancre ; principale = dernier) et `SelectionRules` : tout geste, plage et réconciliation avec la grille (`data-model.md`, section 2). **Sans AppKit, sans catalogue** : testable en table, par séquences pseudo-aléatoires et contre un **modèle de référence indépendant** (SC-001, SC-002). `GroupDecisionSummary` : comptes par état, uniforme / mixte.

### Catalogue (`CullingCore`)

`setDecisions` et `addPhotos` : **une** `pool.write` chacune, corps partagés avec les fonctions d'une photo (`static`), **photos absentes** dans `missing`, état identique non réécrit, `previous` relevé **dans** la transaction. Les fonctions d'une photo ne changent ni de signature ni de comportement (K8).

### Modèle (`AppModel`)

`selection` publiée ; **porte unique** `applySelection` ; toute écriture directe de `selectedPhotoID` ramène à `{id}` (S5). `pendingViewChange` distingue vue changée et actualisation. `decide` : branche groupée **avant** le corps actuel, qui reste intact. `decideGroup` : copie la cible, appelle `beforeGroupWrite` (test seulement), écrit, publie `groupResult`, enregistre « Annuler », **ne bouge ni sélection ni focus**, rend le clavier à la grille.

### Interface

`GridCollectionView` : `allowsMultipleSelection = true` pour le **dessin** ; le **calcul** vient de `SelectionRules` (rappel `onSelectionGesture`). `selectAll(_:)` surchargée ; `undoManager` renvoie celui du modèle. Les cellules reçoivent `isPrimary` (cadre épais) ou la pastille. `PhotoPreview` montre le panneau de groupe à la place des deux blocs d'écriture de photo si ≥ 2.

### Seules modifications de règle existante

Celles de `spec.md`, section « Seules modifications de règle existante » : **quatre**, toutes inactives pour 0 ou 1 photo. **Test de caractérisation avant** (T002), **test du nouveau comportement après**.

### Données de démonstration

`Scripts/demo-library.sh --selection [dossier]` crée `/tmp/culling-demo-selection` (36 photos synthétiques + une photo à supprimer) ; `--selection-move <dossier> disparition` supprime **une** image, **une seule fois**. Mêmes garde-fous que les démonstrations précédentes (marqueur, lien symbolique, hors temporaire, dossier non vide, aucun `rm -rf`).

## Risques

| Risque | Réponse |
|---|---|
| **Décision sur des photos que l'on ne voit plus** (sélection masquée après filtre ou rescan) | S1 ; règles `afterViewChange` / `afterRefresh` ; séquences pseudo-aléatoires ; **mutation G03** |
| **Cible qui change entre déclenchement et écriture** | cible **copiée** ; `beforeGroupWrite` modifie la sélection entre-temps ; **mutation G01** |
| **Succès partiel silencieux** | une transaction ; erreur injectée **au milieu** (déclencheur SQL) ; **mutation G02** ; photos absentes **dites** |
| **Écraser des décisions différentes sans retour** (⌘A puis `X`) | « Annuler » (D5) ; état mixte **visible avant** l'action ; relevé `previous` dans la transaction |
| **Régression de la grille à une photo** (clic, flèches, double-clic, défilement, garde) | caractérisation **avant** de toucher `PhotoGrid` (T002) ; inventaire de chaque `selectionIndexPaths.first` ; aucune assertion existante affaiblie (SC-011) |
| **⌘A qui contourne le modèle** (`selectAll(_:)` natif) | surcharge ; test ; **vérification T003** ; essai manuel |
| **Aperçu qui bascule en silence** (⌘A, ⇧-clic) | la principale est dernière de l'ordre ; ⌘A ne la change pas ; test |
| **Un contrôle de photo (croix « Retirer ») qui agit sur la seule principale** | remplacé par le panneau de groupe ; barre grisée ; test de présence |
| **Vue agrandie ou comparaison avec une sélection multiple** | S6 ; réduction à l'ouverture ; `C` sans effet ; tests de transition |
| **`MediaHubCullingApp.swift` qui grossit** | règles dans `SelectionRules`, texte dans `GroupActionText`, vue dans `GroupActionPanel` ; seuls quelques points d'entrée dans l'`AppModel` |
| **Grandes sélections lentes** | mesure T004 ; seuil de 100 ms ; limite **déclarée** |
| **VoiceOver, écrans à échelle non entière, vraies photos** | limites **déclarées**, non vérifiées |

## Matrice de tests (tout est temporaire)

| Risque | Test (fichier) | Preuve |
|---|---|---|
| Gestes, plages (deux sens, grille filtrée), ancre, principale, ⌘A, Échap, réconciliations | `SelectionRulesTests` | table de `data-model.md` ; 500 séquences à graine fixe contre un modèle de référence |
| Comptes et état mixte / uniforme | `GroupDecisionSummaryTests` | cas : vide d'état, tout identique, mixte, absente du dictionnaire |
| Atomicité, non-réécriture, absente, « Sans décision » seul, `previous`, équivalence, entrée normalisée | `GroupDecisionTests` | catalogue temporaire ; déclencheur SQL ; relevé de **toutes** les lignes avant / après ; empreinte du dossier |
| Ajout sans doublon, dates conservées, gardes, annulation totale, absente | `GroupMembershipTests` | idem ; collection supprimée / non manuelle / autre bibliothèque |
| Garde de ⌘A et de `P R X U` ; ⌘ seul ; saisie, feuille, modal, fenêtre inactive, répétition | `GroupShortcutTests` | mêmes cas que `DecisionShortcutTests` et `CompareShortcutTests` |
| Textes exacts, pluriels, singulier, suffixes | `GroupActionTextTests` | libellés de `contracts/selection-groupee.md` |
| Écriture directe de `selectedPhotoID` → `{id}` ; S1 à S6 dans le modèle ; vue changée vs actualisée | `SelectionModelTests` | vraie `LibraryWindow` hors écran (comme `ViewerModelTests`) |
| Gestes de souris sur la vraie grille ; double-clic ; `selectAll(_:)` ; flèches depuis la principale ; pastille et cadre | `SelectionGridTests` | `NSEvent` remis **à la vue** ; indices relus |
| Décisions groupées : cible fixée, aucune avance, option intacte, indépendance des non sélectionnées, photo disparue, erreur | `GroupActionModelTests` | compteurs d'écritures ; décisions de **toutes** les photos relues ; empreinte du dossier |
| « Annuler » : exact, un niveau, péremption par une autre décision ou la bibliothèque, ⌘Z via `undoManager` | `GroupUndoTests` | révision ; `UndoManager` du modèle |
| Ajout groupé via le modèle ; croix absentes ; barre grisée | `GroupCollectionModelTests` | membres relus ; dates intactes |
| Vue agrandie, comparaison, `C`, changement de vue, actualisation | `SelectionTransitionTests` | séquences de gestes |
| Panneau et bandeaux à la largeur minimale | `SelectionLayoutTests` | fenêtre hors écran ; **le rendu n'est pas vérifié** |
| Démonstration | `SelectionDemoFixturesTests` | refus (marqueur, non vide, lien symbolique, hors temporaire), une seule application de chaque étape |
| Vitesse à 20 000 photos | `SelectionMeasureTests` (sur demande) | **mesure**, jamais assertée |
| Comportement à 0 / 1 photo inchangé | `SelectionCharacterizationTests` + suites existantes | vert **sans changement d'assertion** |
| Catalogue inchangé | test de schéma existant | `v1` à `v7` identiques |

**Mutations (trois au plus, sur une copie jetable du dépôt, jamais sur le dossier de travail)** : **G01** la cible est relue **après** l'appel de `beforeGroupWrite` (la sélection actuelle remplace la cible fixée) ; **G02** `setDecisions` n'utilise pas une transaction commune (une erreur laisse un succès partiel) ; **G03** `afterViewChange` conserve les photos non affichées. Chacune est **détectée** par un test nommé avant d'être jugée utile ; somme SHA-256 de la copie avant et après ; le dossier de travail n'est jamais modifié.

## Ordre de réalisation

1. **Préparation** (T001 à T005) : fixtures, caractérisation **verte sur le code actuel**, vérifications (⌘A, `undoManager`), mesure, démonstration.
2. **Fondations** (T006 à T011) : règles pures, résumé, textes, catalogue, garde de ⌘A ; tout hors fenêtre.
3. **US1** (T012 à T018) : sélectionner, compter, revenir. **Essayable seule**, **sans écriture** (jalon).
4. **US2** (T019 à T022) : décisions groupées. **Bloc isolé « Annuler »** (T023 à T025).
5. **Point de coupe** : après l'US2 (+ bloc « Annuler »), la première livraison **utile** existe.
6. **US3** (T026 et T027) : ajout à une collection manuelle.
7. **US4** (T028) : transitions et régressions de bout en bout.
8. **Mutations, documents, passe complète, copie isolée** (T029 à T031).
9. **Point d'arrêt** (T032) : checklist à l'utilisateur ; clôture (T033) seulement après sa validation.

## Complexity Tracking

Aucune violation de la constitution. **Complexités acceptées et justifiées** : (1) **la principale reste `selectedPhotoID`** et l'ensemble vit à côté, plutôt qu'un modèle à ensemble seul : zéro changement pour les lecteurs de la 009 et de la 010 ; (2) **le calcul de la sélection ne vient pas d'`NSCollectionView`** : l'ancre et la principale de l'application doivent être déterministes et testables sans AppKit ; (3) **deux fonctions de catalogue** plutôt que des boucles côté interface : sans elles, pas de transaction commune ; (4) **« Annuler » à un niveau** par `UndoManager` : la protection la moins chère contre un geste groupé accidentel ; (5) **trois mutations** ciblées plutôt qu'une campagne.
