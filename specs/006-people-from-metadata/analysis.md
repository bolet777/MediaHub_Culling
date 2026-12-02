# Analyse de cohérence : 006-people-from-metadata

**Date**: 2026-12-01, **mise à jour le 2026-12-02** | **Statut** : analyse faite **avant** implémentation par relecture des documents et du code des slices 003 à 005 ; les lignes marquées « (2026-12-02) » ont été alignées sur l'implémentation (T005–T036). Elle ne vaut **pas** vérification : voir `verification.md`.

Documents : `spec.md`, `plan.md`, `research.md`, `data-model.md`, `contracts/lecture-personnes.md`, `contracts/personnes-affichage.md`, `quickstart.md`, `tasks.md`, `checklists/requirements.md`.

## Couverture des exigences

| Exigence | Tâches | Preuve prévue |
|---|---|---|
| FR-001 formats lus, liste fixée par l'essai | T001 à T004, T011, T012 | T002, T006, T009 ; **H1 → V consigné** (T037) |
| FR-002 un mot-clé n'est jamais une personne | T007, T011 | P09 (T006, T007, T008) |
| FR-003 nom, forme de comparaison, variantes, limite | T007, T010 | T007 |
| FR-004 types de région, visage sans nom | T006, T011 | P10, P11, P22 (T006) |
| FR-005 provenance, sources réunies | T010, T013, T014 | T008, T009 (P06, P08) |
| FR-006 (2026-12-02) géométrie lue pour juger la zone, **jamais persistée** ; invalide : nom conservé | T007, T010, T013 | P14, P15, P16 (T007, T008) ; `testNoGeometryColumnIsStored` |
| FR-007 quatre états, aucune absence conclue d'un échec | T007, T010, T023 | T007, T009, T023 (P17, P19, P20, P25) |
| FR-008 section « PERSONNES » | T018, T019, T020 | T016, T021 |
| FR-009 vue d'une personne, barre | T018, T020 | T016, T017 |
| FR-010 nombre = grille, provisoire | T013, T018 | T008 (D12), T016 |
| FR-011 vue exclusive | T018, T031 | T016, T029 (**toutes** les transitions) |
| FR-012 bloc « Personnes » | T024, T025, T026 | T023, T026 |
| FR-013 persistance, même passage, relecture unique | T013, T014, T032 | T008, T009, T016, T029 |
| FR-014 actualisation, personne qui disparaît | T030 | T029 |
| FR-015 changement de bibliothèque | T018 | T016, T029 |
| FR-016 aucune écriture hors catalogue ; deux tables | T013, T014 | T008 (D1, D10), T009 (empreinte) |
| FR-017 une transaction, reconstruction | T014 | T008 (D5, D8) |
| FR-018 disposition, clavier, VoiceOver | T019, T021, T025, T026 | T017, T021, T026 ; VoiceOver non testable hors écran |
| FR-019 textes honnêtes | T027, T028 | T027 |
| FR-020 personnes non modifiables | T019 (aucun menu) | T016 (aucune action de modification n'existe) |
| FR-021 avatar neutre, aucune extraction | T019 | T021 |
| FR-022 démonstration par une commande | T033 | T033 (`PeopleFixtureExportTests`) |
| SC-001 personnes et nombres exacts | T005, T009 | T009, T016 |
| SC-002 une photo une fois par nom | T008, T010 | T008 (P06, P08, P24) |
| SC-003 ligne = barre = grille | T013, T018 | T008, T016, T017 |
| SC-004 aucun échec présenté comme absence | T007, T010, T023 | T007, T023 |
| SC-005 octets identiques | T013, T014 | T008, T009, T029 |
| SC-006 relancement 0 relecture | T014 | T009, T016 |
| SC-007 relecture unique depuis la 005 | T014, T032 | T008, T029, T032 |
| SC-008 un seul état de portée | T018, T031 | T029 |
| SC-009 disposition (41 personnes, 41 noms) | T019, T025 | T021, T026 |
| SC-010 moins de 10 gestes, une commande | T033, T038 | essai de l'utilisateur (T039) |
| SC-011 aucune capacité sans fixture | T002, T037 | T037 (tableau H → V) |

Aucune exigence sans tâche. Aucune tâche de code sans exigence ou risque : T001 à T004 lèvent H1 à H4 ;
T004, T015, T022 sont des points d'arrêt ; T035 à T040 sont la clôture.

## Constitution

Voir `plan.md`, « Constitution Check » : les six principes passent. Points d'attention :

- **IV** : `src_person` s'écarte de l'étude (deux tables ; `evidence` devenu `region` ; `frame` omis) : consigné (`research.md`, section 11). (2026-12-02) Aucune géométrie n'est persistée : la « première coupe » est appliquée, rien n'est stocké « d'avance ».
- **VI** : l'essai T002 est un **constat sur données temporaires**, pas une validation de l'usage ; les fixtures prouvent la lecture de **ce qu'elles contiennent**, pas ce qu'écrit un outil ; la compatibilité avec les fichiers réels de digiKam n'est pas acquise.
- **Méthode de travail** : une slice, un usage essayable (retrouver par un nom), commit après validation manuelle, pas de push.

## Identité : verdict

**Deux sens du mot, à ne pas confondre.**

1. **Identité des photos** (`src_asset.id`, chemin) : la slice **ne la change pas** et n'y dépend pas. Les personnes sont **recalculées** d'après les fichiers : aucune appartenance de l'utilisateur à perdre, donc **aucune des limites I2 à I8 de la 005 ne s'applique** (un fichier remplacé sur place est simplement relu ; un fichier renommé ou déplacé redevient une photo nouvelle lue de zéro). Aucun blocage.
2. **Identité des personnes** : la slice **ne la résout pas** et le dit. Une « personne » est **un nom inscrit**. Deux individus de même nom sont réunis ; un individu sous deux orthographes est séparé. Aucune table, aucun identifiant, aucun vocabulaire de reconnaissance (FR-019, T027). La résolution d'identité (fusion, alias) est un geste de l'utilisateur **stocké dans `cull_`**, renvoyé à une slice ultérieure.

## Écarts et ambiguïtés relevés

| # | Constat | Traitement |
|---|---|---|
| 1 | Les URI d'espaces de noms ne sont pas dans le dépôt ; `docs/` ne les donne pas | écrits « de mémoire » dans le contrat ; **2026-12-02** : vérifiés par niveaux (`research.md`, 2 bis) : IPTC Extension **normatif** ; Microsoft (préfixes) normatif, URI confirmés par ExifTool ; MWG et `stArea` confirmés par ExifTool et Exiv2, **spécification MWG non obtenue** |
| 2 | L'étude dit « section absente sans donnée » ; la slice la garde toujours présente | écart consigné (`research.md`, section 11) ; justifié par la distinction « rien d'inscrit » / « lecture impossible » |
| 3 | `src_person` de l'étude : une table ; ici deux | écart consigné ; `src_person_read` porte l'état par photo |
| 4 | « Rapprocher MWG et Microsoft par nom et recouvrement » (étude) | non fait : comptage par nom, une fois par photo (suffit pour retrouver) |
| 5 | La relecture unique après mise à jour relit **toute** la bibliothèque : coût **non mesuré**, proportionnel à la taille | annoncé (FR-013, SC-007, texte de progression) ; non bloquant |
| 6 | `writeKeywordRead` est appelé par des tests existants qui attendent « plus rien à lire » | `people == nil` ne marque pas la photo comme lue : ces tests sont **repérés et justifiés** à T008, pas ajustés pour passer |
| 7 | `memberPhotoIDs` (005) signifie « collection manuelle » dans plusieurs gardes | état **séparé** `personPhotoIDs` ; transitions testées (T029) |
| 8 | Une région valide mais **vide** (`RegionList` vide) | pas « non interprétée » : aucune personne, sans réserve (extracteur, T006) |
| 9 | (2026-12-02) « GIF et WebP : seuls les sidecars sont lus » : sans nom de sidecar ils ne sont pas comptés dans la limite de bibliothèque | consigné dans l'infobulle ; sinon une bibliothèque de GIF affichera une limite permanente |
| 13 | (2026-12-02) HEIC : le nom MWG est perdu par ImageIO ; HEIF : aucun encodeur indépendant | limitation « Lecture des noms de personnes potentiellement incomplète », noms des autres sources conservés ; HEIF = **fixture adaptée seulement**, non présenté comme vérifié |
| 10 | `PersonInImage` peut ne pas être lisible à plat | T002 le teste ; si non : coupe 4, sans effet sur le reste |
| 11 | Le nom du même individu en mot-clé **et** en personne (digiKam) | deux informations distinctes ; la photo est dans les deux vues ; aucune déduplication |
| 12 | Aucune donnée réelle n'est ouverte : on ne sait pas si l'utilisateur **a** des personnes dans ses photos | la slice est **validée sur fixtures** ; l'étape de vérification réelle (`docs/03-plan.md`, section 5) reste **à demander** |

## Décisions prises à la place de l'utilisateur (non bloquantes, renversables à la revue)

Voir `research.md`, section 12 (onze choix, dont : une personne = une forme de comparaison de nom ; relecture
unique ; ~~géométrie conservée sans usage~~ (abandonné le 2026-12-02 : aucune géométrie persistée) ; section toujours présente ; vue exclusive ; avatar neutre ; aucune
branche de mots-clés).

## Blocages

**Aucun avant l'implémentation.** **Un seul blocage possible, conditionnel** : si l'essai T002 conclut qu'**aucune voie ImageIO** ne
rend les structures d'un XMP embarqué (issue C), l'utilisateur choisit, **à T004 et avec le tableau sous les yeux** : un lecteur d'APP1 JPEG (JPEG
seulement), ou des sidecars seuls (006a). Défaut sans réponse : sidecars seuls. Les issues A et B ne posent aucune question.

## Ce qui reste à faire avant le premier code

1. Revue de l'utilisateur de la spec, du plan et de ces choix (ceux de `research.md`, section 12).
2. T001 à T004 : l'essai borné, puis **l'arrêt** de T004.
3. Rien d'autre ne commence avant.
