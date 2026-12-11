# Plan d’implémentation : Dire quand rien ne ressort

**Branch** : `046-rien-ne-ressort`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-10

## Résumé technique

Ajouter une **politique pure** `ContentWeakMatchPolicy` consommant les scores déjà calculés par `ContentRanking`, étendre la **publication** `ContentSearchState` et la **présentation** (bandeau, atténuation, boutons), sans toucher au modèle ni aux vecteurs. **Étalonner** τ_abs / τ_gap via tests opt-in et [measures.md](measures.md) **avant** de figer les constantes. Livrer « Afficher 200 de plus » comme extension de fenêtre sur le même ordre de rangs.

## Contexte technique

| Élément | Choix |
|---------|--------|
| Classement existant | `CullingMedia/ContentRanking.swift`, `ExactScan` |
| UI recherche | `MediaHubCulling/ContentSearch*.swift`, `FilterBar`, grille |
| Scores | `RankedEntry.score` — jamais exposés UI |
| Espace | v2 uniquement pour mesures d’étalonnage (043) |
| Tests | Doubles scores ; opt-in bibliothèque réelle |
| Couverture analyse | Présentation 044 — hiérarchie des messages |

**Dépendances** : 042 (classement, coupe, textes), 043 (v2), 044 (couverture, auto-analyse), 045 (modèle prêt).

## Vérification constitution

| Principe | Conformité |
|----------|------------|
| I — Résultat visible | L’utilisateur comprend quand rien ne ressort nettement |
| III — Originaux intacts | Lecture seule ; pas de nouveau schéma écriture |
| V — Essais | Doubles par défaut ; opt-in pour mesures |
| VI — Accord photos réelles | Étiquettes `MEDIAHUB_REAL_LIBRARY_LABELS` validées par Cyril avant seuil figé |

Aucun amendement prévu.

## Structure des changements (implémentation future)

```
Sources/CullingMedia/
  ContentWeakMatchPolicy.swift      # évaluation pure + constantes calibrées
Sources/MediaHubCulling/
  ContentSearchController.swift     # attache matchStrength au résultat
  ContentSearchText.swift           # bandeau + boutons (mots permis)
  FilterBar / grille                # atténuation, Afficher 200 de plus
Tests/CullingMediaTests/
  ContentWeakMatchPolicyTests.swift
  ContentWeakMatchMeasuresOptInTests.swift   # opt-in
Tests/MediaHubCullingTests/
  ContentSearchWeakMatchModelTests.swift
  ContentSearchWeakMatchTextTests.swift
  ContentSearchWeakMatchGridTests.swift
specs/046-rien-ne-ressort/measures.md
```

## Phases

1. **Mesures (PORTE)** — protocole opt-in, jeu de requêtes, measures.md rempli ; validation étiquettes Cyril ; **pas de τ_abs/τ_gap en prod avant**.
2. **Politique** — `ContentWeakMatchPolicy` avec constantes temporaires conservatrices + tests injectés.
3. **Intégration classement** — évaluer après `rank`, passer au contrôleur.
4. **Présentation** — bandeau, atténuation, « Afficher quand même », hiérarchie E/T < 20 %.
5. **Pagination UI** — « Afficher 200 de plus ».
6. **Validation** — matrice [contracts/validation.md](contracts/validation.md) ; essai manuel checklist.

## Risques plan

| Risque | Mitigation |
|--------|------------|
| Seuil deviné sans Librairie complète | PORTE + deux bibliothèques dans research |
| Conflit textes 044 / 046 | [contracts/interface.md](contracts/interface.md) hiérarchie |
| Performance « 200 de plus » | Réutiliser vecteur de rangs ; pas de second balayage complet si k suffit |
| Trop de bandeaux | C-H2 ou ajustement post-measures |

## Ordre impératif

**Mesures (et validation étiquettes) avant code de production des constantes.** L’UI peut être développée avec seuils provisoires derrière flag de test ou valeurs extrêmes qui ne passent pas les tests de non-régression jusqu’à la PORTE.