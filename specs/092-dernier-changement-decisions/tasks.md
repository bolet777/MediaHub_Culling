# Tasks: Le dernier changement gagne pour les décisions

**Input**: [spec.md](spec.md)

## Phase 1: Caractérisation (verte sur le code d'avant)

Elle fige ce qui ne doit pas bouger. Les tests existants de `PickSyncRulesTests`, `PickCatalogTests` et `PickWriteModelTests` couvrent déjà l'absence, l'invalide, la lecture périmée, le changement local seul, la même valeur des deux côtés, la file rapide et l'écriture propre. Ajouts :

- [x] T001 `PickLastChangeCharacterizationTests.testAFailureSurvivesAReadThatKeepsTheDecision` : un échec d'écriture reste après une relecture qui ne change pas la décision ; il est remplacé quand la relecture adopte la valeur du fichier.
- [~] T002 (abandonné, voir verification.md) `testAnUnchangedFileWithTheWantedLabelIsAlreadyWritten` : `writeGate` rend `.already` quand le fichier porte déjà la valeur voulue.
- [x] T003 `RatingSyncCatalogTests` : une note locale en attente que le fichier rejoint est rapprochée (`settleAgreedNotes`, cas `.needsWrite`) ; vérifier que la couverture existe, sinon l'ajouter.

## Phase 2: Nouveau comportement (rouges d'abord)

- [x] T004 `PickSyncRulesTests` : deux côtés changés → adoption du fichier (US1.1) ; première lecture différente → décision locale gardée, « à écrire », couple (fichier) (US2.1) ; puis fichier changé → adoption (US2.2).
- [x] T005 `PickSyncRulesTests` : `writeGate` (FR-003), les quatre cas.
- [x] T006 `PickCatalogTests` : le scénario US1.1 et US2 dans le catalogue ; adoption interne (FR-004) ; aucun décompte de conflit.
- [x] T007 `PickCatalogTests.testTheMigrationSettlesOldConflicts` (US5, FR-006) : rejoue v26.
- [x] T008 `PickWriteModelTests.testAFileChangedElsewhereBeforeTheWriteIsAdoptedWithoutANotice` (US3.1).

## Phase 3: Code

- [x] T009 `PickLabel.swift` : règles (FR-001 à FR-003, FR-005).
- [x] T010 `CatalogPick.swift`, `Catalog.swift` : adoption interne, retraits, migration v26.
- [x] T011 `PickWriteCoordinator.swift` : `adoptFile`, retrait de `force`.
- [x] T012 `AppModel.swift`, `DecisionPanel.swift`, `LibraryWindow.swift`, `PickSyncText.swift`, `Localizable.xcstrings` : retraits FR-007 et FR-009.
- [x] T013 `RatingSync.swift`, `AppModel.agreedButNotRecorded`, `RatingSyncCatalogTests` : FR-008.
- [x] T014 Constitution 4.0.0 (FR-010).

## Phase 4: Clôture

- [x] T015 `./Scripts/test.sh full`, compilation ; lignes retirées par fichier dans `verification.md`.
- [x] T016 Contrôle manuel par l'auteur, sur des copies :
  1. Décision posée, écriture activée : le fichier reçoit l'étiquette.
  2. Dans digiKam (ou par un outil), changer l'étiquette de la copie. Dans Culling, poser une autre décision : le fichier garde la valeur de digiKam, Culling l'affiche, aucun avis.
  3. Actualiser la bibliothèque après un changement dans digiKam : la valeur de digiKam est adoptée, aucun « N conflits » dans la barre d'état.
  4. Valeur invalide dans le fichier : l'avis « valeur invalide » reste, « Enregistrer dans l'image » écrit la décision.
- [x] T017 `specs/README.md` : ligne de la slice.
