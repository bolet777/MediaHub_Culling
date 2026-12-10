# Contrat : État d'analyse (présentation)

## États asset (inchangés 041)

Voir [041 etats-analyse](../041-indexation-semantique-locale-persistante/contracts/etats-analyse.md).

**Ajout slice 044** : recovery après quit garantit `inProgress` → `pending`.

## États UI agrégés (mode Contenu)

Un **seul** bloc principal (`primaryStatusLine`) par écran ; boutons d’action à droite ou sous le bloc.

| ID | État | Libellé principal (modèle) | Actions |
|----|------|---------------------------|---------|
| S0 | Modèle indisponible | « Modèle de recherche non prêt. » | Lien réglages/import |
| S1 | Bibliothèque hors ligne | « Bibliothèque indisponible — analyse impossible. » | — |
| S2 | Non lancée | « Analyse non lancée — **N** photos restantes. » | Analyser ; Pause désactivée |
| S3 | En cours | « Analyse en cours — **X** sur **N**. **~durée** restantes. » (durée optionnelle) | Pause ; Annuler |
| S4 | En pause (utilisateur) | « Analyse en pause — **X** sur **N**. » | Reprendre |
| S5 | Pause / ralenti système | « Analyse en pause — **raison**. » ou « Analyse ralentie — **raison**. » | Reprendre quand même |
| S6 | Terminée | « Analyse terminée — toutes les photos de cette vue sont prêtes. » | Ré-analyser si stale (Actualiser flux 042) |

**N** : entrées de vue éligibles sans vecteur v2 servable (inclut legacy v1, stale, pending).

## Interdictions d'affichage

- Pas simultané : « Seulement X % analysées » **et** « Analyse non lancée — N… ».
- Pas de ligne séparée « · N non analysées » si S2–S6 déjà affiché.
- Pas de pourcentage **et** compteur X/N redondants : choisir **X sur N** en priorité.

## Ligne d'état (header Contenu)

- Reprend le **même** texte que le bloc principal (troncature ellipses si besoin).
- Bouton pause/reprendre visible (icône + libellé accessibilité).

## Inspecteur / Détails

- Même état S0–S6 ; détail chiffré (éligibles, valid, échecs, legacy) reste dans le tableau Détails existant **sans** répéter le titre d’état.

## Mapping technique

```
presentation = f(
  semanticIndexingStatus,
  semanticAnalysisPolicy,
  modelReadiness,
  libraryState,
  coverage counts,
  systemThrottleReason,
  throughputETA
)
```

Tests : table-driven assertions sur `ContentSearchAnalysisPresentation`.