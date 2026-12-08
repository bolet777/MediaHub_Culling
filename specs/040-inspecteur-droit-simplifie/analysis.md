# Analyse de cohérence — slice 040 (SpecKit `analyze`, lecture seule, puis corrections demandées)

Date : 2026-12-07. Artefacts relus : `spec.md`, `plan.md`, `research.md`, `data-model.md`, `tasks.md`, `quickstart.md`, `contracts/*`, `checklists/*`, constitution v2.10.0. L'analyse a été faite avant tout changement de code ; les constats ci-dessous ont été **corrigés dans les documents** le même jour sur demande.

## Constats

| ID | Catégorie | Gravité | Emplacement | Résumé | Traitement |
|---|---|---|---|---|---|
| I1 | Incohérence | CRITIQUE | spec Q3, § Tabulation, § Hors périmètre ; accessibilite.md ; research § 11 ; T036, T043 | Décisions, étoiles et gomme `focusable(false)` : inaccessibles au clavier et à VoiceOver (la focalisation n'était prévue que pour les menus) ; retour de focus non défini pour les contrôles retenus | Q3 remplacée ; FR-013 révisé ; nouveau [contracts/focus.md](contracts/focus.md) (F1–F10) ; T036, T043, T021 élargies ; ligne « Hors périmètre » retirée |
| I2 | Ambiguïté | HAUTE | spec US1, FR-007 ; entete-apercu.md ; T010, T011 | « Boîte de 300 × 184 pt » lue comme largeur fixe : débordement possible à un panneau étroit ou à un texte agrandi | Référence de disposition ; proportion 300 : 184 et largeur du contenu ; test à 280 pt |
| I3 | Sous-spécification | HAUTE | SC-001, T002, T045 | −30 % sans condition de comparaison, risque d'être obtenu en masquant des alertes | SC-001 : conditions identiques, 749 → ≤ 524 pt ([baseline.md](baseline.md)), jamais en masquant ni en réduisant ; résultat honnête consigné si non atteint |
| I4 | Incohérence | HAUTE | C-15, C-42 ; `armCoupleWriteReport` appelé par `decideGroup` | Le rapport d'écriture (état de la **note** du JPEG) est armé aussi par une décision de couple et affiché sous la note : un bilan de décision présenté comme statut de note | FR-033 ; C-15/C-42 ; `memberWriteReportCategory` ; « JPEG écrit » exige un fichier inchangé |
| I5 | Ambiguïté | MOYENNE | note.md, research § 10, correspondance § 9 | Menu de la note jamais vide avec une entrée inactive « Aucune action disponible » : information inutile | FR-034 : menu absent sans action ; texte retiré |
| I6 | Écart de comptage | MOYENNE | demande (« 80 correspondances ») ; correspondance.md | Le contrat compte **59 lignes** (identifiants C-01 à C-81, non contigus), pas 80 | Vérification par ligne pendant la réalisation ; écart rappelé dans `verification.md` |
| I7 | Incohérence | HAUTE | note.md S7 ; `NoteCompactPresentation.resolveStatus` | « Écrite dans le fichier » sans regarder la fraîcheur (`stale` privé) | T007, T024, T027 (déjà planifiées) : `WrittenFileFreshness`, S7a / S7b |
| I8 | Couverture | MOYENNE | T002/T003 | Test de mesure « temporaire non conservé » : l'après ne serait pas comparable | Banc conservé, mêmes scènes avant et après |
| I9 | Duplication | BASSE | spec § Tabulation / Clarifications | Décision de focus écrite à deux endroits | Un seul renvoi à focus.md |

## Couverture

- Exigences FR-001 à FR-034 : chacune a au moins une tâche (FR-033, FR-034 rattachées à T025, T026, T028 et aux tests de catégorie de rapport) ; SC-001 à SC-008 ont une tâche de test (T045, T044, T041–T043, T047, T048).
- Tâches : 54, inchangées en nombre ; périmètre élargi pour T002, T003, T005, T008, T021, T025, T028, T036, T043, T045.
- Aucune tâche sans exigence ; aucune exigence sans tâche une fois I1 à I9 corrigés.

## Alignement constitution v2.10.0

- I (observer avant de décider), II (le fichier prime), IV (données non confondues, statuts honnêtes) : renforcés par I4 et I7.
- VI : pas de commit local avant validation humaine ; aucune installation, aucun push.
- Contrainte « aucune refonte des moteurs, extension de format ou modification des règles de synchronisation » : respectée ; `armCoupleWriteReport` reçoit une catégorie de **présentation**, les règles de synchronisation sont inchangées.

## Métriques

54 tâches, 59 lignes de correspondance, 34 FR, 8 SC, 9 constats (1 critique, 4 hauts, 3 moyens, 1 bas), 0 conflit avec la constitution.
