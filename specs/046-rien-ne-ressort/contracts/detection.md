# Contrat : détection « rien ne ressort nettement »

Hérite du classement [042 classement](../../042-recherche-par-contenu/contracts/classement.md) : scores produit scalaire, norme 1, **jamais publiés**.

## Entrées

| Entrée | Source |
|--------|--------|
| `scoresDescending` | `RankedEntry.score` pour les entrées classées, ordre de rang 1…k |
| `E` | `CoverageReport.eligible` |
| `T` | `CoverageReport.entriesInView` |
| `k` | `scoresDescending.count` (= `min(E, 200)` si balayage standard) |

## Sortie

`ContentMatchStrength` : `clear` ou `weak`.

## Garde couverture (prioritaire)

Si `E == 0` : ne pas évaluer ; UI = refus / panneau 042.

Si `E > 0` et `Double(E) / Double(T) < ContentWeakMatchPolicy.minimumEligibleShareForWeakBanner` (défaut **0,20**) :

- Évaluer quand même `ContentMatchStrength` **pour journalisation opt-in** ;
- **Interdire** l’usage du verdict `weak` pour le bandeau utilisateur (forcer présentation couverture).

## Règle produit (forme — constantes dans `ContentWeakMatchPolicy`)

**Production (provisoire 2026-12-11, PORTE T004)** — règle **C-S en cosinus** (sans `logit_scale` / `logit_bias` dans l’app) :

- `weak` ⇔ `s₁ < τ_abs` où `τ_abs` = `absoluteBestScoreThreshold` (τ_s provisoire **0,085**).
- **Mémoire calibration** : `p₁ = σ(exp(logit_scale)·s₁ + logit_bias)` ; comme σ est croissante, `p₁ < τ_p` ⇔ `s₁ < τ_s` pour un τ_s équivalent ([outils/calibration-sigmoid-msiglip.md](../outils/calibration-sigmoid-msiglip.md)).

**Écartées pour production** (détail [research.md](../research.md)) : **C-H1** (plateaux plage/neige), **C-Z**, **C-ZH**.

**Historique mesure** (non branché) :

1. C-H1 : `weak` ⇔ `(s₁ < τ_abs) OU (E ≥ 10 et s₁ − s₁₀ < τ_gap)`.
2. C-H2 : même avec `ET`.

## Constantes

| Nom | Rôle | Origine |
|-----|------|---------|
| `τ_abs` (τ_s) | Seuil absolu sur s₁ | **0,085 provisoire** (≈ p₁≈0,03) — [measures.md](../measures.md) M4 |
| `τ_gap` | Seuil sur s₁−s₁₀ | Opt-in seulement (C-H1 non retenu) |
| `calibrationRevision` | Chaîne | `046-provisoire-2026-12-11` — à revalider Librairie_Amateur |

**Interdit** : exposer τ_abs ou τ_gap dans l’interface.

## Candidats de mesure (hors production directe)

Les règles C-A1…C-H2 de [research.md](../research.md) sont exécutées en opt-in pour comparaison FPR/FNR ; une seule forme est branchée en production.

### C-Z — score normalisé par requête (outillage)

Sur la vue courante, après balayage **complet** des entrées éligibles (tous les scores servis, pas seulement le top-200) :

- μ_q, σ_q = moyenne et écart-type **population** de la distribution des cosinus sur E.
- z₁ = (s₁ − μ_q) / σ_q (idem z₁₀ au rang 10).

**Faible** (forme mesure) : z₁ < τ_z ; variante **C-ZH** : z₁ < τ_z **OU** (E ≥ 10 et z₁ − z₁₀ < τ_z_gap).

### C-S — probabilité SigLIP (outillage)

Cosinus s₁ (vecteurs L2, même espace que le checkpoint `8952a4e…`) :

```
p₁ = σ( exp(logit_scale) × s₁ + logit_bias )
```

Constantes et provenance : [outils/calibration-sigmoid-msiglip.md](../outils/calibration-sigmoid-msiglip.md). Le rang reste celui du cosinus ; p₁ sert aux seuils opt-in τ_p.

**Faible** : p₁ < τ_p.

## Journalisation debug (opt-in)

Variable proposée : `MEDIAHUB_WEAK_MATCH_DEBUG=1` → une ligne par requête : requête tronquée, s₁, s₁₀, verdict, E, T. Jamais activé par défaut.

## Équivalence tests

Pour un tableau de scores injecté et (E,T) fixés, `evaluate` est **déterministe** et indépendant du corpus réel.