# Tasks : 047 — UX zone d'état recherche

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Statut slice** : **Implémentée (2026-12-11)** — essai manuel utilisateur restant (T062).

**Format** : `[ID] [P?] [Story] Description — Preuve`

## Phase 0 : Spec (fait)

- [x] **T000** Spec, research, contrats, checklists, maquettes — 2026-12-11

## Phase 1 : Textes

- [x] **T010** [P] [US1] Mettre à jour `ContentSearchText` selon [contracts/interface.md](contracts/interface.md) — V-047-13 textes
- [x] **T011** [P] Adapter `ContentSearchTextTests` + forbidden words — FR-047-03

## Phase 2 : Présentation pure

- [x] **T020** [US1] Créer `ContentSearchStatusLineModel` + `make` — [data-model.md](data-model.md)
- [x] **T021** [US1] `ContentSearchStatusLinePresentationTests` V-047-01…13 — [validation.md](contracts/validation.md)
- [x] **T022** [US2] Tests croisés P1a + weak (V-047-08) — 046 non-régression

## Phase 3 : UI ligne et bandeaux

- [x] **T030** [US1] Vue `ContentSearchStatusLine` ; remplacer corps `ContentSearchResultHeader` — SC-047-01
- [x] **T031** [US2] Bandeau erreur / modèle bloquant remplace zone — V-047-09,10
- [x] **T032** [US1] Intégrer pastille sur même `HStack` (refactor `FilterChips` / header) — maquette spec
- [x] **T033** [P] [US1] `ContentSearchStatusLineLayoutTests` V-047-20…22 — hauteur

## Phase 4 : Détails, limites, pagination

- [x] **T040** [US3] Popover Détails + suppression sheet — V-047-01 actions
- [x] **T041** [US3] ⓘ Limites dans `FilterSearchField` ; retirer bouton zone — V-047-23
- [x] **T042** [US4] Pied grille « Afficher 200 de plus » — V-047-07 comportement 046

## Phase 5 : Migration & réglages

- [x] **T050** [US2] Retirer bannière migration `LibraryWindow` ; indicateur Réglages (Q-047-2) — FR-047-06

## Phase 6 : Finition

- [x] **T060** Réexécuter suites [validation.md](contracts/validation.md) §3
- [x] **T061** Mettre à jour `tests/README.md` (nouvelles suites)
- [ ] **T062** [P] Essai manuel [checklists/essai-manuel.md](checklists/essai-manuel.md)

## Dépendances

```
T010 ─┬─> T020 ─> T021,T022 ─> T030 ─> T033
      └─> T011
T030 ─> T040, T041, T042
T050 indépendant après T030
T060 après tout
```