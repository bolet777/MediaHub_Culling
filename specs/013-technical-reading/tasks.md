---
description: "Task list for the technical reading of one to twelve selected photos (sharpness and exposure indicators, Facet functions reused, decisions untouched)"
---

# Tasks : Lecture technique de quelques photos

**Input** : documents de `/specs/013-technical-reading/`

**Prerequisites** : plan.md, spec.md, research.md, data-model.md, contracts/lecture-technique.md, quickstart.md

**Statut** : **close le 2026-12-03.** La voie Python (T001 à T005, puis T006 à T018) n'est **pas exécutée** et ne doit pas être lancée. L'intégration Swift est T019 à T032. Calculs natifs, pas une exécution de Facet ni une analyse IA. Validation manuelle dans [verification.md](verification.md). Le bilan Python reste dans [experiment-report.md](experiment-report.md).

**Tests** : exigés par la constitution (principe VI), pas comme fin en soi. Tests ciblés ; une passe complète seulement si l'implémentation dépasse T005 ; deux mutations au plus, sur copie jetable ; attentes bornées ; données synthétiques ; pas de photothèque réelle.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]** : US1 (lire les indicateurs), US2 (décisions intactes), US3 (absence, erreur, annulation, périmé)

## Phase 0 : Expérimentation native (voie retenue)

- [x] T019 Réimplémenter les indicateurs dans `Sources/CullingMedia/TechnicalIndicators.swift` selon `research.md`, voie retenue. `formula_id` `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`, `parameter_id` `srgb8-white-matte-exif-long-edge-1600-area`. Pas une note sur 10.
- [x] T020 Écrire `Tests/CullingMediaTests/TechnicalIndicatorsTests.swift` : cas uniformes, mire et flous, histogrammes, orientation, réduction, fichiers illisibles, reproductibilité. Les attendus simples sont calculés dans le test.
- [x] T021 Lancer la copie sandboxée d'essai, droits inchangés, via `Sources/MediaHubCulling/TechnicalExperimentLaunch.swift`. Elle quitte avant l'interface. Consigner temps, mémoire et valeurs dans `native-experiment-report.md`.
- [x] T022 Arrêter. Ne pas créer la migration, la table, ni l'interface.

La phase 1 et la phase 2 ci-dessous sont la voie Python, close. Ne pas les relancer.

## Phase 1 : Préparation Python (non retenue)

- [x] T001 Écrire `Engine/PIN` : commit `2dadc489713887c56cd899c6db27dfa8c824013a`, version `1.31.0`, `formula_id` et `parameter_id` de `research.md`, § 8, planchers des quatre roues de `research.md`, § 3. Ne pas installer ces roues. Ne pas écrire dans le dépôt Facet.
- [x] T002 [P] Écrire `Scripts/technical-experiment.py` : chargement par chemin des trois fichiers Facet (`research.md`, § 2 et § 3), décodage JPEG/PNG synthétiques, redressement, plein cadre et grand côté 1 600, empreintes avant / après. Le script **refuse de démarrer** sans la variable d'accord `CULLING_TECHNICAL_EXPERIMENT=1`. Il n'est pas lancé dans cette phase.

**Checkpoint** : les deux fichiers existent. Rien n'a été installé ni exécuté.

---

## Phase 2 : Expérimentation et point de décision

**⚠️ CRITICAL** : T006 et toutes les histoires attendent une décision explicite après le bilan. Le bilan du 2026-12-02 ne les ouvre pas.

- [x] T003 Présenter le périmètre de `quickstart.md`, § 0 (Python déjà présent `>= 3.10`, `venv` privé, quatre roues, `git archive` du commit épinglé, images synthétiques, aucune photothèque, dépôt Facet seulement lu) et **attendre l'accord**. Sans accord, s'arrêter.
- [x] T004 Après accord, poser `CULLING_TECHNICAL_EXPERIMENT=1` (la même variable que T002 et `quickstart.md`, § 0) et lancer les calculs depuis la copie sandboxée de Culling, bundle d'essai distinct du conteneur habituel. `Scripts/technical-experiment.py` fait les calculs ; un lancement depuis le Terminal seul ne suffit pas. Consigner dans `specs/013-technical-reading/experiment-report.md` : versions exactes des roues, modules chargés, valeurs réellement renvoyées par les deux fonctions (le script n'ajoute pas de plafond 0–10), écart 1 600 / plein cadre, temps à froid et à chaud, taille du `venv`, empreintes inchangées. Résultat du 2026-12-02 : la copie sandboxée ne voit aucun Python `>= 3.10` ; aucune roue, aucun calcul ([experiment-report.md](experiment-report.md)).
- [x] T005 Écrire le bilan dans `experiment-report.md`. Aucun seuil de coût « acceptable » n'est convenu : les chiffres, même favorables, ne sont pas une autorisation de commencer T006, la migration ou l'interface. Une décision ultérieure explicite est nécessaire. Changer le grand côté, le cas échéant, change `parameter_id` (`research.md`, § 5) ; le dire dans le rapport.

**Checkpoint** : bilan écrit. Pas de feu vert automatique pour la migration.

---

## Phase 3 bis : Intégration Swift essayable

- [x] T023 Lire un dossier déjà autorisé par le panneau, depuis la copie sandboxée `com.mediahub.MediaHubCulling.test`, droits inchangés. Le fichier hors conteneur reste refusé. Catalogue d'essai et fichier lus inchangés.
- [x] T024 Mesurer décodage réduit et calcul sur JPEG et PNG synthétiques de 24 et 48 Mpx. Pas de décodage complet. Plafond repris de la vue agrandie (100 millions de pixels pondérés).
- [x] T025 Migration `v8-technical`, table `ai_technical`, variance et proportions, `formula_id`, `parameter_id`, dimensions, date, taille et date du fichier. `Tests/CullingCoreTests/TechnicalCatalogTests.swift`.
- [x] T026 Demande figée de 1 à 12, calcul hors interface, progression, annulation, fichier changé, format non pris en charge. `TechnicalJob.swift` et `TechnicalJobTests.swift`.
- [x] T027 Interface « Indicateurs techniques » dans l'aperçu et une ligne dans la comparaison. Aucune décision automatique. `TechnicalReadingSession.swift`, `PhotoPreview.swift`, `PhotoComparison.swift`.
- [x] T028 `TechnicalReadingAppTests` : sélection, décisions et appartenances inchangées, photo non lue sans les nombres d'une autre, refus sans sélection, lecture périmée, changement de bibliothèque.
- [x] T029 Passe `swift test` du 2026-12-02 : 1 242 tests, 37 ignorés par conception, 0 échec (MediaHubCullingTests 543, CullingMediaTests 395, CullingCoreTests 304). Compilation finale de `.build/app-test/MediaHubCulling.app`.
- [x] T030 Dossiers temporaires `/tmp/culling-013-demo` et `/tmp/culling-013-demo-autre`. Cinq contrôles dans `quickstart.md`, § 1.
- [x] T031 Panneau compact du 2026-12-03 : quatre lignes, pourcentages, « Détails du calcul » fermé, bouton Lire / Lecture en cours… / Recalculer. Formules et table inchangées. Tests ciblés, pas de campagne de mutations.
- [x] T032 Clôture du 2026-12-03 : validation manuelle de l'utilisateur (panneau et cinq contrôles) consignée dans `verification.md`, séparée des tests. L'invalidation après remplacement d'un fichier n'est pas présentée comme essayée à la main. Documents seulement : aucune passe de tests relancée pour cette clôture.

T006 à T018 restent le plan Python du matin. Ils ne sont pas faits et ne doivent pas être lancés.

## Phase 3 : Fondations Python (non exécutée)

- [ ] T006 Migration `v8-ai-technical` dans `Sources/CullingCore/CatalogTechnical.swift` : table `ai_technical` et toutes les contraintes de `data-model.md` pour `TechnicalReading.asset_id`, `TechnicalReading.lib_id`, `TechnicalReading.state`, `TechnicalReading.sharpness_display`, `TechnicalReading.sharpness_raw`, `TechnicalReading.exposure_display`, `TechnicalReading.mean_luminance`, `TechnicalReading.shadow_mass`, `TechnicalReading.highlight_mass`, `TechnicalReading.formula_id`, `TechnicalReading.parameter_id`, `TechnicalReading.source_width`, `TechnicalReading.source_height`, `TechnicalReading.analyzed_width`, `TechnicalReading.analyzed_height`, `TechnicalReading.orientation_tag`, `TechnicalReading.orientation_applied`, `TechnicalReading.engine_name`, `TechnicalReading.engine_version`, `TechnicalReading.engine_commit`, `TechnicalReading.computed_at`, `TechnicalReading.job_id`, `TechnicalReading.input_size`, `TechnicalReading.input_mtime`, `TechnicalReading.rel_path`, `TechnicalReading.error_code`, `TechnicalReading.error_text`. Écrire `Tests/CullingCoreTests/TechnicalCatalogTests.swift` : ligne `ready` et ligne `failed` acceptées, nombres hors bornes refusés, `cull_decision` identique à l'octet près avant et après l'écriture d'une lecture.
- [ ] T007 [P] Dans `Engine/technical_reader.py` : charger les fonctions par chemin (`research.md`, § 3), n'appeler que `get_sharpness_data` et `get_histogram_data`, émettre le contrat `contracts/lecture-technique.md`. JPEG et PNG seulement ; HEIC et RAW renvoient `unsupported`. Pas de `get_exposure_score`, pas de `score_photo_from_pil`, pas d'écriture à côté des photos.
- [ ] T008 [P] Dans `Sources/CullingMedia/TechnicalJob.swift` : demande et rejet du périmé, contraintes de `data-model.md` pour `TechnicalRequest.job_id`, `TechnicalRequest.library_id`, `TechnicalRequest.asset_ids` (1 à 12, sans doublon), `TechnicalRequest.formula_id`, `TechnicalRequest.parameter_id`. Écrire `Tests/CullingMediaTests/TechnicalJobTests.swift` : 0 et 13 refusés, 1 et 12 acceptés, résultat d'un autre `job_id`, d'une autre bibliothèque ou d'une empreinte différente ignoré, événement après `done` ignoré.

**Checkpoint** : le catalogue et les règles pures sont testés sans fenêtre. L'adaptateur n'a pas été branché à l'application.

---

## Phase 4 : User Story 1 - Lire la netteté et l'exposition (Priority: P1)

**Goal** : une à douze photos, deux indicateurs, conditions visibles, aucun verdict.

**Independent Test** : `quickstart.md`, contrôle 1 ; `TechnicalReadingTests` sur un adaptateur simulé.

- [ ] T009 [US1] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : lancer la demande sur la sélection figée (`TechnicalRequest.asset_ids`), refuser 0 ou plus de 12, refuser une seconde demande tant que la première n'a pas fini (FR-014), enregistrer `result` et `error` selon `contracts/lecture-technique.md`, remplacer la ligne de la photo (`TechnicalReading.state`). Écrire dans `Tests/MediaHubCullingTests/TechnicalReadingTests.swift` le cas de trois photos réussies rattachées aux bons identifiants.
- [ ] T010 [US1] Dans `Sources/MediaHubCulling/TechnicalReading.swift` : textes exacts de `contracts/lecture-technique.md`, § 4, y compris le refus de comparer deux `TechnicalReading.formula_id` ou deux `TechnicalReading.parameter_id` différents, et l'absence des mots interdits. Test de ces phrases dans `TechnicalReadingTests.swift`.
- [ ] T011 [US1] Brancher l'adaptateur réel seulement si T005 a continué : processus Python privé, progression `current` / `total`, reprise des indicateurs après relance (ligne `ready` relue). Compléter `TechnicalReadingTests.swift` avec un faux processus pour la progression ; le processus réel reste celui de T004, pas un test de la suite.

**Checkpoint** : US1 essayable sur des images synthétiques (contrôle manuel 1).

---

## Phase 5 : User Story 2 - Décisions indépendantes (Priority: P2)

**Goal** : une lecture, une décision posée pendant la lecture, une relecture : les décisions restent celles de la personne.

**Independent Test** : `quickstart.md`, contrôle 2 ; relevé de `cull_decision`.

- [ ] T012 [US2] Dans `Tests/CullingCoreTests/TechnicalCatalogTests.swift` et `Tests/MediaHubCullingTests/TechnicalReadingTests.swift` : décisions avant, pendant et après une lecture, y compris une photo sans décision ; les lignes `cull_decision` sont identiques à l'octet près, hors la décision que le test pose lui-même. Aucun texte d'indicateur ne contient conserver, à revoir, rejeter, meilleure.
- [ ] T013 [US2] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : une nouvelle lecture réussie remplace `TechnicalReading` de ces photos et n'écrit pas dans `cull_decision`. Test de remplacement dans `TechnicalReadingTests.swift`.

**Checkpoint** : US2 essayable (contrôle manuel 2).

---

## Phase 6 : User Story 3 - Absence, erreur, annulation, périmé (Priority: P3)

**Goal** : le tri continue ; une photo en échec n'invente pas un nombre ; l'annulation et le changement de bibliothèque ne mélangent pas les résultats.

**Independent Test** : `quickstart.md`, contrôles 3 et 4.

- [ ] T014 [US3] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : moteur absent (`TechnicalRequest` non lancée, message du contrat), codes `unreadable`, `missing`, `unsupported`, `too_large` vers `TechnicalReading.error_code` sans nombres. Tests dans `TechnicalReadingTests.swift`.
- [ ] T015 [US3] Annulation : `done` `cancelled`, plus aucun `result` enregistré ensuite, mesures déjà écrites conservées, aucune ligne pour la photo en cours (pas de code `cancelled_incomplete`). Changement de bibliothèque : événements de l'ancienne demande ignorés. Changement de vue (période, collection, filtre, personne) : `TechnicalRequest.asset_ids` reste la liste figée, et la vue ne montre pas les nombres d'une autre photo. Processus terminé sans `done` : demande `failed`, lignes déjà écrites conservées, aucune ligne nouvelle. Au relancement, une demande interrompue ne reprend pas ; les lignes déjà `ready` restent. Tests dans `TechnicalJobTests.swift` et `TechnicalReadingTests.swift`.
- [ ] T016 [P] [US3] Mutation sur copie jetable, deux au plus : une lecture qui écrit dans `cull_decision` ; un adaptateur qui écrit dans le dossier de photos. Chacune détectée par un test nommé de T012 ou de T007. Consigner le résultat dans `specs/013-technical-reading/verification.md` au moment de la clôture, pas avant.

**Checkpoint** : US3 essayable (contrôles manuels 3 et 4).

---

## Phase 7 : Clôture documentaire différée

- [ ] T017 Une passe `swift test` et une compilation, seulement si T005 a continué et que T009 à T015 sont faites.
- [ ] T018 Présenter `quickstart.md`, § 1. Ne pas clore ni committer avant la réponse de la personne. Aucun push. Les documents de cette préparation restent non commités tant qu'un commit n'a pas été demandé.

## Dependencies

- T001 et T002 d'abord, sans exécution.
- T003 avant T004. T004 avant T005. T005 consigne le bilan et s'arrête. T006 à T017 attendent une décision explicite après ce bilan, quelle que soit la lecture des chiffres.
- T006, T007, T008 après T005 positif. T009 après T006 et T008. T010 en parallèle de T009 une fois les textes fixés par le contrat. T011 après T007 et T009.
- T012 après T006. T013 après T009. T014 et T015 après T008 et T009. T016 après T012.
- T017 après T009 à T015. T018 après T017.

## Parallel opportunities

- T001 et T002.
- T007 et T008 après T005.
- T010 peut suivre le contrat sans attendre le processus réel.
- T016 sur une copie, pas sur le dossier de travail.

## Implementation strategy

1. **MVP** : T001 à T011 (lire trois indicateurs après un T005 positif). L'expérimentation seule n'est pas le MVP : elle ne montre rien dans l'application.
2. US2 puis US3. US2 peut se prouver sur un adaptateur simulé.
3. **Arrêt assumé** en T005 si le coût d'OpenCV, de l'import ou du décodage est disproportionné. Aucune réécriture Swift n'est alors commencée.
4. **T001 à T005** sont l'expérimentation isolée. **T006 à T018** attendent une décision explicite après le bilan. Les chiffres ne les autorisent pas.

**Total** : 18 tâches (préparation 2, expérimentation 3, fondations 3, US1 3, US2 2, US3 3, clôture 2).
