---

description: "Tâches d’implémentation de la slice 061"
---

# Tasks: Extraire la session de rapprochement

**Input**: documents de conception dans `/specs/061-extraire-session-rapprochement/`

**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`, `quickstart.md`

**Tests**: obligatoires pour cette refactorisation comportementalement neutre. Conserver les assertions métier existantes et ajouter uniquement la caractérisation de changement de bibliothèque réellement manquante.

**Organization**: tâches groupées par scénario utilisateur ; chaque phase garde l’application compilable et utilisable.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : exécutable en parallèle avec une autre tâche marquée `[P]` de la même phase, sur des fichiers distincts et sans dépendance inachevée.
- **[Story]** : scénario utilisateur couvert.

## Phase 1: Setup — état de référence

**Purpose**: consigner l’état avant extraction sans modifier les sources applicatives.

- [X] T001 Exécuter `swift test --filter 'RelocationModelTests|RelocationProposalModelTests|RelocationLimitsModelTests'`, puis consigner commandes, résultats et environnement temporaire dans `specs/061-extraire-session-rapprochement/verification.md`

**Checkpoint**: les suites modèle de référence sont consignées avant tout déplacement de code.

---

## Phase 2: Foundational — propriétaire et caractérisation bloquante

**Purpose**: établir le test de risque manquant et la frontière minimale sur laquelle toutes les stories s’appuient.

**⚠️ CRITICAL**: aucune extraction de story ne commence avant ce checkpoint.

- [X] T002 Ajouter dans `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift` une caractérisation avec deux bibliothèques temporaires qui ouvre une proposition et un brouillon dans la première, change réellement de bibliothèque, puis vérifie feuille fermée, brouillon/recherche abandonnés, aucune écriture et aucun état de la première dans la seconde
- [X] T003 Créer dans `Sources/MediaHubCulling/RelocationModel.swift` le type interne `@MainActor` observable, injecté avec le `Catalog`, ses effets applicatifs concrets à captures faibles et son contexte initial inactif ; appliquer les contraintes canoniques de `data-model.md` pour `RelocationSessionContext.libraryID`, `RelocationSessionContext.generation` et `RelocationSessionContext.canMutate`
- [X] T004 Instancier le sous-modèle après ouverture réussie du catalogue dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, prévoir l’absence cohérente de sous-modèle lorsque l’ouverture échoue, et conserver temporairement les chemins existants afin que l’application compile avant le transfert d’état
- [X] T005 Exécuter `swift build` et le test ajouté de `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift`, puis consigner ce checkpoint dans `specs/061-extraire-session-rapprochement/verification.md`

**Checkpoint**: frontière créée, risque de changement de bibliothèque caractérisé, application compilable.

---

## Phase 3: User Story 1 — Retrouver le même parcours de rapprochement (Priority: P1) 🎯 MVP

**Goal**: transférer la session et toutes ses opérations sans changer pagination, recherche, propositions, confirmations, refus ou undo prudent.

**Independent Test**: sur catalogue et dossier synthétiques temporaires, produire historique, mises à part et propositions au-delà d’une page ; parcourir, rechercher, confirmer, refuser et défaire avec les mêmes résultats, totaux, textes et octets de fichiers.

### Tests for User Story 1

- [X] T006 [US1] Préparer dans `Tests/MediaHubCullingTests/RelocationModelTests.swift`, `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift` et `Tests/MediaHubCullingTests/RelocationLimitsModelTests.swift` l’accès au futur `RelocationModel` sans retirer ni assouplir aucune assertion sur catalogue, fichiers, textes, pagination ou géométrie

### Implementation for User Story 1

- [X] T007 [US1] Déplacer `RelocationDraft`, `RelocationSearch` et `RelocationPageSizes` de `Sources/MediaHubCulling/RelocationProposalViews.swift` vers `Sources/MediaHubCulling/RelocationModel.swift`, en conservant exactement les champs et transitions canoniques `data-model.md` de `RelocationDraft.preview`, `RelocationDraft.choice`, `RelocationDraft.ratingChoice`, `RelocationDraft.refusal` et `RelocationSearch.departureID/query/results/total/limit/departurePath`
- [X] T008 [US1] Transférer de `Sources/MediaHubCulling/MediaHubCullingApp.swift` vers `Sources/MediaHubCulling/RelocationModel.swift` l’avis, l’aperçu, la présentation de feuille, les propositions, totaux, identifiants proposés, brouillon, recherche, pages, limites par candidat, tâche et subscription listés sous `data-model.md` → `RelocationModel.État possédé`
- [X] T009 [US1] Transférer dans `Sources/MediaHubCulling/RelocationModel.swift` les opérations d’ouverture/fermeture, pagination, calcul de propositions, recherche, aperçu de rattachement, choix, confirmation, refus et undo en conservant les mêmes appels `Catalog`, gardes, erreurs et textes
- [X] T010 [US1] Relier dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` le bilan de découverte, l’adoption explicite du volume, le bypass unique du dossier suspect et le retour du focus aux effets fermés de `RelocationModel`, conformément à `specs/061-extraire-session-rapprochement/contracts/facade-app.md`
- [X] T011 [US1] Adapter les trois suites modèle dans `Tests/MediaHubCullingTests/RelocationModelTests.swift`, `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift` et `Tests/MediaHubCullingTests/RelocationLimitsModelTests.swift` pour lire l’état propre via le sous-modèle tout en conservant 100 % des assertions métier
- [X] T012 [US1] Exécuter `swift test --filter 'RelocationModelTests|RelocationProposalModelTests|RelocationLimitsModelTests'` et `swift test --filter 'RelocationCatalogTests|RelocationProposalRulesTests|RelocationLimitsCatalogTests'`, puis consigner le checkpoint US1 dans `specs/061-extraire-session-rapprochement/verification.md`

**Checkpoint**: le parcours complet est possédé par le sous-modèle et reste indépendamment testable ; les vues peuvent encore passer par des relais transitoires jusqu’à US3.

---

## Phase 4: User Story 2 — Quitter un contexte sans résultat périmé (Priority: P1)

**Goal**: garantir que fermeture, relance, changement de bibliothèque et arrêt annulent ou invalident tout travail de l’ancien contexte.

**Independent Test**: maintenir un calcul de propositions de la première bibliothèque, sélectionner la seconde avant sa fin, libérer le calcul puis vérifier zéro publication, brouillon, avis ou écriture tardifs.

### Tests for User Story 2

- [X] T013 [US2] Rendre déterministe dans `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift` la caractérisation de T002 avec un calcul de page de propositions contrôlé, et ajouter dans `Sources/MediaHubCulling/RelocationModel.swift` uniquement le point d’injection interne de test nécessaire, sans protocole public ni abstraction générique

### Implementation for User Story 2

- [X] T014 [US2] Implémenter dans `Sources/MediaHubCulling/RelocationModel.swift` l’activation, la désactivation, l’arrêt et les gardes de publication sur la paire canonique `data-model.md` `RelocationSessionContext.libraryID` + `RelocationSessionContext.generation`, avec renouvellement même lors d’une relance de la même bibliothèque
- [X] T015 [US2] Appeler la désactivation avant remplacement ou vidage de bibliothèque, l’activation après installation du nouveau contexte et l’arrêt depuis `shutDown()` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, sans laisser de tâche ou subscription de rapprochement dans `AppModel`
- [X] T016 [US2] Synchroniser la disponibilité des gestes avec `RelocationSessionContext.canMutate` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` et `Sources/MediaHubCulling/RelocationModel.swift`, en la relisant au moment de confirmer, refuser, adopter un volume ou retirer quand même
- [X] T017 [US2] Exécuter les tests de changement de bibliothèque, fermeture, lecture en cours, choix périmé et arrêt dans `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift` et `Tests/MediaHubCullingTests/RelocationModelTests.swift`, puis consigner l’absence de publication et d’écriture tardives dans `specs/061-extraire-session-rapprochement/verification.md`

**Checkpoint**: les résultats périmés sont déterministement ignorés et toutes les ressources suivent le cycle de vie du sous-modèle.

---

## Phase 5: User Story 3 — Limiter l’observation au rapprochement (Priority: P2)

**Goal**: faire observer directement le sous-modèle par toutes les vues de rapprochement et retirer les relais résiduels d’`AppModel`.

**Independent Test**: monter `LibraryWindow`, ouvrir et fermer la feuille, parcourir ses panneaux, puis vérifier structurellement qu’aucune vue de rapprochement n’observe `AppModel` et qu’`AppModel` ne possède plus l’état de session.

### Implementation for User Story 3

- [X] T018 [P] [US3] Remplacer l’observation d’`AppModel` par `RelocationModel` pour `RelocationBanner`, `RelocationSidebarRow` et `RelocationSheet`, et rediriger toutes leurs lectures/actions dans `Sources/MediaHubCulling/RelocationSheet.swift`
- [X] T019 [P] [US3] Remplacer l’observation d’`AppModel` par `RelocationModel` pour `RelocationProposalBanner`, `RelocationProposalGroupView`, `RelocationAttachPanel` et `RelocationSearchPanel`, et rediriger toutes leurs lectures/actions dans `Sources/MediaHubCulling/RelocationProposalViews.swift`
- [X] T020 [US3] Présenter la feuille et injecter le sous-modèle dans les bannières et la barre latérale depuis `Sources/MediaHubCulling/LibraryWindow.swift`, sans miroir de `isRelocationSheetPresented` dans `AppModel`, conformément à `specs/061-extraire-session-rapprochement/contracts/observation-vues.md`
- [X] T021 [US3] Supprimer dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` tous les relais transitoires, propriétés, pages, limites, tâches, subscriptions et méthodes de session transférés, sans élargir les accès `private` restants et sans ajouter d’API publique
- [X] T022 [US3] Adapter si nécessaire le montage de fenêtre sans changer ses assertions dans `Tests/MediaHubCullingTests/RelocationModelTests.swift` et `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift`, puis vérifier la même taille minimale, la même feuille et le même retour du focus
- [X] T023 [US3] Vérifier avec une recherche ciblée dans `Sources/MediaHubCulling/RelocationSheet.swift`, `Sources/MediaHubCulling/RelocationProposalViews.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift` qu’il reste zéro `@ObservedObject` de type `AppModel` dans les vues de rapprochement et zéro état/tâche/page/subscription de rapprochement possédé par `AppModel`, puis consigner le résultat dans `specs/061-extraire-session-rapprochement/verification.md`

**Checkpoint**: frontière d’observation et propriété réelle conformes aux critères d’acceptation.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: vérifications globales, parcours manuel et clôture constitutionnelle.

- [X] T024 [P] Exécuter `swift test --filter 'RelocationDiscoveryTests|RelocationProposalDiscoveryTests'` pour préserver annulation, résultats périmés et absence de modification des dossiers dans `Tests/CullingMediaTests/RelocationDiscoveryTests.swift` et `Tests/CullingMediaTests/RelocationProposalDiscoveryTests.swift`, puis consigner les résultats dans `specs/061-extraire-session-rapprochement/verification.md`
- [X] T025 [P] Vérifier l’absence de nouveau texte visible dans `Sources/MediaHubCulling/RelocationModel.swift`, `Sources/MediaHubCulling/RelocationSheet.swift` et `Sources/MediaHubCulling/RelocationProposalViews.swift`, exécuter `swift test --filter 'LocalizationLiteralCeilingTests|LocalizationCatalogTests|PhaseTwoLocalizationTests'`, puis consigner le résultat dans `specs/061-extraire-session-rapprochement/verification.md`
- [X] T026 Exécuter les contrôles automatisés ciblés et l’invariance de dossier décrits dans `specs/061-extraire-session-rapprochement/quickstart.md`, avec catalogues et données synthétiques temporaires seulement, puis compléter `specs/061-extraire-session-rapprochement/verification.md`
- [X] T027 Préparer le dossier temporaire de démonstration de la slice 008 et faire réaliser par l’utilisateur le parcours manuel de `specs/061-extraire-session-rapprochement/quickstart.md` ; consigner séparément les gestes rapportés, résultats et limites dans `specs/061-extraire-session-rapprochement/verification.md`
- [X] T028 Après les tests ciblés et toute correction, exécuter une seule clôture `swift build` puis `./Scripts/test.sh full`, la répéter uniquement après échec ou modification, et consigner décomptes, sauts et limites dans `specs/061-extraire-session-rapprochement/verification.md`
- [X] T029 Mettre à jour sans déclarer la slice close avant validation utilisateur `docs/README.md`, `specs/README.md` et `Tests/README.md` avec l’état implémenté, les suites exécutées et les réserves de `specs/061-extraire-session-rapprochement/verification.md`
- [X] T030 Après validation manuelle explicite de l’utilisateur, marquer la slice close dans `specs/061-extraire-session-rapprochement/spec.md`, `specs/061-extraire-session-rapprochement/verification.md`, `docs/README.md` et `specs/README.md`, puis créer le commit local dédié en excluant builds, caches, catalogues et données temporaires

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1** : immédiate.
- **Phase 2** : dépend de T001 et bloque toutes les stories.
- **US1 / Phase 3** : dépend de la fondation ; livre le parcours complet sur le nouveau propriétaire.
- **US2 / Phase 4** : dépend de US1 afin d’appliquer la génération à la tâche et à la subscription déjà transférées.
- **US3 / Phase 5** : dépend de US1 et US2 afin que les vues basculent directement vers un sous-modèle complet et sûr.
- **Phase 6** : dépend des trois stories ; T030 dépend en plus du retour manuel explicite de l’utilisateur.

### User Story Dependencies

- **US1 (P1)** : première story exécutable après la fondation ; aucune dépendance fonctionnelle sur US2/US3.
- **US2 (P1)** : s’appuie sur le propriétaire introduit par US1 mais se teste indépendamment par changement de contexte.
- **US3 (P2)** : s’appuie sur l’API interne stabilisée par US1 et le cycle de vie garanti par US2.

### Within Each User Story

- Les caractérisations précèdent le déplacement concerné.
- Le propriétaire et ses valeurs précèdent les opérations.
- Les opérations précèdent le branchement des vues.
- Chaque checkpoint doit compiler et garder l’application utilisable.
- Une assertion métier ne change que de chemin d’accès, jamais de sens.

### Parallel Opportunities

- T018 et T019 peuvent être exécutées en parallèle après US2 : fichiers de vues distincts.
- T024 et T025 peuvent être exécutées en parallèle après US3 : suites et contrôles distincts.
- Les autres tâches touchent le même propriétaire ou `AppModel` et restent séquentielles pour éviter deux sources de vérité.

---

## Parallel Example: User Story 3

```text
Task T018: adapter RelocationSheet.swift au sous-modèle
Task T019: adapter RelocationProposalViews.swift au sous-modèle
```

## Parallel Example: Clôture ciblée

```text
Task T024: suites de découverte et protections de dossiers
Task T025: frontière de localisation et absence de nouveau texte
```

---

## Implementation Strategy

### MVP First — User Story 1

1. Consigner la référence avec T001.
2. Terminer la fondation T002–T005.
3. Implémenter T006–T012.
4. Arrêter et valider le parcours complet sur le nouveau propriétaire.

Ce MVP prouve la conservation du comportement, mais la slice n’atteint ses critères architecturaux finaux qu’après US2 et US3.

### Incremental Delivery

1. Fondation : caractérisation et sous-modèle injectable.
2. US1 : état et parcours transférés, tests métier verts.
3. US2 : cycle de vie et résultats périmés garantis.
4. US3 : vues directement branchées, résidus retirés d’`AppModel`.
5. Clôture : tests ciblés, essai manuel, passe complète, documentation, puis validation et commit.

### Format Validation

Les 30 tâches suivent le format obligatoire : case `- [ ]`, identifiant séquentiel `T001`–`T030`, marqueur `[P]` uniquement pour les tâches réellement parallélisables, label `[USn]` sur toutes les tâches de story et chemin de fichier explicite dans chaque description.
