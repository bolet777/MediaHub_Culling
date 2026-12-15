# Vérification — slice 070

## T001 — Ligne de base (2026-12-15, sur `f0abcd2`)

Filtre de `quickstart.md` : **245 tests, 3 sautés, 0 échec**.

## US1 — Couple (T002-T003)

- `DecisionPanelStateTests` : 5 tests nouveaux (JPEG 2 / DNG 0, notes égales, DNG seul noté, JPEG à vérifier, plusieurs entrées). **Rouges sur l'ancien `DecisionPanelState`** (3 tests sur les cas visés ; « notes égales » et « plusieurs entrées » restent verts, comme attendu), verts après.
- `DecisionPanelState.group` : avec `coupleIdentity`, la note est celle de l'identité (JPEG), jamais mixte ; écart avec le DNG en texte. Clés `CapturePairText.ratingsDiffer`, `.ratingNone`, `.ratingToVerify` (fr, en).
- Test existant mis à jour (il figeait le comportement corrigé) : `InspectorRatingClickTests.testAGroupedPairClickRatesBothMembersLocallyAndLeavesTheDNGBytes` attendait « Notes variées : 2 étoiles : 1 · sans note : 1 » ; il attend maintenant « Notes différentes : JPEG 2 étoiles · DNG sans note ». Le reste du test (clic sur 4 ★ → les deux à 4, DNG intact, aucun sidecar) est inchangé et vert.

## US2 — Instantané (T004-T005)

- `Catalog.observeNoteSources` (`CatalogNoteSources.swift`, nouveau) : notes, effacements, lectures de fichier, accords et états d'écriture dans une seule `ValueObservation`.
- `AppModel` : cinq abonnements → un ; `applyNoteSources` affecte puis recalcule une fois.
- `CatalogNoteSourcesTests` : 3 tests (instantané = lectures séparées ; après une écriture vérifiée, aucun instantané « écrit » avec l'ancienne lecture ; catalogue inchangé → aucune publication). **3/3.**

## US3 — Écriture active (T006-T008)

- `NoteCompactPresentation` : écriture en file ou en cours (dans la session) passe avant conflit et différence ; « à vérifier » reste premier ; actions de résolution masquées pendant l'écriture.
- Correction en cours de route : un enregistrement `pending` seul veut dire « note retenue, pas écrite » (`rememberUnwritten`), pas une écriture en cours. L'inclure masquait un vrai conflit (`InspectorNoteMenuViewTests.testMenuMarkAndConflictStayVisibleAndRenderingWritesNothing` l'a montré). Règle restreinte à `writingNow` / `queuedWrite` ; spec et research corrigées.
- `NoteCompactStatusTests` : 5 tests nouveaux, **3 rouges** sur l'ancien ordre, verts après.
- `NotesWriteActivationTests.testTheStatusSaysWritingUntilTheWriteIsVerified` : écriture retenue avant remplacement ; ligne « Écriture en cours » / « En attente », jamais « Notes différentes » ni « En conflit » ; puis « Écrite dans le fichier ». **Rouge 3/3 sur l'ancien code** (ligne « Notes différentes » pendant l'attente), vert après.
- `NoteDisplayFlowTests` (nouveau) : couple sur le modèle, vignette et inspecteur à 2 ★, écart DNG dit ; note 4 posée → les deux à 4, plus d'écart. Les montages de test n'indexent pas : la lecture du fichier est enregistrée comme le ferait l'indexeur.

## T009 — Suites

Filtre de `quickstart.md` : **260 tests, 3 sautés, 0 échec**. Plafond de localisation : `CatalogNoteSources.swift` à 0.

## T010 — Passe complète

`./Scripts/test.sh full` (403 s) : **2 434 réussis, 81 sautés, 0 échec**, PROFILE OK.

## Contrôle manuel

Copies préparées hors de la photothèque : `/private/tmp/claude-501/s/252993071551/scratchpad/070-controle/` — `couple.jpg` (2 ★ posées par ExifTool), `couple.dng` (TIFF renommé, sans note), `seul.jpg` (2 ★).

Réussi (auteur, 2026-12-15, `--isolated`). Étape 1 faite sur une **vraie paire JPG + DNG copiée** depuis la photothèque, pas sur le TIFF renommé.

Remarque de l'auteur : « Écriture en cours » peut durer un certain temps. Non traité ici (la durée vient de l'écriture elle-même : empreinte, sauvegarde, relectures, contrôle de préservation avec décodage des pixels) ; à mesurer séparément avant toute optimisation.

Fil principal : `observeNoteSources` lit dans le pool GRDB hors du fil principal (`.async(onQueue: .main)` ne sert qu'à la remise) ; sur le fil principal, seulement l'affectation et les comparaisons des cinq dictionnaires. Coût sur grosse bibliothèque non mesuré.
