# Modèle de données : Examiner une photo en grand (slice 009)

**Statut** : préparé le 2026-12-02, **implémenté le même jour** (voir `verification.md` ; la surface de dessin est une vue AppKit propre, non `NSScrollView`). **Rien n'est stocké** : le catalogue reste en `v7` (`v1` à `v7` inchangées), aucune table, aucune colonne, aucune préférence, aucun fichier de cache nouveau. Tout ce qui suit est **en mémoire** et disparaît à la fermeture de la vue agrandie.

## 1. États en mémoire

### `ViewerSession` (propriété de `AppModel`, créée à l'ouverture, détruite à la fermeture)

| Champ | Type | Contrainte |
|---|---|---|
| `photoID` | `Int64` | identifiant de la photo visée ; **toujours égal à `selectedPhotoID`** (la vue agrandie est la sélection vue en grand) |
| `requestedLevel` | `fit` \| `actual` | `fit` à l'ouverture et à **chaque** changement de photo (FR-012) |
| `aim` | point normalisé `(x, y)` ∈ [0, 1]² | point de l'image visé par `Z` ou le double-clic ; `(0,5 ; 0,5)` par défaut ; ignoré en `fit` |
| `generation` | `Int` | incrémenté à chaque changement de photo, de niveau ou de taille de zone ; **toute** demande et **tout** résultat le portent |
| `zoneSize` | taille en **points** de la zone d'affichage et `scale` (`b`) de l'écran de la fenêtre | mis à jour au redimensionnement et à `didChangeBackingProperties` |

Ouverte ⇔ une `ViewerSession` existe **et** `selectedPhoto != nil`. Sinon la session est détruite (FR-005).

### `ViewerImages` (propriété de `ViewerController`)

| Champ | Type | Contrainte |
|---|---|---|
| `provisional` | `LoadedImage?` | vignette **déjà en mémoire** (`ThumbnailLoader.memoryImage`) ; jamais lue sur disque pour le provisoire |
| `fit` | `LoadedImage?` | image ajustée de **la photo visée** ; ≤ 4 096 px ; pixels physiques de la zone |
| `full` | `LoadedImage?` | pleine résolution de **la photo visée** ; **au plus une** vivante |
| `fullStatus` | `notRequested` \| `loading` \| `ready` \| `refused(ReasonTooLarge)` \| `failed` | `refused` porte les pixels de l'image et le plafond |
| `fitStatus` | `loading` \| `ready` \| `failed` | |
| `forPhoto` | `Int64` | **identifiant et génération** auxquels les images appartiennent ; une image d'une autre photo n'est **jamais publiée** |

### Niveau affiché (`ViewerLevel`, **dérivé**, jamais stocké)

| Valeur | Condition | Indication (texte, `contracts/vue-agrandie.md`) |
|---|---|---|
| `provisional` | `fit` absente, `provisional` présente | « Vignette provisoire » |
| `fitted(percent)` | `fit` prête, `requestedLevel = fit` | « Ajusté : 38 % » |
| `loadingFull` | `requestedLevel = actual`, `fullStatus = loading` | « Chargement de la pleine résolution… » (**l'image ajustée reste affichée, non agrandie**) |
| `actual` | image **décodée sans réduction** (pleine résolution, **ou** image ajustée dont `maxPixel` couvre tout l'original) **dessinée à z = 1** | « 100 % » |
| `actualRefused(reason)` | `fullStatus = refused` | « 100 % indisponible : image trop grande (n millions de pixels, limite m) » |
| `actualFailed` | `fullStatus = failed` | « 100 % indisponible : la pleine résolution n'a pas pu être lue » |
| `unreadable` / `unavailable` / `gone` | état de la photo ou échec de l'ajustée | textes de `PhotoPreview` |

## 2. Géométrie pure (`ViewerGeometry`, sans AppKit)

Entrées : taille de l'image **orientée** en pixels `(w, h)`, taille de la zone en points `(Zw, Zh)`, facteur `b`, niveau, point visé.

| Fonction | Définition |
|---|---|
| `fitZoom` | `min(1, min(Zw·b ÷ w, Zh·b ÷ h))` : **jamais plus de 1** (FR-010) |
| `displaySizeInPoints(zoom)` | `(w·zoom ÷ b, h·zoom ÷ b)` ; à `zoom = 1` : `(w ÷ b, h ÷ b)` |
| `percentLabel` | « 100 % » **si et seulement si** `zoom = 1` exactement ; sinon `max(1, floor(zoom · 100))` % : **jamais arrondi vers le haut** jusqu'à 100 % (99,6 % s'écrit « 99 % ») |
| `alignedOrigin` | multiple de `1 ÷ b` points le plus proche (pas de demi-pixel physique) |
| `clampedOffset(offset)` | borne le décalage pour que **aucun vide** ne dépasse l'image ; si l'image tient dans la zone sur un axe, elle est **centrée** sur cet axe |
| `offset(forAim, zoom = 1)` | décalage qui place le point visé au centre de la zone (ou sous le curseur pour le double-clic), puis `clampedOffset` |
| `step(forShiftArrow)` | 64 points |

## 3. Invariants (à tester)

1. **I1** : une image n'est publiée **que si** `photoID` et `generation` du résultat sont ceux de la session **à cet instant** ; sinon elle est jetée (SC-003).
2. **I2** : l'indication « 100 % » n'existe **que** pour `ViewerLevel.actual` : image **décodée sans réduction**, `zoom` exactement 1, interpolation `none`. Une image plus petite que la zone, décodée entière et non agrandie, **est** à 100 % ; une image réduite **ne l'est jamais**.
3. **I3** : **au plus une** `full` vivante (SC-006) ; une nouvelle demande de pleine résolution annule et remplace.
4. **I4** : après fermeture ou changement de photo, `provisional`, `fit` et `full` sont **nil** et toute demande est annulée.
5. **I5** : la vue agrandie n'appelle aucune écriture du catalogue **autre que** `setDecision` (SC-005) et n'écrit aucun fichier.
6. **I6** : `clampedOffset` ne laisse jamais de vide ; une image plus petite que la zone sur un axe est centrée sur cet axe.
7. **I7** : `fitZoom ≤ 1` pour toute entrée ; `displaySizeInPoints(1) = (w ÷ b, h ÷ b)` pour `b` ∈ {1 ; 1,5 ; 2 ; 3}.
8. **I8** : `selectedPhotoID` est **toujours** la photo visée ; une décision écrit sur l'identifiant capturé **au geste**, jamais sur celui d'un résultat tardif.

## 4. Ce que la slice ne crée pas

Pas de table, pas de colonne, pas de préférence, pas de fichier, pas de cache disque nouveau (l'image ajustée et la pleine résolution ne sont **pas** mises en cache sur disque : elles sont recalculées à l'ouverture), pas d'état persistant du zoom, pas de marque de comparaison (slice suivante).
