# Contrat : gestes de zoom vue agrandie

Slice 033. S’applique à `ViewerCanvasView` lorsque la vue agrandie est visible et le volet actif (comparaison **hors périmètre**).

## Entrées

| Geste | Condition | Effet sur `displayZoom` | Effet sur `origin` |
|---|---|---|---|
| Pincement trackpad | `magnify`, photo affichable, volet actif | Δ continu, borné IZ1, ancre = centre du geste en points zone | Recalcul `originPreservingAnchor` |
| Défilement 2 doigts | **sans** ⌘, `canPan` | **Aucun** | Pan comme 009 (`scrollWheel` actuel) |
| Molette / défilement | **avec** ⌘, photo affichable | Δ proportionnel à `scrollingDeltaY`, borné IZ1, ancre = curseur en points zone | Idem ancrage |
| Glisser clic | `mouseDragged`, `canPan` | **Aucun** | Pan inchangé |
| Double-clic | Inchangé 009 | Bascule ajusté ↔ 100 % avec `aim` au clic | Recentrage via `recenterToken` |
| Z | Inchangé 009 | Bascule ajusté ↔ 100 % | Selon 009 |

## Sorties visibles

| `displayZoom` | Libellé barre (`ViewerText`) |
|---|---|
| `== fitZoom` (et `< 1`) | « Ajusté : n % » (règle `percent` 009) |
| `fitZoom < z < 1` | « n % » (pas le mot Ajusté) |
| `== 1` avec image non réduite | « 100 % » |
| Pleine résolution en chargement | « Chargement… » (existant) |
| Refus / illisible | Messages existants ; gestes inactifs |

## Refus (même table que 009)

| État | Pincement / ⌘-zoom | Z |
|---|---|---|
| Illisible | Ignoré | Inactif + message |
| Indisponible | Ignoré | Inactif + message |
| Disparue | Ignoré | Inactif + message |
| Trop grande / budget | Plafond < 1.0 ou message au seuil | Idem 009 |

## Non-objectifs

- Pas de zoom sur la grille.
- Pas de ⌘ sans photo sous le curseur (ancre = centre de la zone si curseur hors image — comportement à trancher en implémentation : centre de zone par défaut).