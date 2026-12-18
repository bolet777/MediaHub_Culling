# Tasks: Autorisation d'écriture dès l'ajout, sans fenêtre au clic

**Input**: [spec.md](spec.md)

Spec validée le 2026-12-18.

## Phase 1: Caractérisation (verte sur le code d'avant, avant tout changement)

Elle fige ce qui ne doit pas bouger. Fichier : `Tests/MediaHubCullingTests/WriteAuthorizationCharacterizationTests.swift`. Verte sur le code d'avant le 2026-12-18, trois passes. Seule `WriteCharacterizationBox.makeModel` dépend des injections d'alertes retirées en T015 ; elle seule changera.

- [x] T001 `testAddKeepsBothBookmarksAndLeavesTheThreeSettingsUnset` : l'ajout enregistre le signet de lecture et le signet d'écriture ; les trois colonnes restent `NULL` ; le fichier est intact (octets identiques).
- [x] T002 `testReAddingAKnownLibraryKeepsItsSettings` : une bibliothèque aux notes activées, rajoutée, garde `notes_write_enabled = 1` et son signet d'écriture.
- [x] T003 `testEnabledNotesWithAnOpeningBookmarkWriteWithoutAnyWindow` : notes activées, signet utilisable ; un clic sur une étoile écrit le fichier, avec zéro appel au sélecteur et aux alertes injectés.
- [x] T004 `testGrantForAnotherFolderIsRefused` : `grantWrite` refuse un autre chemin (`writeGrantMismatch`) ; aucun signet n'est enregistré.
- [x] T005 `testDisablingOneTypeLeavesTheOthers` : désactiver les décisions par le menu laisse notes et mots-clés inchangés ; rien n'est effacé dans le fichier.
- [x] T006 `testPendingNotesResumeOnActivation` : notes posées avant l'activation, puis activation par le menu ; elles sont écrites, chacune une fois.

## Phase 2: Tests du nouveau comportement (rouges d'abord)

- [x] T007 `LibraryAddWriteChoiceTests` : case cochée → trois colonnes à `1` en une transaction ; case cochée sans signet d'écriture → rien n'est activé ; case décochée sur une bibliothèque connue → rien n'est désactivé (US1, FR-001 à FR-004).
- [x] T008 `WriteAuthorizationNoticeTests` : étoile, décision, mot-clé et « Réessayer », sans signet, avec un signet invalide ou avec un type `NULL` → zéro fenêtre, valeur gardée, avis du bon type (US2, FR-005, FR-006).
- [x] T008b `testATypeDisabledByItsMenuShowsNoNotice` : décisions à `false` par le menu, notes `NULL` ; une décision posée → zéro fenêtre, aucun avis de décision, valeur gardée ; une étoile → avis de note. Même chose avec un signet invalide et les notes à `false` (US2.5, FR-006).
- [x] T009 `WriteAuthorizationFlowTests` : signet utilisable → aucune fenêtre ; signet absent → message, puis sélecteur sur le parent ; « Pas maintenant », annulation, mauvais dossier ; succès → seul le type de l'avis est activé (les autres restent `NULL`) et ses écritures en attente reprennent, sans seconde fenêtre ; menu contextuel → types `NULL` activés, type `false` inchangé (US4, FR-008).
- [x] T010 Test du sélecteur : `directoryURL` est le parent ; le délégué n'active que la bibliothèque et ses parents ; un parent absent laisse `directoryURL` vide (FR-008.3).
- [x] T011 Menu contextuel : l'entrée apparaît selon FR-009, elle est désactivée hors ligne, et l'action vise la bonne bibliothèque (US3).
- [x] T012 Tests existants à adapter, sans affaiblir leur intention : `testAnOldLibraryAsksForTheFolderOnce`, `testACorruptWriteBookmarkAsksForTheFolderOnce`, `testLaterThenRestartThenActivateThenDisable`, `testStarsAndDecisionsLeaveANewLibraryUnchangedUntilEachActivation`, `KeywordWriteActivationTests`, `PickWriteModelTests`. Chaque changement est noté dans `verification.md`.

## Phase 3: Code

- [x] T013 `FolderChoice` et vue accessoire du sélecteur d'ajout ; catalogue : activation des trois types en une transaction.
- [x] T014 Composant `WriteAuthorizationCoordinator` (ou équivalent) : avis, `authorizeWrites(libraryID:)`, message préalable, sélecteur placé sur le parent. `AppModel` délègue.
- [x] T015 Retrait des demandes au geste : `ask`/`askForGrant`, `writeGrantDeclined`, les trois alertes d'activation et leurs injections, `FolderPicker.grantContext`.
- [x] T016 Bouton « Autoriser… » dans l'inspecteur ; entrée du menu contextuel.
- [x] T017 Textes fr + en ; retrait des clés inutilisées.
- [x] T018 Amendement de la constitution 3.2.0 ; `docs/02-architecture.md` §4 ; commentaire des droits.

## Phase 4: Clôture

- [x] T019 Tests ciblés, sabotages (ré-ouvrir une alerte au geste → T008 rouge), `./Scripts/test.sh full`, lignes d'`AppModel.swift` avant/après, `verification.md`.
- [ ] T020 **Non fait** (l'auteur ne peut pas le faire pour l'instant ; reste listé dans `verification.md`). Contrôle manuel sur la machine (`./Scripts/run-app.sh`), fenêtre hébergée :
  - ajout d'un dossier : case visible, décochée, textes complets ;
  - ajout avec la case cochée : premier clic sur une étoile écrit, sans fenêtre ;
  - ancienne bibliothèque sans signet : avis, « Autoriser… », message, sélecteur sur `/Volumes/Photos/Photos`, bibliothèque visible et seule sélectionnable ;
  - menu contextuel « Autoriser l'écriture dans les fichiers… » ;
  - langue forcée en anglais (`CULLING_FORCE_LANGUAGE=en`).
- [x] T021 Sur décision de l'auteur, sans T020 : README des specs, commit local.

## Dépendances

T001–T006 → T007–T012 (avec T008b) → T013–T018 → T019 → T020 → T021.
