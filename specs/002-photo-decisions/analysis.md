# Analyse de cohérence : 002-photo-decisions

Analyse en lecture seule de `spec.md`, `plan.md`, `tasks.md`, `data-model.md`,
`research.md`, `contracts/decisions-photo.md` et `quickstart.md`, contre la
constitution 2.0.0. Date : 2026-12-01. Elle a été écrite avant tout code ;
une mise à jour de fin d'implémentation figure en bas du document.

Une première passe a relevé cinq défauts de rédaction, corrigés avant ce
rapport (tâches T002 et T027 sans chemin de fichier ; test de la décision sur
une photo illisible ou indisponible (FR-018) absent ; jeton de focus placé dans
le test de grille alors qu'il relève du modèle ; garde « fenêtre principale
active » sans test ; vérification que la découverte reste inchangée (FR-016)
absente de T028). Les constats ci-dessous portent sur l'état final.

## Constats

| ID | Catégorie | Gravité | Lieu | Constat | Recommandation |
|---|---|---|---|---|---|
| A1 | Constitution (IV, « ne créer que ce qu'on utilise ») | MOYENNE (**résolu le 2026-12-01** : colonnes validées par l'utilisateur comme contexte de récupération, rôle documenté dans `data-model.md`) | `data-model.md` `Decision.libraryId`, `Decision.relativePath` ; `research.md` §2 | Deux colonnes sont écrites mais jamais lues par la slice. Elles se justifient par la récupération future des décisions d'une photo disparue, pas par un usage actuel. | À trancher à la revue : les garder (recommandé, sans elles une décision orpheline est irrécupérable) ou les retirer et accepter la perte. Aucune autre tâche ne change. |
| A2 | Incohérence assumée avec la slice 001 | MOYENNE | `spec.md` Edge Cases et Assumptions ; `research.md` §4 ; `quickstart.md` §8 | La règle de la slice 001 qui retire une photo disparue d'un dossier lisible n'est pas resserrée, contrairement à ce que 001 `research.md` §7 anticipait. Une photo décidée dont le fichier disparaît quitte la grille ; sa décision reste inerte. | Limite visible pour l'utilisateur, documentée en quatre endroits. À décider avec le rapprochement des fichiers. Pas bloquant. |
| A3 | Sous-spécification | MOYENNE | `spec.md` FR-007 ; `tasks.md` T009 | La règle « zone de saisie active » ne peut pas être éprouvée sur un vrai champ : la fenêtre n'en a aucun. Le test utilise un champ de substitution. | Rejouer la règle quand la recherche arrive ; noter la limite dans `verification.md` (T029). |
| A4 | Couverture | BASSE | `spec.md` FR-007 (application en arrière-plan) | Pas d'essai manuel pour l'application inactive, pour ne pas frapper de touches vers une autre application. Seule la garde « fenêtre principale active » est testée en isolation. | Limite à consigner dans `verification.md`. |
| A5 | Couverture | BASSE | `spec.md` FR-014 | « Aucun libellé ni symbole ne suggère une suppression » n'est vérifié que par la revue et l'essai manuel, plus un contrôle de code (T028) sur les appels de fichiers. Pas de test automatique de l'interface. | Acceptable : un test de libellés recopierait l'implémentation (principe VI). |
| A6 | Couverture | BASSE | `tasks.md` T025 | Le défilement vers la photo sélectionnée par l'avance automatique n'a pas de test automatique. | Vérifié à la main (`quickstart.md` §5). User Story 4 est retirable. |
| A7 | Décision par défaut | BASSE (**validé le 2026-12-01** : lettres `P`, `R`, `X`, `U`, croix pour Rejeter, case « suivante » visible et désactivée par défaut) | `spec.md` Assumptions ; `contracts/decisions-photo.md` | Les lettres `R` et `U` et la case « suivante » désactivée par défaut sont des choix de l'agent, non demandés par l'utilisateur. | À valider à la revue. Les changer ne modifie ni le plan ni les tâches. |
| A8 | Vocabulaire | BASSE | `spec.md` Assumptions ; `plan.md` Écarts | « Conserver » (utilisateur) contre « Garder » (maquette) et `keep` (étude). Documenté, pas une dérive. | Aucune. |
| A9 | Dépendance sur des essais manuels | BASSE | SC-001, SC-002 (partie relancement), SC-006 (panneau système) | Ces critères ne se prouvent qu'avec le vrai clavier de l'utilisateur. Les tests automatisés couvrent le modèle, le catalogue et la garde. | T030 : ne pas les déclarer vérifiés avant son retour. |

Aucun constat critique ni élevé.

## Couverture des exigences

| Exigence | Tâches | Remarque |
|---|---|---|
| FR-001 décider, modifier, revenir | T003, T012, T013, T014 | |
| FR-002 Sans décision distinct de À revoir | T003, T010, T014, T021 | |
| FR-003 une décision active | T003, T006 | clé primaire sur `Decision.photoId` |
| FR-004 réappliquer ne retire pas | T003 | |
| FR-005 actions visibles, raccourcis indiqués | T014, T016 | |
| FR-006 raccourcis `P`, `R`, `X`, `U` | T009, T011 | |
| FR-007 garde des raccourcis | T009, T011, T013 | voir A3, A4 |
| FR-008 photo au moment de l'action | T010, T012 | |
| FR-009 sélection, aperçu, décision | T010, T019 | |
| FR-010 indicateur de grille | T019, T020, T021 | |
| FR-011 persistance | T003, T006, T007, T017 | |
| FR-012 relecture sans effet | T003, T017 | |
| FR-013 aucune écriture externe | T003, T028 | |
| FR-014 Rejeter n'agit pas sur les fichiers | T014, T028 | voir A5 |
| FR-015 indépendance | T003 | |
| FR-016 identité réutilisée | T028, T003 | découverte inchangée vérifiée par `git diff` |
| FR-017 suite optionnelle | T022, T023, T024, T025 | |
| FR-018 toute photo, tout état | T003 | |
| FR-019 échec d'écriture | T010, T012 | |
| FR-020 tests temporaires, sans touches synthétiques | T001, T027 | |
| SC-001 | T030 (essai de l'utilisateur) | voir A9 |
| SC-002 | T003, T017, T030 | |
| SC-003 | T003 | |
| SC-004 | T003, T010 | |
| SC-005 | T003, T030 | |
| SC-006 | T009, T030 | |
| SC-007 | T003 | |
| SC-008 | T010 | |
| SC-009 | T004 | |

Champs contraints de `data-model.md` : `Decision.photoId` (T003, T006),
`Decision.value` (T003, T005, T006), `Decision.updatedAt` (T003, T006, T007),
`Decision.libraryId` (T006, T007), `Decision.relativePath` (T006, T007). Tous
cités par une tâche d'implémentation.

## Alignement avec la constitution

| Principe | Résultat |
|---|---|
| I. Trier et retrouver avant l'analyse | Conforme. Aucune analyse ni IA. |
| II. Application native et autonome | Conforme. Aucune dépendance ajoutée. |
| III. Originaux intacts | Conforme. FR-013, FR-014, T003, T028. |
| IV. Catalogue propre, décision manuelle jamais écrasée | Conforme. Pas de `CASCADE`, test de relecture. Voir A1. |
| V. Lectures externes, interface réactive | Conforme. Écriture d'une ligne, pas de lecture externe. |
| VI. Essais proportionnés | Conforme. Pas de touche synthétique, essai manuel de l'utilisateur distinct. |

## Tâches sans exigence

Aucune. T001, T002, T026 à T031 sont des tâches de préparation ou de clôture.

## Métriques

- Exigences fonctionnelles : 20. Critères de réussite : 9.
- Tâches : 31 (Setup 2, Foundational 6, US1 8, US2 2, US3 3, US4 4, Polish 6).
- Exigences couvertes par au moins une tâche : 20 sur 20. Critères : 9 sur 9, dont 3 dépendent d'un essai de l'utilisateur.
- Marqueurs `[NEEDS CLARIFICATION]` : 0.
- Constats critiques : 0. Élevés : 0. Moyens : 3. Bas : 6.

## Prochaine action

Aucun bloquant. Relire A1 (colonnes d'instantané) et A7 (lettres `R`, `U`, case
« suivante »), puis lancer l'implémentation avec `/speckit-implement`.

## Mise à jour de fin d'implémentation (2026-12-01)

Rien n'est réécrit plus haut ; cette section dit ce qui a changé.

- **A6** (défilement de l'avance automatique sans test) : **levé**. `DecisionGridTests` vérifie que la grille défile jusqu'à la nouvelle sélection, sans défilement inutile quand la suivante est visible. Le test a échoué avec `scrollToItems(.nearestVerticalEdge)` et passe avec `scrollToVisible`.
- **A9** (critères qui dépendent d'essais de l'utilisateur) : **levé le 2026-12-01** par ses essais à la main : cinq contrôles de la User Story 1, puis la checklist finale (pastilles, avance, défilement, persistance, fichiers inchangés). Le rendu de la bannière d'erreur et VoiceOver restent non essayés (`verification.md`, sections 3 et 4).
- **A2** (identité) : précisée. Deux cas voisins ont des effets opposés : fichier **remplacé sur place** (décision conservée) et fichier **vu absent puis recréé** (décision non retrouvée). Voir `research.md` section 4 et `verification.md` section 6. L'identité durable n'est **pas résolue**.
- **A10** (BASSE, **résolu le 2026-12-01**) : FR-019 demande de signaler une erreur d'écriture « sans bloquer la fenêtre ». L'alerte (OK obligatoire, raccourcis suspendus) a été remplacée par une bannière non modale (`research.md`, section 10). Testé ; libellés d'accessibilité à voir à la main.
- **A11** (BASSE, **résolu le 2026-12-01**) : l'avance avec une décision déjà enregistrée à l'identique est **validée par l'utilisateur** : on avance sans réécrire. « Sans décision » n'avance jamais. Documenté (`spec.md`, `contracts`), testé.
- **A12** (BASSE, **corrigé le 2026-12-01, validé à la main le même jour**) : le défilement aux flèches ne gardait pas la sélection visible dans la fenêtre d'essai (143 échecs reproduits par `GridScrollTests`). Corrigé par `scrollToVisible`. Le test est hors écran et ne remplace pas l'essai de la vraie fenêtre, que l'utilisateur a fait le 2026-12-01 (contrôle 3 de la checklist finale).
- **Tâches** : T001 à T036 faites, T030 et T031 comprises (clôture du 2026-12-01).
