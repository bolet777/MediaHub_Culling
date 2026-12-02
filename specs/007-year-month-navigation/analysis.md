# Analyse de cohérence : 007-year-month-navigation

**Date**: 2026-12-02 | **Statut** : analyse faite **avant** implémentation, par relecture des documents et du code des slices 001 à 006 (`Catalog.swift`, `Photo.swift`, `MediaHubCullingApp.swift`, `LibraryWindow.swift`, `CollectionSidebar.swift`, `Discovery.swift`). Rien n'a été exécuté.

Documents : `spec.md`, `plan.md`, `research.md`, `data-model.md`, `contracts/periodes-barre-laterale.md`, `contracts/vue-exclusive.md`, `quickstart.md`, `tasks.md`, `checklists/requirements.md`.

## Couverture des exigences

| Exigence | Tâches | Preuve prévue |
|---|---|---|
| FR-001 chemins seuls, aucun disque | T005, T010, T019 | I8 : écritures et fichiers comptés ; navigation après déplacement du dossier |
| FR-002 formes reconnues | T003, T005 | table de `research.md`, section 2 |
| FR-003 classement total | T004, T005 | invariants 1 à 7, listes fixes et aléatoires |
| FR-004 sous-dossiers | T004, T010 | `2024/03/Export/Retouchees` : 3 photos comptées en mars |
| FR-005 aucune photo masquée | T016, T017 | « Sans mois » 2 + 2, « Hors structure » 5 |
| FR-006 compteurs cohérents, provisoires | T004, T010, T016, T018 | sommes ; « … » pendant la découverte |
| FR-007 arbre repliable, ordre, libellés | T010, T013, T014, T023 | années décroissantes, mois croissants ; libellés fixes ; chevrons |
| FR-008 pas d'arbre sans année | T004, T016, T017 | `hasRecognizedYear` |
| FR-009 vue exacte, sélection, clavier | T010, T011, T015 | ligne = barre = grille ; sélection conservée ou vidée |
| FR-010 barre, retour (bouton et ligne) | T010, T014 | sortie des deux façons ; filtre seul non touché |
| FR-011 une vue, une logique | T002, T007 à T009, T021, T022 | huit transitions ; assertions existantes inchangées |
| FR-012 changement de bibliothèque | T010, T012 | période et arbre remis à zéro |
| FR-013 actualisation | T018, T020 | nouveau mois, période vide qui reste |
| FR-014 catalogue / volume | T019, T020, T023 | bibliothèque `missing` ; « D'après le catalogue » |
| FR-015 relancement | T019 | nouveau modèle, même catalogue |
| FR-016 aucune écriture, aucune table | T004, T010, T021 | schéma `v1` à `v6` ; empreintes de tables et de dossier |
| FR-017 identité inchangée | T021 (décisions identiques), `research.md` section 1 | aucune tâche de code d'identité |
| FR-018 accessibilité, disposition | T010, T013, T023 | libellés ; tests hors écran |
| FR-019 vocabulaire | T010 | aucune occurrence de « prise le », « daté » |
| SC-001 à SC-003 | T004, T010, T016 | nombres exacts ; sommes |
| SC-004 volume déplacé | T019 | navigation après déplacement |
| SC-005 empreinte et tables | T010, T021 | comparaison avant et après |
| SC-006 actualisation | T018 | 33 photos, 2024 à 14, 2025 à 1 |
| SC-007 tests existants inchangés | T009, T022 | `git diff --stat -- Tests/` : fichiers ajoutés seulement |
| SC-008 mesure | T006 | durées consignées, sans assertion |
| SC-009 cinq contrôles manuels | T029, T030 | `quickstart.md` |

Aucune exigence sans tâche ; aucune tâche sans exigence ou risque (T001, T002, T028, T029 sont de préparation et de livraison).

## Constats et décisions de cohérence

| # | Constat | Résolution |
|---|---|---|
| A1 | `docs/02-architecture.md` (section 5) dit « chaque racine se déplie en années et mois » ; la slice ne déplie que la bibliothèque **affichée**. | Écart **signalé** (`plan.md`, Constitution Check ; `research.md`, section 4) ; consigné dans `docs/` seulement à la clôture (T031), après validation. |
| A2 | Cliquer la ligne de la bibliothèque déjà affichée **quitte déjà** une collection ou une personne (`SidebarView`, `leaveCollection()`). Une première rédaction n'offrait que le bouton de la barre. | `spec.md` FR-010 et `contracts/periodes-barre-laterale.md` ajoutent la période à ce geste ; `research.md` D6 ; la surbrillance de la ligne tient compte de `activePeriod` (T012, T014). Un simple filtre reste non touché par ce clic, comme aujourd'hui. |
| A3 | La période doit se calculer **sans requête** : `AppModel.photos` contient déjà toutes les photos de la bibliothèque affichée, dans l'ordre de la bibliothèque. | Index en mémoire (`data-model.md`) ; aucune observation de plus ; aucun `Catalog` modifié. |
| A4 | Les nombres du catalogue **ne diminuent pas** sur une lecture partielle (`removePhotos` après découverte complète seulement) : ils ne disent pas ce que le disque contient. | `research.md`, section 3 ; texte « d'après le catalogue » ; jamais « présentes » ; même écart que l'en-tête, accepté depuis la 001. |
| A5 | `clearKeywordFilter()` a un retour anticipé qui ne remet pas `activeCollectionID` quand rien n'est actif ; `leaveCollection()` ne regarde que la collection et la personne. | T002 caractérise les deux **avant** la mise en commun ; T007 garde le comportement ; la période s'ajoute à la condition de `leaveCollection()` (T012). |
| A6 | Une première liste de tâches mettait la mesure de performance avant le code qu'elle mesure. | `tasks.md` : T006 **après** T005 ; la décision de repli est prise **avant** T012. |
| A7 | Le quickstart parlait d'une vue « mot-clé ou personne » à l'étape 4, mais les images de démonstration n'ont ni mot-clé ni personne. | Étape 4 réécrite avec une **collection manuelle** (créée par l'utilisateur) ; les vues mot-clé et personne sont couvertes par T021. |
| A8 | `spec.md`, US4 scénario 3 évoquait le retrait d'une photo d'une collection manuelle *dans* une période (geste qui n'existe pas dans une période). | Retiré ; il reste la décision (`P` `R` `X` `U`). |
| A9 | Années : `1080` et `2160` (hauteurs vidéo) sont des noms de dossiers courants. | **Décidé par l'utilisateur (2026-12-02)** : années `0001` à `9999`, pas de borne historique ; `1080` et `2160` **sont** des années (classement par nom de dossier). Testé par T003 et la fixture (`2160` et `1080` apparaissent dans l'arbre). |
| A10 | Les formes réelles des dossiers de l'utilisateur ne sont pas connues. | Règle stricte et unique, un seul fichier ; déclaré (`research.md`, section 13) ; non bloquant. |

## Points ouverts (aucun n'est bloquant)

Défauts proposés, à relire, dans `research.md`, section 12 : **D1** années décroissantes (validé), **D2** arbre de la bibliothèque affichée, **D3** années `0001` à `9999` (validé), **D4** mois strict, **D5** période non conservée au relancement, **D6** retour par la barre **et** par la ligne de la bibliothèque. Chacun se change dans un seul endroit ; aucun ne demande de table ni de migration.

## Risques résiduels

La mise en commun de la logique de vue est le seul travail qui peut casser une slice existante : elle est encadrée par T002 (filet vert d'abord), T009 (suite complète, aucune assertion modifiée) et la règle d'arrêt (`contracts/vue-exclusive.md`, section 5). La mesure de performance n'est pas faite (T006). La disposition réelle n'est pas vue (T023, puis l'utilisateur).
