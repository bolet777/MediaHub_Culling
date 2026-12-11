# Contrat : interface « rien ne ressort »

Étend [interface 042](../../042-recherche-par-contenu/contracts/interface.md) et s’articule avec l’état analyse [044](../../044-analyse-arriere-plan/contracts/etat-analyse.md).

## 1. Hiérarchie des messages (en-tête + bandeau)

Ordre de lecture (accessibilité : un résumé si possible, sinon bandeau après ligne principale) :

| Priorité | Condition | Contenu |
|----------|-----------|---------|
| P0 | E = 0 | États 042 existants (pas de bandeau faible) |
| P1 | E/T < 20 % | **Couverture analyse** : « Seulement {pct} % des photos de cette vue sont analysées pour la recherche par contenu. » + action analyse / « Actualiser » selon 044. **Pas** de phrase « aucune photo ne ressort ». |
| P2 | E/T ≥ 20 % et `matchStrength == weak` | Bandeau § 2 |
| P3 | Toujours en recherche active | Ligne proximité / comptage 042 (200 plus proches, analysées sur T, etc.) |

## 2. Bandeau résultat faible

Visible seulement si P2.

| Élément | Règle |
|---------|--------|
| Titre / message | « Aucune photo ne ressort nettement pour cette requête. » (BQ-046-2) |
| Sous-texte | « Les photos ci-dessous sont les plus proches de votre description. » (optionnel, une ligne) |
| Bouton | « Afficher quand même » — retire l’atténuation ; ne modifie pas le classement |
| Accessibilité bouton | `accessibilityLabel` : « Afficher quand même les photos les plus proches. » |
| Accessibilité bandeau | `accessibilityLabel` = message principal + sous-texte si présent |

**Mots** : respecter liste permise / interdite 042 § 8.

## 3. Grille atténuée

| État | Apparence | Interaction |
|------|-----------|-------------|
| `weak` et pas `showDespiteWeakMatch` | Opacité réduite (~55 %), pas de masquage | Sélection, flèches, P/R/X/U, ⌘A inchangés |
| Après « Afficher quand même » | Opacité normale | — |
| `clear` | Opacité normale | — |

VoiceOver : annoncer « Résultat atténué » quand la grille est atténuée (libellé dans `ContentSearchText`).

## 4. « Afficher 200 de plus »

| Règle | Détail |
|-------|--------|
| Visibilité | `E > visibleCount` après recherche |
| Libellé | « Afficher 200 de plus » |
| Effet | `visibleCount += 200` (cap `min(E, …)`) ; même ordre de proximité |
| Accessibilité | « Afficher deux cents photos de plus par proximité. » |
| Couplage faible | Nouvelles cellules suivent la même atténuation que les précédentes |

## 5. Tri et actualisation

- **Actualiser** : recalcule classement **et** `matchStrength` ; remet `showDespiteWeakMatch = false` ; remet `visibleCount` à 200.
- **Croissant / Décroissant** : ne masque pas le bandeau ; atténuation suit la même règle.
- **Changement filtre / vue** : recomputation comme 042 + nouvelle détection.

## 6. Ce qui ne change pas

- Aucun score sur vignette, inspecteur, infobulle.
- Pastille « Contenu : … », limite « Limites », collection intelligente bloquée.
- Aucune écriture photos / catalogue métier.

## 7. Essais manuels (checklist)

- Requête négative sur vue bien analysée → bandeau + atténuation.
- Requête positive → pas de bandeau.
- Vue < 20 % analysé → message couverture sans bandeau faible.
- VoiceOver sur bandeau et bouton (non couvert par tests automatisés).