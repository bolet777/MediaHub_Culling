---

description: "Tâches d’implémentation de la slice 062"
---

# Tasks: Extraire la coordination des écritures de note

**Input**: documents de conception dans `/specs/062-extraire-ecritures-note/`

**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`, `quickstart.md`

**Tests**: obligatoires pour cette extraction comportementalement neutre. Conserver les assertions existantes. Ajouter uniquement la caractérisation « portée active + écriture en attente + changement de bibliothèque ». Ne pas dupliquer les intentions rapides, la désactivation avant remplacement, le résultat périmé, le refus ni la restauration : `research.md` section 8 nomme les tests qui les couvrent déjà.

**Organization**: tâches groupées par scénario utilisateur. Chaque phase laisse l’application compilable. Les essais utilisent des données synthétiques ou des copies temporaires.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : exécutable en parallèle avec une autre tâche marquée `[P]` de la même phase, sur des fichiers distincts et sans dépendance inachevée.
- **[Story]** : scénario utilisateur couvert.

## Phase 1: Setup — état de référence

**Purpose**: consigner les suites déjà vertes avant tout déplacement.

- [X] T001 Exécuter `swift test --filter 'FileWriteModelTests|NotesWriteActivationTests|FileWriteFreshnessTests|InspectorNoteGroupTests|GroupActionModelTests'`, puis consigner commandes, résultats et dossiers temporaires dans `specs/062-extraire-ecritures-note/verification.md`

**Checkpoint**: la ligne de base modèle est consignée avant l’extraction.

---

## Phase 2: Foundational — risque manquant et propriétaire vide

**Purpose**: verrouiller le changement de bibliothèque sur le code actuel, puis créer le coordinateur sans encore lui donner la file.

**⚠️ CRITICAL**: aucune story ne commence avant ce checkpoint.

- [X] T002 [P] Ajouter dans `Tests/MediaHubCullingTests/FileWriteModelTests.swift` une caractérisation à deux bibliothèques temporaires du même modèle : portée active sur la première, écriture de note retenue par `DirectFileWriteProbe` avant remplacement, puis `select(libraryID:)` de la seconde. Vérifier que les fichiers et les notes affichées de la seconde restent intacts, que l’enregistrement vise la photo d’origine, que l’accord des notes de la première n’est pas retiré, et qu’après relâchement de la sonde la copie d’origine reçoit la note. Le test doit passer avant le déplacement.
- [X] T003 [P] Créer dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift` le type interne `@MainActor` non observable, avec l’initialiseur prévu par `specs/062-extraire-ecritures-note/contracts/facade-app.md` (`Catalog`, accès, observateur, dossier de sauvegarde, fermetures de résultat et d’activité à captures faibles). Ne pas y déplacer encore la file.
- [X] T004 Instancier ce coordinateur après l’ouverture réussie du catalogue dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, le laisser absent si l’ouverture échoue, et conserver la file actuelle afin que l’application compile.
- [X] T005 Exécuter `swift build` et le test ajouté de `Tests/MediaHubCullingTests/FileWriteModelTests.swift`, puis consigner ce checkpoint dans `specs/062-extraire-ecritures-note/verification.md`

**Checkpoint**: le risque de bibliothèque est caractérisé, le type existe, l’application compile. La file a encore son propriétaire actuel.

---

## Phase 3: User Story 1 — Retrouver le même parcours d’écriture de note (Priority: P1) 🎯 MVP

**Goal**: le coordinateur possède la file, la valeur en cours et la tâche de drainage. Le parcours visible, les refus, la restauration et les enregistrements restent ceux d’aujourd’hui.

**Independent Test**: sur des copies temporaires, enchaîner autorisation, activation, deux notes, effacement, restauration et refus, puis comparer octets, enregistrements et messages au comportement consigné en T001.

### Tests for User Story 1

- [X] T006 [US1] Dans `Tests/MediaHubCullingTests/FileWriteModelTests.swift`, laisser `testTheQueueKeepsTheLastPendingIntentionForEachPhoto` observer `DirectFileWriteQueue` et laisser les autres tests observer `AppModel`. Ne retirer ni assouplir aucune assertion sur les octets, les enregistrements, les légendes ou l’absence d’écriture à l’ouverture.

### Implementation for User Story 1

- [X] T007 [US1] Déplacer dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift` la file, la valeur en cours, les époques de note et la tâche de drainage aujourd’hui dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, en appelant les mêmes `FileActivitySerializer`, `DirectFileWriteExecution` et `DirectFileWriteProbe`. Appliquer les contraintes canoniques de `data-model.md` pour `File.En attente`, `File.En cours` et `File.Valeur en cours`. Laisser `pickEpochs` et la file de mots-clés dans `AppModel`.
- [X] T008 [US1] Faire construire par `Sources/MediaHubCulling/MediaHubCullingApp.swift` l’intention immuable de `specs/062-extraire-ecritures-note/contracts/intention.md` et la déposer dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift`. Citer et respecter `data-model.md` pour `Intention de note.Identité de photo`, `Intention de note.Identité de fichier`, `Intention de note.Valeur`, `Intention de note.Droit considéré` et `Intention de note.Époque`.
- [X] T009 [US1] Relier le `DirectFileOutcome` inchangé entre `Sources/MediaHubCulling/NoteWriteCoordinator.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift` selon `specs/062-extraire-ecritures-note/contracts/resultat.md`. Appliquer les cas canoniques de `data-model.md` pour `Résultat.skipped`, `Résultat.refused`, `Résultat.completed` sans échec et `Résultat.completed` avec échec. L’enregistrement de succès reste dans le chemin média actuel.
- [X] T010 [US1] Exécuter `swift test --filter FileWriteModelTests`, puis consigner le checkpoint US1 dans `specs/062-extraire-ecritures-note/verification.md`

**Checkpoint**: le parcours de note est possédé par le coordinateur et reste testable par `AppModel`. Des lectures résiduelles de la file peuvent subsister jusqu’à US3 ; elles ne doivent pas redevenir une seconde file.

---

## Phase 4: User Story 2 — Garder l’ordre, l’abandon et la bibliothèque quittée (Priority: P1)

**Goal**: une intention récente n’est pas écrasée par un résultat ancien. Désactiver n’abandonne que le travail dont le remplacement n’a pas commencé. Changer de bibliothèque ne réassigne pas l’intention et ne retire pas l’accord des notes.

**Independent Test**: retenir le remplacement, poser une seconde note ou désactiver, relâcher, puis vérifier la caractérisation de T002 sur deux bibliothèques temporaires.

### Tests for User Story 2

- [X] T011 [US2] Avant de modifier les époques, exécuter la caractérisation de T002 dans `Tests/MediaHubCullingTests/FileWriteModelTests.swift`, `testDisablingNotesStopsTheWriteHeldBeforeReplace` et `testAGroupAndAReleaseDropWritesThatHaveNotReplacedTheFile` dans `Tests/MediaHubCullingTests/NotesWriteActivationTests.swift` et `Tests/MediaHubCullingTests/FileWriteModelTests.swift`. Ne pas ajouter de second test pour ces risques déjà couverts selon `specs/062-extraire-ecritures-note/research.md`.

### Implementation for User Story 2

- [X] T012 [US2] Implémenter dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift` les transitions canoniques de `data-model.md` pour `Époque.Nouvelle note d’une seule photo` et `Époque.Désactivation des notes, abandon d’intention, groupe, annulation de groupe`. Une note seule ne fait pas avancer l’époque ; le groupe avance l’époque avant le nouveau dépôt.
- [X] T013 [US2] Relire l’époque et l’accord des notes du `Catalog` injecté avant le remplacement dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift`, y compris après l’attente de `DirectFileWriteProbe`, conformément à `specs/062-extraire-ecritures-note/contracts/intention.md`. Le droit figé de `data-model.md` → `Intention de note.Droit considéré` ne suffit pas : un accord retiré ou une `Intention de note.Époque` avancée produit `Résultat.skipped`.
- [X] T014 [US2] Conserver dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` le changement de bibliothèque et de portée sans vider la file de notes ni avancer leurs époques, selon `data-model.md` → `Époque.Changement de bibliothèque ou de portée` et `specs/062-extraire-ecritures-note/research.md` section 6. Ne pas appeler un équivalent de `RelocationModel.deactivate()` pour les notes.
- [X] T015 [US2] Appliquer le rebase uniquement dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift` lorsque `data-model.md` → `Résultat.completed` sans échec fournit une identité et que `File.En attente` vise encore le même fichier, selon `specs/062-extraire-ecritures-note/contracts/resultat.md`. `AppModel` ne mute pas la file.
- [X] T016 [US2] Réexécuter la caractérisation de T002, `swift test --filter 'FileWriteModelTests|NotesWriteActivationTests'`, puis consigner l’ordre des intentions, l’abandon avant remplacement et l’absence de réassignation dans `specs/062-extraire-ecritures-note/verification.md`

**Checkpoint**: le résultat périmé, la désactivation et le changement de bibliothèque restent ceux du code de référence.

---

## Phase 5: User Story 3 — Laisser à l’application l’état visible et les autorisations (Priority: P2)

**Goal**: `AppModel` ne possède plus la boucle de drainage ni l’état interne de la file. Les vues, les accords, les messages et les trois faits de note restent sur la façade.

**Independent Test**: les indicateurs et les menus passent par `AppModel` ; une recherche dans les sources montre zéro boucle de drainage de notes dans `AppModel`, zéro import SwiftUI dans le coordinateur, et zéro vue qui le référence.

### Implementation for User Story 3

- [X] T017 [US3] Supprimer de `Sources/MediaHubCulling/MediaHubCullingApp.swift` toute file, époque de note, valeur en cours, tâche ou boucle `drainDirectFileWrites` restante. Ne pas élargir les accès `private` conservés et ne pas ajouter d’API publique.
- [X] T018 [US3] Mettre à jour `fileWriteInFlight` et `fileWriteLaunches` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` uniquement depuis les signaux du coordinateur, selon `data-model.md` → `Indicateurs dérivés.fileWriteInFlight` et `Indicateurs dérivés.fileWriteLaunches`. Les lectures « en cours » et « en attente » interrogent la file au moment de l’affichage.
- [X] T019 [US3] Laisser dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` les faits canoniques de `data-model.md` : `Faits qui restent dans l’application.Note locale et effacement explicite`, `Faits qui restent dans l’application.Note lue`, `Faits qui restent dans l’application.Enregistrement d’écriture`, `Faits qui restent dans l’application.Signet d’écriture`, `Faits qui restent dans l’application.Accords notes, décisions, mots-clés` et `Faits qui restent dans l’application.Diagnostic visible, grand livre, bilan de couple`. Vérifier que `Sources/MediaHubCulling/NoteWriteCoordinator.swift` n’importe pas SwiftUI et qu’aucune vue sous `Sources/MediaHubCulling/` ne le référence, conformément à `specs/062-extraire-ecritures-note/contracts/facade-app.md`.
- [X] T020 [US3] Annuler la tâche de notes depuis `shutDown()` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` en respectant `data-model.md` → `Époque.Fermeture de l’application`, puis vider la file possédée par `Sources/MediaHubCulling/NoteWriteCoordinator.swift`. Conserver l’ordre actuel avec l’arrêt des décisions.
- [X] T021 [US3] Vérifier par recherche dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` et `Sources/MediaHubCulling/NoteWriteCoordinator.swift` qu’il reste zéro boucle de drainage et zéro état interne de file de notes dans `AppModel`, exécuter `swift test --filter 'FileWriteModelTests|NotesWriteActivationTests|InspectorNoteGroupTests'`, puis consigner le résultat dans `specs/062-extraire-ecritures-note/verification.md`

**Checkpoint**: la façade et la propriété réelle satisfont les critères d’acceptation de la slice.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: protections déjà en place, parcours manuel et clôture constitutionnelle. Aucune campagne de mutations : le plan n’en demande pas.

- [X] T022 [P] Exécuter `swift test --filter 'FileWriteProtectionTests|HEICFileWriteProtectionTests|FileWriteIntegrationTests'` sans modifier `Tests/CullingMediaTests/FileWriteProtectionTests.swift`, `Tests/CullingMediaTests/HEICFileWriteProtectionTests.swift` ni `Tests/CullingMediaTests/FileWriteIntegrationTests.swift`, puis consigner les résultats dans `specs/062-extraire-ecritures-note/verification.md`
- [X] T023 [P] Vérifier l’absence de texte visible nouveau dans `Sources/MediaHubCulling/NoteWriteCoordinator.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift`, exécuter `swift test --filter 'LocalizationLiteralCeilingTests|LocalizationCatalogTests'`, puis consigner le résultat dans `specs/062-extraire-ecritures-note/verification.md`
- [X] T024 Exécuter le filtre ciblé de `specs/062-extraire-ecritures-note/quickstart.md`, y compris `FileWriteFreshnessTests` et `GroupActionModelTests`, sur données temporaires seulement, puis compléter `specs/062-extraire-ecritures-note/verification.md`
- [ ] T025 Faire réaliser par l’utilisateur les trois contrôles manuels de `specs/062-extraire-ecritures-note/quickstart.md` sur des copies temporaires. Consigner à part les gestes rapportés, les résultats et les limites dans `specs/062-extraire-ecritures-note/verification.md`
- [X] T026 Après les tests ciblés et toute correction, exécuter une seule clôture `swift build` puis `./Scripts/test.sh full`, la répéter uniquement après échec ou modification, et consigner décomptes, sauts et limites dans `specs/062-extraire-ecritures-note/verification.md`
- [X] T027 Mettre à jour sans déclarer la slice close avant validation utilisateur `docs/README.md`, `specs/README.md` et `Tests/README.md` avec l’état implémenté, les suites exécutées et les réserves de `specs/062-extraire-ecritures-note/verification.md`
- [ ] T028 Après validation manuelle explicite de l’utilisateur, marquer la slice close dans `specs/062-extraire-ecritures-note/spec.md`, `specs/062-extraire-ecritures-note/verification.md`, `docs/README.md` et `specs/README.md`, puis créer le commit local dédié en excluant builds, caches, catalogues et données temporaires

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)** : aucune dépendance.
- **Foundational (Phase 2)** : dépend de T001. Bloque toutes les stories.
- **User Story 1 (Phase 3)** : dépend de la Phase 2. Aucune dépendance envers US2 ou US3.
- **User Story 2 (Phase 4)** : dépend de US1, parce que les époques et le rebase vivent dans la file déjà déplacée.
- **User Story 3 (Phase 5)** : dépend de US1 et US2, parce qu’elle retire les restes seulement après le comportement verrouillé.
- **Polish (Phase 6)** : dépend des trois stories.

### User Story Dependencies

- **User Story 1 (P1)** : premier incrément livrable. Le parcours de note passe par le coordinateur.
- **User Story 2 (P1)** : s’appuie sur la file déplacée. Le test de bibliothèque existe dès T002 et doit rester vert.
- **User Story 3 (P2)** : termine la frontière. Elle ne change pas les octets ni les messages.

### Within Each User Story

- La caractérisation de T002 est écrite contre le code actuel et doit passer avant le déplacement.
- Les tests déjà suffisants ne sont pas réécrits.
- Le déplacement de la file précède le branchement des intentions, qui précède le branchement des résultats.
- US1 reste compilable même si des lectures résiduelles attendent US3.

### Parallel Opportunities

- T002 et T003 peuvent avancer ensemble : le test et le type vide ne partagent aucun fichier.
- T022 et T023 peuvent avancer ensemble : suites média et contrôle des textes.
- US2 et US3 ne sont pas parallèles à US1 : elles modifient les mêmes types après le déplacement.

---

## Parallel Example: Foundational

```bash
# Fichiers distincts, avant que T004 ne relie le type à AppModel :
T002 : caractérisation dans Tests/MediaHubCullingTests/FileWriteModelTests.swift
T003 : type vide dans Sources/MediaHubCulling/NoteWriteCoordinator.swift
```

## Parallel Example: Polish

```bash
T022 : swift test --filter 'FileWriteProtectionTests|HEICFileWriteProtectionTests|FileWriteIntegrationTests'
T023 : contrôle d’absence de texte nouveau, puis LocalizationLiteralCeilingTests et LocalizationCatalogTests
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Terminer la Phase 1.
2. Terminer la Phase 2, caractérisation comprise.
3. Terminer la Phase 3.
4. **STOP and VALIDATE** : `FileWriteModelTests` vert, parcours de note inchangé.
5. Poursuivre US2 et US3 avant de considérer la slice acceptée : US1 seule peut encore laisser des lectures résiduelles.

### Incremental Delivery

1. Setup + fondations : risque de bibliothèque verrouillé, type créé.
2. US1 : même parcours, file possédée par le coordinateur.
3. US2 : ordre, abandon, bibliothèque quittée.
4. US3 : façade seule côté application, plus de file dans `AppModel`.
5. Polish : protections média, trois contrôles manuels, une passe complète.

### Parallel Team Strategy

1. Une personne écrit T002 pendant qu’une autre écrit T003.
2. Ensuite le déplacement est séquentiel : `NoteWriteCoordinator.swift` et `MediaHubCullingApp.swift` se suivent.
3. T022 et T023 se répartissent après US3.

---

## Notes

- `[P]` exige des fichiers distincts et aucune dépendance inachevée.
- `[US1]`, `[US2]` et `[US3]` tracent le scénario.
- Les citations `data-model.md` → `Entité.champ` renvoient aux contraintes canoniques ; les tâches ne les recopient pas.
- Le commit local unique est T028, après validation manuelle explicite. Ne pas committer aux checkpoints intermédiaires sauf demande contraire.
- Aucune tâche de mutation : les protections d’octets restent couvertes par les suites média existantes.
