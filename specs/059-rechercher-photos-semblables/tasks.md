---

description: "Tâches d’implémentation de la recherche de photos semblables"
---

# Tasks: Rechercher des photos semblables

**Input**: documents de conception dans `/specs/059-rechercher-photos-semblables/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Tests**: obligatoires pour cette slice : vecteurs synthétiques, filtres, couples, péremption, concurrence, absence d’appel texte et absence d’écriture.

**Organization**: tâches groupées par histoire utilisateur. Chaque phase produit un incrément testable ; les tests de la phase sont écrits avant son implémentation et doivent échouer pour la raison attendue.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : exécutable en parallèle avec les autres tâches marquées `[P]` de la même étape lorsque les fichiers diffèrent.
- **[Story]** : histoire utilisateur de [spec.md](spec.md).
- Aucun commit avant la validation manuelle de la slice ; aucun push sans demande explicite.

## Phase 1: Setup et référence de départ

**Purpose**: établir une base verte et les aides de test sans changer le comportement.

- [X] T001 Exécuter `swift test --filter 'ContentRanking|ExactScan|ContentSearchController'` et consigner commandes, décompte et état initial dans `specs/059-rechercher-photos-semblables/verification.md`
- [X] T002 [P] Ajouter les fabriques de vecteurs unitaires, corpus temporaires et barrières asynchrones bornées dans `Tests/Support/SimilarPhotoTestSupport.swift`
- [X] T003 [P] Ajouter à `tests/README.md` la section slice 059, les suites ciblées prévues et la distinction tests synthétiques / essai graphique

---

## Phase 2: Fondations partagées

**Purpose**: rendre le classement existant paramétrable et poser les types sans brancher l’interface.

**⚠️ CRITICAL**: cette phase bloque toutes les histoires utilisateur.

- [X] T004 Ajouter les tests de caractérisation du défaut 200 et de la nouvelle limite injectée dans `Tests/CullingMediaTests/ContentRankingTests.swift`
- [X] T005 Rendre la coupe de `ContentRanking.rank` paramétrable avec le défaut existant de 200 et une constante distincte de 30 pour la 059 dans `Sources/CullingMedia/ContentRanking.swift` et `Sources/CullingCore/SemanticSearchTypes.swift`
- [X] T006 Créer les types de référence et de session dans `Sources/MediaHubCulling/SimilarPhotoSearchTypes.swift`, en citant et implémentant [data-model.md](data-model.md#similarphotoreference) `SimilarPhotoReference.entryIdentity`, `SimilarPhotoReference.analyzedAssetID`, `SimilarPhotoReference.libraryID`, `SimilarPhotoReference.displayFileName`, `SimilarPhotoReference.vectorSpaceID`, `SimilarPhotoReference.sourceBinding`, `SimilarPhotoReference.vector`, `SimilarPhotoReference.provenance`, puis [data-model.md](data-model.md#similarphotosearchsession) `SimilarPhotoSearchSession.reference`, `SimilarPhotoSearchSession.generation`, `SimilarPhotoSearchSession.sessionSort`, `SimilarPhotoSearchSession.state`, `SimilarPhotoSearchSession.workScope`
- [X] T007 Créer le squelette injectable de `SimilarPhotoSearchController` et toutes les transitions de [data-model.md](data-model.md#similarphotosearchstate) dans `Sources/MediaHubCulling/SimilarPhotoSearchController.swift`
- [X] T008 Créer l’orchestration vide et les types de snapshot dans `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`, en citant et implémentant [data-model.md](data-model.md#similarphotocandidatesnapshot) `SimilarPhotoCandidateSnapshot.libraryID`, `SimilarPhotoCandidateSnapshot.generation`, `SimilarPhotoCandidateSnapshot.entries`, `SimilarPhotoCandidateSnapshot.photosByID`, `SimilarPhotoCandidateSnapshot.pairs`, `SimilarPhotoCandidateSnapshot.serveContext`

**Checkpoint**: le classement accepte une limite 30 sans modifier la recherche texte ; les types compilent, mais aucune commande visible n’existe.

---

## Phase 3: User Story 1 — Partir d’une vignette et voir les prises proches (Priority: P1) 🎯 MVP

**Goal**: la vignette cliquée devient une référence fixe et la galerie montre jusqu’à 30 autres entrées dans l’ordre exact.

**Independent Test**: avec 35 vecteurs synthétiques connus et une sélection multiple, le menu d’une vignette choisit cette seule référence, l’exclut et publie les 30 premières candidates ; navigation et décisions ne changent pas la référence.

### Tests for User Story 1

- [X] T009 [P] [US1] Écrire les tests d’ordre exact, égalités stables, exclusion de la référence, moins de 30 et coupe à 30 dans `Tests/CullingMediaTests/SimilarPhotoRankingTests.swift`
- [X] T010 [P] [US1] Écrire les tests de référence fixe malgré sélection, navigation, décisions, notes, aperçu et comparaison dans `Tests/MediaHubCullingTests/SimilarPhotoSearchControllerTests.swift`
- [X] T011 [P] [US1] Écrire les tests AppKit du menu contextuel et de l’identité de cellule cliquée dans `Tests/MediaHubCullingTests/PhotoGridContextMenuTests.swift`

### Implementation for User Story 1

- [X] T012 [US1] Filtrer l’identité de référence avant `ContentRanking.rank`, passer la limite 30 et publier les rangs dans `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`, en citant [data-model.md](data-model.md#similarphotorankedentry) `SimilarPhotoRankedEntry.entryIdentity`, `SimilarPhotoRankedEntry.analyzedFileID`, `SimilarPhotoRankedEntry.rank`, `SimilarPhotoRankedEntry.provenance`, `SimilarPhotoRankedEntry.score` et [data-model.md](data-model.md#similarphotocoverage) `SimilarPhotoCoverage.entriesInView`, `SimilarPhotoCoverage.eligible`, `SimilarPhotoCoverage.shown`, `SimilarPhotoCoverage.ineligible`
- [X] T013 [US1] Résoudre la référence initiale par `servedEmbeddingRecord`, puis implémenter le démarrage, sa conservation immuable et la publication d’un résultat simple dans `Sources/MediaHubCulling/SimilarPhotoSearchController.swift` et `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T014 [US1] Ajouter « Rechercher des photos semblables » au menu contextuel de cellule et transmettre l’identité capturée sans lire la sélection dans `Sources/MediaHubCulling/PhotoGrid.swift`
- [X] T015 [US1] Relier le callback de `PhotoGrid` au modèle et appliquer l’ordre des résultats à la galerie dans `Sources/MediaHubCulling/LibraryWindow.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift`
- [X] T016 [US1] Préserver les actions existantes de galerie, la sélection publiée, l’aperçu et l’avance dans l’ensemble classé dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` et `Sources/MediaHubCulling/PhotoGrid.swift`
- [X] T017 [US1] Exécuter les suites US1 ciblées et consigner résultats et limites dans `specs/059-rechercher-photos-semblables/verification.md`

**Checkpoint**: US1 fonctionne avec un vecteur de référence servi et est démontrable sur données synthétiques.

---

## Phase 4: User Story 2 — Respecter vue et filtres sans cumuler les recherches (Priority: P1)

**Goal**: le corpus vient de toute la vue filtrée, jamais de la page texte ; la pastille retire seulement ce résultat.

**Independent Test**: depuis une recherche texte paginée et deux filtres, lancer la recherche par photo ; une candidate hors page texte apparaît, aucune entrée hors filtres ne revient, puis retirer la pastille conserve vue et filtres.

### Tests for User Story 2

- [X] T018 [P] [US2] Écrire les tests vue→filtres→entrées→classement, page texte ignorée, reranking par filtre et vecteur de référence inchangé dans `Tests/MediaHubCullingTests/SimilarPhotoSearchModelTests.swift`
- [X] T019 [P] [US2] Écrire les tests d’exclusion mutuelle texte/photo, retrait de pastille, « Tout effacer » et préférence de tri intacte dans `Tests/MediaHubCullingTests/SimilarPhotoSearchModeTests.swift`
- [X] T020 [P] [US2] Écrire les tests de présentation et d’accessibilité de « Semblables à : [nom] » dans `Tests/MediaHubCullingTests/SimilarPhotoSearchPresentationTests.swift`

### Implementation for User Story 2

- [X] T021 [US2] Introduire l’état agrégé de session de proximité et les transitions mutuellement exclusives décrites dans `contracts/session.md` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`
- [X] T022 [US2] Construire les candidates depuis le snapshot complet de vue et filtres, après retrait de la recherche texte, puis reclasser sur changement de filtre avec le même vecteur dans `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T023 [US2] Ajouter `FilterChip.similarPhoto`, son retrait isolé et « Tout effacer » dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`
- [X] T024 [US2] Afficher la pastille, compter la session dans le chrome et conserver le tri de bibliothèque dans `Sources/MediaHubCulling/FilterBar.swift`
- [X] T025 [US2] Auditer et généraliser les usages pertinents de `isContentSearchActive` pour tri, en-tête, grille et sauvegarde de collection dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, `Sources/MediaHubCulling/FilterBar.swift` et `Sources/MediaHubCulling/LibraryWindow.swift`
- [X] T026 [US2] Exécuter les suites US2 ciblées et consigner la restauration de vue/filtres dans `specs/059-rechercher-photos-semblables/verification.md`

**Checkpoint**: US2 remplace correctement la recherche texte et ne perd aucun autre filtre.

---

## Phase 5: User Story 3 — Expliquer index partiel ou référence indisponible (Priority: P1)

**Goal**: la couverture est honnête et une référence non analysée mène vers le parcours existant sans lancer d’analyse.

**Independent Test**: une référence sans vecteur produit le message et l’action d’ouverture avec zéro analyse ; 7 candidates analysées sur 20 donnent 7 rangs et le message partiel ; zéro candidate n’affiche pas une galerie vide silencieuse.

### Tests for User Story 3

- [X] T027 [P] [US3] Écrire les tests référence absente, zéro démarrage d’analyse, couverture partielle et zéro candidate dans `Tests/MediaHubCullingTests/SimilarPhotoSearchAvailabilityTests.swift`
- [X] T028 [P] [US3] Écrire les tests fr/en, absence de score et états exhaustifs dans `Tests/MediaHubCullingTests/SimilarPhotoSearchTextTests.swift`
- [X] T029 [P] [US3] Écrire les tests de disposition et accessibilité de la ligne d’état et de l’action « Ouvrir l’analyse » dans `Tests/MediaHubCullingTests/SimilarPhotoSearchLayoutTests.swift`

### Implementation for User Story 3

- [X] T030 [US3] Implémenter les codes structurés de couverture et de disponibilité sans texte visible dans les couches basses dans `Sources/MediaHubCulling/SimilarPhotoSearchTypes.swift`
- [X] T031 [US3] Créer le point d’accès `L10n`, formater les nombres via `AppLocale` et ajouter toutes les clés fr/en du contrat d’interface dans `Sources/MediaHubCulling/SimilarPhotoSearchText.swift` et `Sources/MediaHubCulling/Resources/Localizable.xcstrings`
- [X] T032 [US3] Afficher avec les nombres formatés par `AppLocale` le calcul, la couverture partielle, zéro candidate et la référence à analyser sans weak-match ni pagination dans `Sources/MediaHubCulling/SimilarPhotoSearchStatusLine.swift` et `Sources/MediaHubCulling/FilterBar.swift`
- [X] T033 [US3] Relier « Ouvrir l’analyse » au panneau Contenu existant sans appeler `startSemanticIndexing` dans `Sources/MediaHubCulling/LibraryWindow.swift` et `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T034 [US3] Exécuter les suites US3 ciblées et consigner les textes et l’absence d’analyse automatique dans `specs/059-rechercher-photos-semblables/verification.md`

**Checkpoint**: US3 explique tous les résultats partiels ou impossibles sans coût caché.

---

## Phase 6: User Story 4 — Servir uniquement le bon espace et le JPEG du couple (Priority: P1)

**Goal**: référence et candidates utilisent seulement des vecteurs servis de l’espace actif ; aucun encodeur texte n’est touché.

**Independent Test**: un index mixte actif/ancien/périmé et des couples groupés/séparés ne classe que les vecteurs servis ; le couple groupé compte une fois avec le JPEG et le compteur de l’encodeur texte reste à zéro.

### Tests for User Story 4

- [X] T035 [P] [US4] Écrire les tests espace actif, ancien espace, liaison périmée, vecteur invalide, bibliothèque masquée et photo indisponible dont la liaison reste valide dans `Tests/CullingMediaTests/SimilarPhotoRankingStalenessTests.swift`
- [X] T036 [P] [US4] Écrire les tests référence/candidate JPEG+DNG groupées et DNG séparé sans vecteur propre dans `Tests/CullingMediaTests/SimilarPhotoRankingCoupleTests.swift`
- [X] T037 [P] [US4] Écrire le test d’intégration avec doubles compteurs prouvant zéro préparation, chargement ou appel de l’encodeur/tokenizer texte dans `Tests/MediaHubCullingTests/SimilarPhotoSearchNoTextEncodingTests.swift`

### Implementation for User Story 4

- [X] T038 [US4] Étendre la résolution initiale de US1 aux anciens espaces et aux liaisons périmées, puis revalider espace et liaison avant publication dans `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T039 [US4] Réutiliser sans copie de score les règles `BrowsePublication` et `ContentRanking` des couples groupés/séparés dans `Sources/CullingMedia/ContentRanking.swift` et `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T040 [US4] Isoler le chemin image-only de toute dépendance à `SemanticTextEncoding` et conserver le corpus existant dans `Sources/MediaHubCulling/SimilarPhotoSearchController.swift` et `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T041 [US4] Exécuter les suites US4 ciblées et consigner l’espace, les couples et le compteur texte à zéro dans `specs/059-rechercher-photos-semblables/verification.md`

**Checkpoint**: US4 ferme les risques de mélange d’espace, de péremption et de transfert JPEG→DNG.

---

## Phase 7: User Story 5 — Interface réactive et résultats périmés ignorés (Priority: P2)

**Goal**: le classement ne bloque pas l’interface et aucune ancienne recherche ou bibliothèque ne peut publier.

**Independent Test**: deux classements contrôlés terminent dans l’ordre inverse, une pastille est retirée pendant un troisième et la bibliothèque change pendant un quatrième ; seule la génération courante du contexte courant peut publier.

### Tests for User Story 5

- [X] T042 [P] [US5] Étendre les tests de contrôleur avec vingt recherches rapides, fins inversées, retrait de pastille et erreurs anciennes dans `Tests/MediaHubCullingTests/SimilarPhotoSearchControllerTests.swift`
- [X] T043 [P] [US5] Écrire les tests de changement de bibliothèque et de disponibilité du fil principal pendant le balayage dans `Tests/MediaHubCullingTests/SimilarPhotoSearchConcurrencyTests.swift`

### Implementation for User Story 5

- [X] T044 [US5] Déplacer lecture du corpus et classement hors du fil principal avec annulation coopérative dans `Sources/MediaHubCulling/AppModel+SimilarPhotoSearch.swift`
- [X] T045 [US5] Implémenter génération monotone, `WorkScope`, garde de publication et ignorance des erreurs anciennes dans `Sources/MediaHubCulling/SimilarPhotoSearchController.swift`
- [X] T046 [US5] Invalider session, travail, pastille et résultat avant tout changement de bibliothèque dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`
- [X] T047 [US5] Exécuter les suites US5 ciblées et consigner concurrence et réactivité dans `specs/059-rechercher-photos-semblables/verification.md`

**Checkpoint**: toutes les histoires sont fonctionnelles ; aucun résultat périmé n’est publiable.

---

## Phase 8: Polish, non-régression et clôture

**Purpose**: vérifier les garanties transversales et préparer l’essai humain sans déclarer ce qui n’a pas été fait.

- [X] T048 [P] Ajouter le test d’invariance des photos, sidecars et lignes `src_*`, `cull_*`, `ai_*` dans `Tests/MediaHubCullingTests/SimilarPhotoSearchNoWriteTests.swift`
- [X] T049 [P] Étendre les garde-fous de catalogue fr/en, littéraux visibles et vocabulaire de proximité dans `Tests/MediaHubCullingTests/LocalizationCatalogTests.swift` et `Tests/Support/ForbiddenJudgementWords.swift`
- [X] T050 Exécuter tous les tests ciblés `swift test --filter SimilarPhoto`, `swift test --filter PhotoGridContextMenu` et `swift test --filter 'ContentRanking|ExactScan'`, puis consigner les résultats dans `specs/059-rechercher-photos-semblables/verification.md`
- [X] T051 Vérifier par test source que `Package.swift`, les déclarations de schéma et les migrations restent inchangés par la slice 059, puis consigner l’absence de nouvel index, dépendance ou migration dans `specs/059-rechercher-photos-semblables/verification.md`
- [X] T052 Exécuter une seule passe `./Scripts/test.sh full` puis `swift build`, répétée seulement après correction justifiée, et consigner journaux et décomptes dans `specs/059-rechercher-photos-semblables/verification.md`
- [X] T053 Faire relire les changements par `/speckit-analyze` et corriger uniquement les incohérences spec/plan/tasks dans `specs/059-rechercher-photos-semblables/`
- [ ] T054 Présenter à la personne le parcours court de `specs/059-rechercher-photos-semblables/quickstart.md` et attendre son essai ; ne pas le déclarer réalisé à sa place
- [ ] T055 Après retour humain, distinguer tests automatisés, essai graphique, utilité ressentie et limites non vérifiées dans `specs/059-rechercher-photos-semblables/verification.md`, puis mettre à jour `specs/README.md`, `docs/README.md` et `tests/README.md`
- [X] T056 Après validation manuelle explicite seulement, créer le commit local dédié à la slice 059 en excluant builds, caches, catalogues et données personnelles conformément à `.gitignore`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1**: démarre immédiatement.
- **Phase 2**: dépend de la référence initiale et bloque toutes les histoires.
- **US1 (Phase 3)**: dépend de la Phase 2 ; constitue le MVP.
- **US2 (Phase 4)**: dépend de la session et de la galerie US1.
- **US3 (Phase 5)**: dépend de la session US1 ; ses tests texte et layout peuvent démarrer en parallèle de US2.
- **US4 (Phase 6)**: dépend du pipeline US1 ; ses tests CullingMedia peuvent démarrer après la Phase 2.
- **US5 (Phase 7)**: dépend du contrôleur US1 ; ses tests de concurrence peuvent être écrits dès la Phase 2.
- **Phase 8**: dépend de toutes les histoires retenues ; T054–T056 sont séquentielles et soumises au retour humain.

### User Story Completion Order

```text
Fondations → US1 ─┬→ US2
                  ├→ US3
                  ├→ US4
                  └→ US5
US2 + US3 + US4 + US5 → Clôture
```

US2 à US5 ajoutent des garanties distinctes autour du MVP et peuvent avancer en parallèle après US1 si les conflits de fichiers `MediaHubCullingApp.swift` et `AppModel+SimilarPhotoSearch.swift` sont coordonnés.

### Within Each User Story

- Écrire et faire échouer les tests de la phase avant l’implémentation.
- Implémenter les types avant le service, puis l’orchestration avant l’interface.
- Exécuter les tests ciblés au checkpoint de chaque histoire.
- Ne pas affaiblir une assertion existante ; tout changement de règle doit être relié à la spécification.

## Parallel Opportunities

- T002 et T003.
- T009, T010 et T011 pour US1.
- T018, T019 et T020 pour US2.
- T027, T028 et T029 pour US3.
- T035, T036 et T037 pour US4.
- T042 et T043 pour US5.
- T048 et T049 pendant la préparation de clôture.
- Après US1, les tests de US2, US3, US4 et US5 peuvent être écrits en parallèle ; les implémentations qui touchent les mêmes fichiers restent séquentielles.

## Parallel Execution Examples

### User Story 1

```text
Task T009: tests de classement dans Tests/CullingMediaTests/SimilarPhotoRankingTests.swift
Task T010: tests de référence fixe dans Tests/MediaHubCullingTests/SimilarPhotoSearchControllerTests.swift
Task T011: tests de menu dans Tests/MediaHubCullingTests/PhotoGridContextMenuTests.swift
```

### User Story 2

```text
Task T018: tests de périmètre et filtres dans Tests/MediaHubCullingTests/SimilarPhotoSearchModelTests.swift
Task T019: tests de modes et restauration dans Tests/MediaHubCullingTests/SimilarPhotoSearchModeTests.swift
Task T020: tests de pastille dans Tests/MediaHubCullingTests/SimilarPhotoSearchPresentationTests.swift
```

### User Story 3

```text
Task T027: tests de disponibilité dans Tests/MediaHubCullingTests/SimilarPhotoSearchAvailabilityTests.swift
Task T028: tests de textes dans Tests/MediaHubCullingTests/SimilarPhotoSearchTextTests.swift
Task T029: tests de layout dans Tests/MediaHubCullingTests/SimilarPhotoSearchLayoutTests.swift
```

### User Story 4

```text
Task T035: tests de péremption dans Tests/CullingMediaTests/SimilarPhotoRankingStalenessTests.swift
Task T036: tests de couples dans Tests/CullingMediaTests/SimilarPhotoRankingCoupleTests.swift
Task T037: test zéro encodeur texte dans Tests/MediaHubCullingTests/SimilarPhotoSearchNoTextEncodingTests.swift
```

### User Story 5

```text
Task T042: tests de générations dans Tests/MediaHubCullingTests/SimilarPhotoSearchControllerTests.swift
Task T043: tests de concurrence dans Tests/MediaHubCullingTests/SimilarPhotoSearchConcurrencyTests.swift
```

## Implementation Strategy

### MVP First

1. Phase 1 : établir la base.
2. Phase 2 : classement paramétrable et types.
3. Phase 3 : US1, menu → référence fixe → 30 résultats.
4. Arrêter et valider US1 sur vecteurs synthétiques avant d’ajouter le chrome et les cas d’échec.

### Incremental Delivery

1. **US1** : parcours visible minimal.
2. **US2** : intégration honnête à la vue, aux filtres et à la recherche texte.
3. **US3** : explication des index partiels et référence absente.
4. **US4** : fermeture des garanties d’espace, de péremption et de couples.
5. **US5** : concurrence et changements rapides.
6. **Clôture** : invariance, localisation, mutations ciblées, full, build, essai humain.

## Notes

- Les chemins et symboles de `data-model.md` font autorité pour les champs contraints.
- La limite 30 ne modifie jamais `SearchCut.limit = 200` de la recherche texte.
- Aucun test par défaut ne charge un modèle réel.
- T054 est un point d’arrêt humain ; T055 et T056 ne sont pas exécutées avant son retour explicite.
