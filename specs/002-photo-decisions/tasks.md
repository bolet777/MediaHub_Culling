---
description: "Task list for the photo decisions slice"
---

# Tasks: Décisions sur les photos

**Input**: Design documents from `/specs/002-photo-decisions/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/decisions-photo.md, quickstart.md

**Tests**: Demandés par la spec : transitions entre états, persistance, indépendance des photos, correspondance entre sélection, aperçu et décision, garde des raccourcis. Les tests XCTest précèdent le code qu'ils couvrent et doivent échouer avant l'implémentation. Ils n'utilisent que des dossiers et catalogues temporaires et n'émettent aucune touche système. L'essai de la fenêtre reste `quickstart.md`, fait par l'utilisateur.

**Organization**: Tâches groupées par user story. Pas de branche Git, pas d'intégration continue, pas de commit sans demande explicite.

**Statut** (2026-12-01) : **clôturée**, limites ouvertes conservées. Les quatre user stories sont codées et testées sur données temporaires (T001 à T036 faites). `swift test` : 143 tests, 0 échec (distincts des essais manuels). T030 et T031 faites : cinq contrôles de l'US1, puis cinq contrôles de la checklist finale, **validés par l'utilisateur le 2026-12-01** (`verification.md`, section 3). Restent ouverts, non traités : rendu réel de la bannière d'erreur et VoiceOver (essai G non fait), identité durable, limites héritées de la slice 001.

**Décisions de revue validées le 2026-12-01** : raccourcis `P` Conserver, `R` À revoir, `X` Rejeter, `U` Sans décision ; passage à la suivante par une case visible, désactivée par défaut (US4, pas encore faite) ; croix pour Rejeter, sans aucune action sur les fichiers ; colonnes `lib_id` et `rel_path` conservées comme contexte de récupération (rôle dans `data-model.md`). Découverte inchangée : une décision reste enregistrée quand sa photo disparaît, sans réattribution automatique ; le chantier d'identité durable est suivi dans `specs/README.md`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier
- Les champs de `data-model.md` sont cités sous la forme `Decision.champ`

## Phase 1: Setup

**Purpose**: Base de départ et outillage de test

- [X] T001 [P] Ajouter à `Tests/Support/TestCatalog.swift` un utilitaire qui insère N photos découvertes dans une bibliothèque de test (identifiants et chemins connus), sans toucher à un dossier de photos réel
- [X] T002 Lancer `swift test` à la racine du dépôt (`Package.swift`) avant tout changement et noter que les 63 tests de la slice 001 passent (base de comparaison pour T027)

---

## Phase 2: Foundational

**Purpose**: La donnée « décision » dans le catalogue, commune à toutes les stories

**⚠️ CRITICAL**: Aucune user story ne commence avant cette phase

### Tests

- [X] T003 [P] Tester dans `Tests/CullingCoreTests/DecisionTests.swift` : les seize combinaisons action et état de `data-model.md` (douze changements, quatre inchangés, `Decision.updatedAt` intact pour un inchangé) ; jamais deux lignes pour une photo (`Decision.photoId`) ; « Sans décision » supprime la ligne ; valeur hors énumération refusée (`Decision.value`) ; écriture pour une photo inexistante sans effet ; fermeture et réouverture du catalogue qui retrouvent les décisions sur les mêmes photos ; un `upsertPhotos` même chemin avec taille et date changées qui garde l'identifiant et la décision ; un `removePhotos` d'une autre photo qui ne modifie aucune ligne ; un second ajout du même dossier qui conserve les décisions ; dix changements successifs sur une photo ; une photo `unreadable` ou `unavailable` qui reçoit une décision comme une autre ; décider d'une photo parmi trente qui ne change aucune des vingt-neuf autres ; même nom de fichier dans deux sous-dossiers et dans deux bibliothèques ; un identifiant supprimé jamais réattribué, donc une décision orpheline qui ne s'attache à aucune autre photo et n'est pas lue (`Decision.photoId`) ; empreinte nom, taille et date du dossier de photos identique après une série de décisions
- [X] T004 [P] Mettre à jour `Tests/CullingCoreTests/RelaunchTests.swift` pour que la liste des tables attendues soit `src_root`, `src_asset` et `cull_decision`

### Implementation

- [X] T005 [P] Définir la valeur d'une décision dans `Sources/CullingCore/Decision.swift` : `PhotoDecision` avec les codes `keep`, `maybe`, `reject` de `Decision.value` dans `data-model.md`
- [X] T006 Ajouter la migration `cull_decision` dans `Sources/CullingCore/Catalog.swift`, en appliquant les contraintes de `data-model.md` pour `Decision.photoId` (clé primaire, sans clé étrangère), `Decision.value`, `Decision.updatedAt`, `Decision.libraryId` et `Decision.relativePath`. Aucune autre table, aucune modification de `src_root` ni de `src_asset`
- [X] T007 Ajouter à `Sources/CullingCore/Catalog.swift` la lecture et l'écriture : lire la décision d'une photo, lire celles d'une bibliothèque par jointure avec `src_asset` (les orphelines ne sont pas lues), écrire ou supprimer en une transaction qui vérifie que la photo existe, copie `Decision.libraryId` et `Decision.relativePath` depuis la photo, met à jour `Decision.updatedAt` seulement quand l'état change
- [X] T008 Ajouter à `Sources/CullingCore/Catalog.swift` l'observation des décisions de la bibliothèque affichée, sur le modèle de `observePhotos`

**Checkpoint**: T003 et T004 passent, les 63 tests de la slice 001 passent toujours, et la découverte n'a pas changé

---

## Phase 3: User Story 1 - Décider d'une photo (Priority: P1) 🎯 MVP

**Goal**: Attribuer, changer, retirer une décision sur la photo sélectionnée, avec boutons et raccourcis sûrs, et la lire dans l'aperçu

**Independent Test**: Sur un dossier temporaire d'une trentaine de photos, attribuer les trois décisions puis « Sans décision », aux boutons puis aux raccourcis. L'aperçu montre la décision de la photo sélectionnée, une seule.

### Tests for User Story 1

- [X] T009 [P] [US1] Tester dans `Tests/MediaHubCullingTests/DecisionShortcutTests.swift` : `P`, `R`, `X`, `U` en minuscule et en majuscule donnent l'action attendue ; rien avec ⌘, ⌃ ou ⌥ ; rien pour une répétition ; rien sans sélection ; rien avec une feuille attachée à la fenêtre ; rien quand la fenêtre n'est pas la fenêtre principale active ; avec un champ de saisie de substitution comme premier répondeur dans une fenêtre hors écran, une frappe saisit le texte et ne change aucune décision ; les flèches gardent leur comportement de la slice 001
- [X] T010 [P] [US1] Tester dans `Tests/MediaHubCullingTests/DecisionSelectionTests.swift`, sur le modèle réel et un catalogue temporaire : « Sans décision » (aucune valeur) est distinct de « À revoir » ; la décision lue pour la photo sélectionnée est celle de cette photo après vingt sélections aux flèches avec décisions intercalées ; deux décisions enchaînées avec une sélection entre elles s'appliquent chacune à la bonne photo ; une décision sans sélection ne fait rien ; le jeton de focus de la grille change après chaque action de décision ; un échec d'écriture produit un message et laisse l'état du catalogue affiché

### Implementation for User Story 1

- [X] T011 [P] [US1] Implémenter dans `Sources/MediaHubCulling/DecisionShortcut.swift` la correspondance entre le caractère de la touche et l'action (`P` Conserver, `R` À revoir, `X` Rejeter, `U` Sans décision) et la garde du contrat : modificateurs, répétition, feuille, fenêtre principale active, panneau modal
- [X] T012 [US1] Ajouter à `AppModel` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` les décisions de la bibliothèque affichée, la décision de la photo sélectionnée et une action de décision qui capture l'identifiant de la photo sélectionnée à l'appel, écrit par le catalogue, signale un échec dans `notice`, ne change pas la sélection et demande le focus de la grille (`requestGridFocus`) après chaque action, que la source soit un bouton ou une touche
- [X] T013 [US1] Faire livrer par `GridCollectionView.keyDown` les touches de décision à un rappel, avec la garde de T011, et relier ce rappel à `AppModel` par `PhotoGridView` et `PhotoGrid` dans `Sources/MediaHubCulling/PhotoGrid.swift`, sans changer le traitement des flèches
- [X] T014 [P] [US1] Construire le bloc « Votre décision » dans `Sources/MediaHubCulling/DecisionPanel.swift` selon `contracts/decisions-photo.md` : état courant en toutes lettres, quatre boutons avec raccourci affiché, bouton actif en évidence, « Sans décision » actif seulement si la photo est décidée, inactif sans sélection, libellés d'accessibilité, aucun symbole de corbeille, les boutons appellent l'action du modèle, qui rend le focus à la grille
- [X] T015 [US1] Intégrer le bloc dans `Sources/MediaHubCulling/PhotoPreview.swift`, sous le nom de fichier, et corriger le commentaire d'en-tête qui interdit toute décision dans l'aperçu
- [X] T016 [US1] Afficher le rappel des raccourcis (flèches, `P`, `R`, `X`, `U`) en bas de la fenêtre dans `Sources/MediaHubCulling/LibraryWindow.swift`, sans filtre, compteur ni étoile

**Checkpoint**: US1 est essayable seule : on décide, on change, on retire, et l'aperçu dit la vérité. Arrêter et essayer `quickstart.md` sections 1 à 3 avant de continuer.

### Ajouts demandés à la revue (2026-12-01)

- [X] T032 [P] Tester dans `Tests/CullingMediaTests/DecisionDiscoveryTests.swift`, avec la vraie découverte de la slice 001 sur dossier et catalogue temporaires : une décision survit à une redécouverte ; un fichier modifié sur place garde sa décision ; une photo décidée qui disparaît garde sa ligne de décision (valeur et contexte intacts) sans être lue, et un nouveau fichier créé à son chemin n'en hérite jamais, même après plusieurs relectures ; renommer ou déplacer un fichier donne une nouvelle photo sans décision et laisse l'ancienne décision inerte ; aucune écriture dans le dossier de photos. Compléter `Tests/CullingCoreTests/DecisionTests.swift` : cohérence de `lib_id` et `rel_path` avec la photo à chaque écriture, et aucune lecture de ces colonnes pour rattacher une décision
- [X] T033 [P] Documenter le rôle de `lib_id` et `rel_path` (contexte de récupération, cohérence avec la photo référencée, pas une identité durable, aucun rapprochement automatique), la limite des renommages, déplacements et fichiers remplacés sur place, et inscrire le chantier d'identité durable dans `specs/README.md`, « Suivi des chantiers » (`data-model.md`, `research.md`, `spec.md`, `analysis.md`)

---

## Phase 4: User Story 2 - Retrouver la décision après un relancement (Priority: P2)

**Goal**: Les décisions survivent à la fermeture, à la découverte et au changement de bibliothèque

**Independent Test**: Trois décisions et une photo ramenée à « Sans décision », fermeture, relance : mêmes photos, mêmes décisions.

### Tests for User Story 2

- [X] T017 [US2] Ajouter à `Tests/MediaHubCullingTests/DecisionSelectionTests.swift` : un nouveau `AppModel` sur le même catalogue temporaire retrouve les décisions ; une découverte complète après relance ne change aucune décision ; passer d'une bibliothèque à l'autre n'expose que les décisions de la grille affichée ; les décisions d'une bibliothèque absente restent lisibles sur ses photos indisponibles

### Implementation for User Story 2

- [X] T018 [US2] **(code livré avec T012, couvert par les tests de T017)** Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, souscrire aux décisions à chaque `select(libraryID:restart:)` (y compris `retry`), annuler la souscription au changement ou à la fermeture, et ne filtrer les décisions sur aucun état de bibliothèque

**Checkpoint**: US1 et US2 fonctionnent ensemble. Tests automatisés verts ; essai manuel de `quickstart.md` sections 4 et 6 à faire par l'utilisateur.

---

## Phase 5: User Story 3 - Repérer les décisions dans la grille (Priority: P3)

**Goal**: Chaque vignette décidée porte une pastille discrète, sans recharger les autres

**Independent Test**: Photos portant chacune des trois décisions et d'autres sans décision : chaque vignette montre sa pastille, aucune n'en montre pour « Sans décision ».

### Tests for User Story 3

- [X] T019 [P] [US3] Tester dans `Tests/MediaHubCullingTests/DecisionGridTests.swift`, dans une fenêtre hors écran : une cellule affichée porte l'indicateur de la décision de sa photo ; « Sans décision » n'en porte aucun ; changer une décision ne recharge que la cellule concernée ; l'indicateur de la cellule sélectionnée et la décision lue par le modèle sont les mêmes

### Implementation for User Story 3

- [X] T020 [P] [US3] Définir dans `Sources/MediaHubCulling/Theme.swift` les teintes des pastilles et leurs symboles (coche, horloge, croix), distincts sans la couleur
- [X] T021 [US3] Dans `Sources/MediaHubCulling/PhotoGrid.swift`, passer les décisions à la grille, ajouter la pastille et son libellé d'accessibilité à `TileView` et `PhotoItem.configure`, et ne recharger que les cellules dont la décision a changé ; relier `Sources/MediaHubCulling/LibraryWindow.swift` pour fournir `AppModel.decisions` à la grille

**Checkpoint**: US1, US2 et US3 fonctionnent ensemble. Tests automatisés verts ; essai manuel de `quickstart.md` sections 1 à 4 à faire par l'utilisateur.

---

## Phase 6: User Story 4 - Passer à la photo suivante, sur demande (Priority: P4)

**Goal**: Une case explicite, désactivée par défaut, fait avancer après une décision

**Independent Test**: Case décochée : la sélection reste. Case cochée : la photo suivante est sélectionnée une fois par décision, jamais après « Sans décision », et la dernière photo reste sélectionnée.

### Tests for User Story 4

- [X] T022 [US4] Ajouter à `Tests/MediaHubCullingTests/DecisionSelectionTests.swift`, avec une suite `UserDefaults` temporaire supprimée à la fin : désactivé par défaut ; activé, avance une fois après chaque décision, jamais après « Sans décision », reste sur la dernière photo ; la préférence est relue par un nouveau modèle

### Implementation for User Story 4

- [X] T023 [US4] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, ajouter la préférence « passer à la suivante » (suite de préférences injectable, désactivée par défaut) et appliquer l'avance après l'écriture d'une décision, dans l'ordre de la grille
- [X] T024 [US4] Ajouter la case « Passer à la photo suivante après une décision » dans `Sources/MediaHubCulling/DecisionPanel.swift`, liée à la préférence, et rendre le focus à la grille après son clic
- [X] T025 [US4] Dans `Sources/MediaHubCulling/PhotoGrid.swift`, faire défiler jusqu'à la photo que le modèle vient de sélectionner (avance automatique) sans republier la sélection

**Checkpoint**: Les quatre stories fonctionnent. Tests automatisés verts ; essai manuel de `quickstart.md` section 5 à faire par l'utilisateur. Cette phase peut être retirée sans toucher aux précédentes.

---

## Phase 7: Polish

**Purpose**: Documentation, vérification et clôture honnête

- [X] T026 [P] Mettre à jour `Tests/README.md` : les nouveaux fichiers de test, ce qu'ils vérifient, et ce qu'ils ne couvrent pas (vrais événements clavier, rendu, panneau système, relancement complet)
- [X] T027 Lancer `swift test` en entier à la racine du dépôt (`Package.swift`), comparer avec la base de T002 (63 tests de la slice 001 toujours verts, nouveaux tests verts), vérifier qu'aucun test n'ouvre de bibliothèque réelle
- [X] T028 [P] Vérifier dans `Sources/` et `Package.swift` : aucune dépendance ajoutée, aucun appel de suppression, déplacement, renommage ou écriture de fichier dans le code de décision, aucune écriture dans un dossier de photos, et `Sources/CullingMedia/`, `upsertPhotos` et `removePhotos` inchangés (`git diff`)
- [X] T029 Créer `specs/002-photo-decisions/verification.md` : critères observés, preuve et limite, tests automatisés distincts des essais de l'utilisateur, limites de la slice 001 et limite d'identité de `research.md` section 4 conservées comme **non vérifiées**
- [X] T030 Faire exécuter `quickstart.md` par l'utilisateur, avec son clavier et sa souris, puis consigner ses résultats dans `verification.md` comme siens. **Fait le 2026-12-01** : cinq contrôles de l'US1, puis les cinq contrôles de la checklist finale (pastilles, avance, défilement, persistance, fichiers inchangés), tous déclarés réussis par l'utilisateur (`verification.md`, section 3). Détails du dossier et de la méthode non communiqués, non inventés. L'essai G (message d'erreur) n'a pas été fait. L'agent n'a émis aucune touche système
- [X] T031 Mettre à jour `specs/README.md` et `README.md` avec le statut de la slice, une fois T029 et T030 faits. **Fait le 2026-12-01** : slice 002 clôturée, limites ouvertes conservées (`specs/README.md`, `README.md`, `docs/README.md`, `spec.md`, `quickstart.md`, `analysis.md`)

### Ajouts demandés avant l'essai final (2026-12-01)

- [X] T034 [P] FR-019 : remplacer l'alerte d'échec d'écriture d'une décision par une bannière non modale, visible et accessible (`AppModel.decisionError`, `DecisionErrorBanner` dans `Sources/MediaHubCulling/DecisionPanel.swift`, `LibraryWindow.swift`). État affiché inchangé, aucune avance, clavier toujours actif. Tests : `DecisionSelectionTests`, `DecisionGridTests`
- [X] T035 [P] Décision identique avec avance activée : avance sans réécriture, « Sans décision » n'avance jamais. Comportement validé par l'utilisateur ; documenté (`spec.md`, `contracts/decisions-photo.md`, `research.md`) et testé pour les trois décisions
- [X] T036 [P] Défilement aux flèches : reproduire le défaut (`Tests/MediaHubCullingTests/GridScrollTests.swift`), corriger `moveSelection` (`scrollIntoView`) ; la photo sélectionnée reste entièrement visible aux flèches comme à l'avance. Test hors écran, sans touche système : il ne remplace pas l'essai de la vraie fenêtre

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: démarrage immédiat
- **Foundational (Phase 2)**: dépend de Setup, bloque toutes les stories
- **User Stories (Phase 3 à 6)**: dépendent de Foundational. Ordre prévu P1 → P2 → P3 → P4
- **Polish**: dépend des stories retenues

### User Story Dependencies

- **US1**: après Foundational. Livre aussi l'écriture, donc sa décision persiste déjà dans le catalogue
- **US2**: s'appuie sur l'observation et l'écriture de US1 ; ajoute la lecture par bibliothèque et ses tests
- **US3**: s'appuie sur `AppModel.decisions` de US1 ; indépendante de US2 pour le rendu
- **US4**: s'appuie sur l'action de décision de US1 et sur le bloc de T014. Retirable

### Within Each User Story

- Les tests échouent avant l'implémentation
- Le catalogue précède le modèle, le modèle précède la grille et l'aperçu
- Une story est essayable avant la suivante
- T012 avant T013 et T015 ; T014 avant T015

### Parallel Opportunities

- T001 en parallèle de T002
- T003, T004 et T005 en parallèle ; T006 ensuite, puis T007, puis T008
- T009 et T010 en parallèle ; T011 et T014 en parallèle
- T019 et T020 en parallèle
- T026 et T028 en parallèle

---

## Parallel Example: Foundational

```text
T003 Tests/CullingCoreTests/DecisionTests.swift
T004 Tests/CullingCoreTests/RelaunchTests.swift
T005 Sources/CullingCore/Decision.swift
```

## Parallel Example: User Story 1

```text
T009 Tests/MediaHubCullingTests/DecisionShortcutTests.swift
T010 Tests/MediaHubCullingTests/DecisionSelectionTests.swift
T011 Sources/MediaHubCulling/DecisionShortcut.swift
T014 Sources/MediaHubCulling/DecisionPanel.swift
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 et Phase 2
2. Phase 3
3. Arrêter et essayer `quickstart.md`, sections 1 à 3
4. Ne pas poursuivre si les flèches cessent d'agir après une décision ou si une décision touche une autre photo

### Incremental Delivery

1. US1 : décider
2. US2 : retrouver après un relancement
3. US3 : repérer dans la grille
4. US4 : passage à la suivante, sur demande
5. Polish : documentation, vérification, essai de l'utilisateur

### Parallel Team Strategy

Une personne suffit. Après le socle, les tests de chaque story peuvent être préparés pendant que US1 est assemblée.

---

## Notes

- [P] = fichiers distincts, sans attente mutuelle
- Pas de CI ni de mécanisme de distribution dans cette slice. Pas de commit sans demande explicite
- Ne pas ouvrir de bibliothèque, d'image, de sidecar ou de catalogue réels ; ne pas lancer d'application installée
- Ne jamais émettre de touches système synthétiques ; les tests de clavier livrent leurs événements à un premier répondeur de fenêtre hors écran
- Ne pas modifier `Sources/CullingMedia/` ni la logique de `upsertPhotos` ou `removePhotos` : l'identité reste celle de la slice 001 (FR-016)
- Les limites non vérifiées de la slice 001 (performances, volumes externes, vraies photos HEIC et WebP, EXIF et orientation) ne sont pas traitées ici
