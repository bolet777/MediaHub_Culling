# Modèle de données — slice 046

**Scope** : états de session recherche et politique pure ; **aucune** table SQLite nouvelle ; **aucune** persistance des verdicts « faible ».

## `ContentMatchStrength`

Verdict dérivé des scores du classement courant (mémoire seulement).

```
enum ContentMatchStrength: Equatable, Sendable {
  case clear    // la proximité en tête est distinguée — pas de bandeau
  case weak     // rien ne ressort nettement — bandeau + atténuation par défaut
}
```

**Invariant** : calculé **après** `ContentRanking.rank`, **avant** publication UI ; jamais sérialisé dans `ai_` ni `cull_*`.

## `ContentWeakMatchPolicy` (constante, testée)

Entrée : scores ordonnés `s[0…k-1]` (k = nombre d’entrées classées retournées, ≤ 200), `eligibleCount E`, `entriesInView T`.

| Champ / API | Description |
|-------------|-------------|
| `evaluate(scores:eligibleInView:entriesInView:) -> ContentMatchStrength` | Fonction pure |
| `minimumEligibleShareForWeakBanner` | `0.20` — E/T requis pour autoriser le bandeau faible |
| `minimumEligibleForRelativeGap` | `10` — en dessous, repli absolu seul |
| `absoluteBestScoreThreshold` | `τ_abs` — **placeholder** jusqu’à measures.md |
| `relativeTop10GapThreshold` | `τ_gap` — **placeholder** jusqu’à measures.md |

Versionnement : si les constantes changent après nouvelle campagne de mesure, incrémenter `ContentWeakMatchPolicy.calibrationRevision` (entier) pour tests de non-régression documentés.

## `ContentSearchDisplayWindow`

Fenêtre d’affichage au-delà du cut interne de balayage.

| Champ | Description |
|-------|-------------|
| `rankedLimit` | Toujours `SearchCut.limit` (200) pour le **premier** affichage |
| `visibleCount` | Entrées réellement listées dans la grille (200, 400, … ≤ E) |
| `canShowMore` | `visibleCount < min(E, hardCap)` — hardCap = E ou plafond produit futur |

« Afficher 200 de plus » incrémente `visibleCount` de 200 sans recalculer les rangs 1…visibleCount.

## Extension `ContentSearchState.result`

Aujourd’hui : `result(query:coverage:newlyAnalyzedSinceQuery:)`.

**Proposition** :

```
case result(
  query: ContentQuery,
  coverage: CoverageReport,
  matchStrength: ContentMatchStrength,
  newlyAnalyzedSinceQuery: Int,
  showDespiteWeakMatch: Bool   // true après « Afficher quand même »
)
```

`showDespiteWeakMatch` remis à `false` à chaque nouvelle requête ou « Actualiser ».

## `ContentSearchWeakMatchPresentation` (dérivé UI)

| Entrée | Sortie |
|--------|--------|
| `matchStrength`, `coverage`, `showDespiteWeakMatch`, état analyse 044 | `bannerText?`, `gridDimmed: Bool`, `showDespiteWeakMatchButton: Bool` |

Règles :

1. Si E/T < `minimumEligibleShareForWeakBanner` ⇒ pas de `bannerText` « rien ne ressort ».
2. Si `weak` et couverture OK ⇒ bannière + `gridDimmed = !showDespiteWeakMatch`.
3. Si `clear` ⇒ pas de bannière faible.

## `WeakMatchMeasureRow` (opt-in, rapport seulement)

Structure de ligne pour measures.md / journal opt-in — non persistée en app.

| Champ | Type |
|-------|------|
| `query` | String |
| `labelKind` | `positive` / `negative` / `ambiguous` |
| `s1,s10,s50,s200,median,stdev` | Double |
| `verdicts` | `[RuleID: Bool]` |
| `expectedWeak` | Bool? (depuis étiquettes) |

## Entités existantes (inchangées)

- `RankedEntry.score` — interne, déjà présent.
- `CoverageReport` — T, E, shown, ineligible.
- `SearchCut.limit` — 200.

## Invariants

1. Aucune photo n’est retirée du classement lorsque `weak`.
2. `E + Σ ineligible = T` reste vrai (042).
3. Couverture faible **prime** sur `weak` pour le message principal.
4. Aucune écriture fichier photo / sidecar / `.mediahub/`.