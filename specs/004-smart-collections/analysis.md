# Analyse de cohérence : 004-smart-collections

Relecture **croisée de la spec, du plan, des contrats, du modèle de données, des tâches et du
quickstart**, faite le 2026-12-01 par l'agent, sur les documents seulement (aucun code n'existe).
Ce n'est pas une validation de l'utilisateur.

## Couverture des exigences

| Exigence | Tâches | Tests / preuve |
|---|---|---|
| FR-001 commande offerte seulement avec un filtre actif, hors collection | T011, T013 | T008 (`canSaveCollection`) |
| FR-002 feuille : nom proposé, règle rappelée, annulable | T012 | T008 |
| FR-003 une seule règle, celle du filtre | T005, T006 | T004 |
| FR-004 nom unique, 1 à 80, message non modal | T005, T006, T012 | T004, T008 |
| FR-005 une bibliothèque par collection | T006, T011 | T004, T008 |
| FR-006 section, lignes, type lisible, accessibilité | T012, T014 | T010, T008 (textes), essai de l'utilisateur (rendu) |
| FR-007 aide sans collection | T012 | T010, T008 (texte) |
| FR-008 collection = filtre, barre « Collection : » | T011, T013 | T008, T009 |
| FR-009 quitter, remplacer, supprimer la collection active | T011, T014 | T008, T019 |
| FR-010 nombre = filtre, suit les fichiers, provisoire | T006, T017 | T004, T016 |
| FR-011 collection vide conservée | T017 | T016 |
| FR-012 persistance sans relecture | T006 | T004, T008 |
| FR-013 renommer, confirmer la suppression | T020 | T019 |
| FR-014 aucune décision, photo ni mot-clé touchés | T006 | T004, T019 (octets) |
| FR-015 règle non reconnue conservée | T005, T017 | T004, T016 |
| FR-016 aucun fichier écrit | toutes | T008, T019 (empreinte du dossier) |
| FR-017 échec du catalogue non modal | T011, T020 | T008, T019 |
| FR-018 clavier et VoiceOver | T012, T014, T020 | T002, T008, T009 ; VoiceOver non testable hors écran |
| FR-019 disposition inchangée | T012, T014 | T010 |
| SC-001 2 gestes, ligne attendue | T011 à T014 | T008 ; gestes comptés à l'essai (T027) |
| SC-002 collection = filtre | T011 | T008, T009 |
| SC-003 relancement, 0 relecture | T006, T011 | T008 |
| SC-004 8 → 7 | T017 | T016 |
| SC-005 octets identiques à la suppression | T006, T020 | T004, T019 |
| SC-006 une seule table | T006 | T004, `RelaunchTests` |
| SC-007 règle non reconnue, collection vide | T017 | T004, T016 |
| SC-008 disposition | T012 à T014 | T010 |
| SC-009 moins de 10 gestes, une commande | T022 | T022 (essai du script), T027 |

Aucune exigence sans tâche. Aucune tâche de code sans exigence ou risque : T001, T003, T007, T015,
T018, T021 sont des points d'arrêt ou de préparation ; T023 à T030 sont la clôture.

## Constitution

| Principe | Verdict |
|---|---|
| I | Passe : retrouver « Architecture » en un clic. |
| II | Passe : aucune dépendance ni intégration. |
| III | Passe : règle seule, aucune copie, aucune écriture de fichier (test d'empreinte). |
| IV | Passe : table `cull_`, séparée des `src_` ; une seule table ; `manual` réservé et justifié (plan, « Complexity Tracking »). |
| V | Passe : rien d'externe, observation hors thread principal. |
| VI | Passe : tests temporaires ; checklist manuelle courte distinguée des tests. |

Règle de commit (constitution 2.1.0) : T030, après validation de l'utilisateur ; pas de push.

## Écarts et ambiguïtés relevés

| # | Constat | Traitement |
|---|---|---|
| 1 | SC-001 annonçait 3 gestes pour 2 actions réelles. | Corrigé dans la spec : 2 gestes. |
| 2 | Cliquer la bibliothèque déjà affichée est sans effet aujourd'hui (`select(libraryID:)` rend la main) ; le contrat demande qu'il quitte la collection. | Chemin dédié `leaveCollection()` (plan, T011, T014) ; testé en T008. |
| 3 | Le nom proposé peut être déjà pris (plusieurs « Architecture » possibles dans les collections après création de variantes). | Pas de suffixe caché : la feuille s'ouvre avec ce nom et refuse à la confirmation (`research.md`, section 9). |
| 4 | Comportement réel de `.sheet` avec champ de texte, `contextMenu` et `confirmationDialog` sous macOS 14 dans `NavigationSplitView` non vérifié. | T002 avant l'interface ; alternative documentée si un élément ne tient pas. |
| 5 | Le nombre des collections est recalculé à chaque écriture de la lecture ; coût non mesuré. | Une seule observation, `removeDuplicates` ; risque noté, non mesuré (plan, `research.md` 5). |
| 6 | L'architecture prévoit des collections sur plusieurs bibliothèques et un champ `scope`. | Hors périmètre ; `library_id` sans clé étrangère, élargissement par migration (`research.md` 4). |
| 7 | Sort des collections au retrait d'une bibliothèque : la fonction n'existe pas. | Noté en hypothèse ; décision avec cette fonction. |
| 8 | `cull_collection` n'est pas recalculable, contrairement aux tables de la slice 003 : « effacer l'index » ne doit pas l'emporter. | Noté en `data-model.md` ; test T004 (la reconstruction de l'index des mots-clés laisse les collections). Ajouté à T004. |

## Décisions prises à la place de l'utilisateur (non bloquantes, renversables à la revue)

1. Découper en **deux slices** (intelligentes d'abord, manuelles ensuite) et renuméroter la suite.
2. Création **uniquement** depuis la barre de filtre, par une feuille de nom.
3. Suppression avec **confirmation**, sans annulation.
4. Section de barre latérale **sous** les bibliothèques, pour la bibliothèque affichée.
5. Une seule règle `file.tag` stockée sous la forme de l'architecture ; tout le reste « non reconnu ».
6. Un petit script de démonstration appelant les exports existants.

## Ce qui reste à faire avant le premier code

- La revue de l'utilisateur de ces documents (aucune question bloquante).
- Puis T002 et T003 (hypothèses d'interface et d'observation).
