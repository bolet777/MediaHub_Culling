# Contrat : validation (matrice de preuves) — slice 046

Chaque ligne est une preuve **automatisée avec doubles** sauf mention. Tâches : [tasks.md](../tasks.md).

| ID | Garantie | Preuve | FR / US |
|---|---|---|---|
| V-46-01 | Politique pure : plateau négatif → `weak` ; pic net → `clear` | `ContentWeakMatchPolicyTests` | FR-001 |
| V-46-02 | E/T < 0,20 ⇒ bandeau faible **non** présenté (modèle UI) | `ContentSearchWeakMatchModelTests` | FR-003, US2 |
| V-46-03 | E/T ≥ 0,20 et `weak` ⇒ texte bandeau exact (sans mots interdits) | `ContentSearchWeakMatchTextTests` | FR-006, FR-007 |
| V-46-04 | « Afficher quand même » retire atténuation, ordre inchangé | `ContentSearchWeakMatchModelTests` | FR-004, US1 |
| V-46-05 | « Afficher 200 de plus » étend visibleCount sans changer rangs 1…n | `ContentSearchWeakMatchGridTests` | FR-005, US3 |
| V-46-06 | Classement 042 inchangé : toujours 200 scores max en balayage initial ; aucune entrée filtrée retirée | `ContentRankingTests` régression + test dédié si besoin | FR-002 |
| V-46-07 | Résultat périmé / génération : verdict ne remplace pas un résultat plus récent | `ContentSearchControllerTests` étendu | FR-001 |
| V-46-08 | Aucune écriture photos / `cull_*` / `src_*` / `ai_*` | `ContentSearchNoWriteTests` étendu | FR-008 |
| V-46-09 | Constantes `τ_*` égales à measures.md validé (révision figée) | Test snapshot constantes + doc measures | FR-010 |
| V-46-10 | Mesure opt-in : distributions + FPR/FNR par règle | `ContentWeakMatchMeasuresOptInTests` (**opt-in**) | US5, SC-001/002 |

## Mutations ciblées (copie jetable)

| ID | Mutation | Détectée par |
|---|---|---|
| M-46-1 | Forcer `clear` quand scores plats | V-46-01 |
| M-46-2 | Afficher bandeau quand E/T < 20 % | V-46-02 |
| M-46-3 | Publier un score dans l’UI | V-46-03 / `ContentSearchTextTests` 042 |

## Essais hors suite automatisée

- VoiceOver bandeau / boutons.
- Rendu atténuation sur vraie fenêtre.
- Campagne Librairie_Amateur **entièrement analysée** + validation manuelle des étiquettes JSON.
- Qualité subjective requêtes françaises ambiguës.

## Dépendances 042

Les preuves V-13 à V-21 de la 042 restent vertes sans modification de sémantique de classement (coupe 200, pas de score UI).