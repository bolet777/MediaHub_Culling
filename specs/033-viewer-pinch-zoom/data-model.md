# Modèle : zoom continu vue agrandie

Pas de table SQLite, pas de cache disque, pas de préférence persistée. Extension du modèle géométrique de la slice 009.

## Champs et dérivés (contrôleur / vue)

| Nom | Type | Contraintes | Remarques |
|---|---|---|---|
| `fitZoom` | `Double?` | `≤ 1`, défini si image ajustée prête | Inchangé (`ViewerGeometry.fitZoom`) |
| `displayZoom` | `Double` | `fitZoom…1.0` lorsque affichable | Nouveau ; à `fitZoom` en mode ajusté pur ; à `1.0` en 100 % effectif |
| `aim` | `ViewerPoint` | Coordonnées normalisées image [0,1] | Inchangé ; mis à jour par ancrage geste |
| `isActualRequested` | `Bool` | vrai si 100 % demandé ou `displayZoom` atteint 1.0 | Pilote le chargement pleine résolution |
| `origin` | `ViewerPoint` | Points, aligné grille physique | Inchangé ; `ViewerGeometry.clampedOrigin` avec `displayZoom` |
| `recenterToken` | `Int` | Incrémenté sur Z, nouvelle photo, changement orientation | Inchangé |

## Fonctions géométriques (pur Swift, `ViewerGeometry`)

| Fonction | Signature / rôle |
|---|---|
| `zoomLimits` | `(min: fitZoom, max: 1.0)` pour une image et une zone |
| `zoomAfterDelta` | Applique un delta multiplicatif ou additif borné (décision d’implémentation) à partir de `displayZoom` et des limites |
| `originPreservingAnchor` | À partir d’une ancre en points de zone, de l’ancienne et nouvelle valeur de `displayZoom`, calcule l’origine qui garde le même point image sous l’ancre, puis `clampedOrigin` |
| `displaySizeInPoints` | Déjà existant ; utilisé avec `zoom = displayZoom` |
| `canPan` | Vrai si la taille affichée dépasse la zone (panorama ou portrait zoomé) |

## Invariants

| ID | Énoncé |
|---|---|
| **IZ1** | `displayZoom` n’est jamais `< fitZoom` ni `> 1.0`. |
| **IZ2** | « 100 % » affiché **seulement** si `displayZoom == 1.0` **et** image affichée non réduite (règle I2 de la 009). |
| **IZ3** | Un changement de `photoID` remet `displayZoom = fitZoom` et `isActualRequested = false` (sauf logique de rechargement même fichier 009). |
| **IZ4** | Photos en échec (`unreadable`, `unavailable`, `gone`, refus pleine résolution) : `displayZoom` figé ; gestes ignorés. |
| **IZ5** | Défilement sans ⌘ ne modifie pas `displayZoom` (seulement `origin` si pan autorisé). |

## États d’interaction

```text
affichable + ajusté     → displayZoom = fitZoom, pan si image > zone à ce zoom
affichable + intermédiaire → fitZoom < displayZoom < 1
affichable + 100 %      → displayZoom = 1, image actual si prête
chargement full         → displayZoom peut être 1.0 ; image provisoire possible
non affichable          → pas de magnification / pas de ⌘-zoom
```