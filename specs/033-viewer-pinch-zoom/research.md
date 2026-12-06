# Research : Zoom par pincement (slice 033)

**Date** : 2026-12-06

**T001 (implémentation)** : le code confirme le plan — `scrollWheel` ne fait que le pan à 100 %, pas de `magnify` ; `toggleActual` / `level` / `plan` restent binaires ajusté ↔ pleine résolution. L’origine et le `displayZoom` continus seront portés par `ViewerPlan` + ajustements dans `ViewerCanvasView`, avec rappel optionnel `onCommitDisplayZoom` depuis la vue agrandie seule (pas `PhotoComparison`).

## Décisions

| ID | Sujet | Décision | Rationale |
|---|---|---|---|
| **R1** | Portée | Vue agrandie seule (slice 009) ; pas la comparaison 010 dans cette slice | Demande utilisateur centrée sur « la photo consultée » ; le zoom synchronisé multi-volets reste reporté (010). |
| **R2** | Bornes | `fitZoom` ≤ `displayZoom` ≤ `1.0` (100 %) | Respecte FR-003 et la décision D8 de la 009, **étendue** : zoom libre **borné**, pas illimité. |
| **R3** | Trackpad | Événements AppKit `magnify` sur `ViewerCanvasView` | macOS mappe le pincement trackpad sur `NSEventType.magnify` (deltas cumulatifs `magnification`). Cohérent avec constitution II (AppKit pour le zoom). |
| **R4** | Souris / Magic Mouse | **Pas** de pincement supposé ; zoom continu via **⌘ + scrollWheel** sur la zone photo | La Magic Mouse envoie surtout du défilement ; la doc Apple ne garantit pas `magnify` sur cette surface pour une NSView arbitraire. Le défilement seul reste le **pan** (009). |
| **R5** | Ancrage | Réutiliser `ViewerGeometry.aim` / `offset(forAim:)` étendus à un `displayZoom` quelconque | Évite un second calcul de décalage ; tests purs dans `ViewerGeometryTests`. |
| **R6** | Pleine résolution | Franchir un seuil proche de `1.0` déclenche la même voie que `toggleActual` / `isActualRequested` | Réutilise chargement, refus taille/budget et messages existants (FR-009). |
| **R7** | Affichage intermédiaire | Dessiner avec `displayZoom` et interpolation `.high` en dessous de 100 % ; `.none` à zoom 1 avec image non réduite | Aligné sur `ViewerCanvas` actuel (fit vs actual). Entre fit et full prête, on upscale la meilleure image disponible (comportement attendu pour un zoom progressif). |
| **R8** | Touche Z | Comportement 009 conservé : bascule **ajusté** ↔ **100 %** ; un niveau intermédiaire est abandonné lors du retour à ajusté | FR-007 ; évite deux modèles mentaux concurrents. |
| **R9** | Changement de photo | Réinitialisation à ajusté (009 FR-012) : pas de persistance du `displayZoom` | Inchangé. |

## Matériel macOS (pincement et défilement)

| Périphérique | Pincement (`magnify`) | Zoom continu prévu | Vérification manuelle attendue |
|---|---|---|---|
| Trackpad intégré / Magic Trackpad | Oui (geste système) | Pincement | Essai dans [quickstart.md](quickstart.md) §1 |
| Souris USB / Bluetooth classique | Non | ⌘ + molette | §2 |
| Magic Mouse | En pratique **défilement** ; pas de magnification fiable sur la vue | ⌘ + défilement vertical | §2 ; **sans Magic Mouse physique : marquer non exécutable** |
| Trackpad externe non Apple | Variable ; traiter comme trackpad si `magnify` arrive | Pincement si présent, sinon ⌘ + défilement | Optionnel |

Sources consultées : documentation développeur Apple sur les événements de magnification ; comportement observé des apps Photos/Aperçu (⌘ + molette pour zoom à la souris).

## Intégration code existant

| Composant | Rôle aujourd’hui | Changement prévu |
|---|---|---|
| `ViewerCanvasView.scrollWheel` | Pan si `canPan` | Si ⌘ : appliquer delta zoom ; sinon inchangé |
| `ViewerCanvasView` | Pas de `magnify` | Ajouter `magnify(with:)` |
| `ViewerController` | `isActualRequested`, `toggleActual`, `level` binaire | Exposer `displayZoom`, synchroniser avec chargement pleine résolution |
| `ViewerPlan` / `ViewerCanvas` | Contenu `.fit` ou `.actual` | Afficher avec zoom explicite ; déclencher full près de 1.0 |
| `ViewerGeometry` | `fitZoom`, clamp origine à zoom 1 | `zoomAfterMagnification`, ancrage à zoom arbitraire |
| `ViewerLevel` / `ViewerText` | Libellés ajusté / 100 % | Libellé pour pourcentages intermédiaires (règle `percent` 009) |

## Risques

- **Confusion scroll / zoom** : mitigé par ⌘ obligatoire à la souris et par l’absence de modification du scroll sans ⌘.
- **Régression navigation** : les flèches restent dans `keyDown` ; le scroll horizontal du trackpad ne doit pas changer de photo (déjà absent en 009).
- **Performance** : le pincement peut émettre beaucoup d’événements ; recalcul géométrie + `needsDisplay` seulement (pas de re-décodage par frame).
- **Tests sans fenêtre** : la logique d’ancrage et les bornes restent dans `ViewerGeometryTests` ; les gestes AppKit via tests injectant des deltas simulés sur le contrôleur ou la vue (pattern `ViewerLayoutTests`).

## Écarts signalés

- **docs/02-architecture.md** (zoom NSScrollView) : déjà signalé en 009 ; cette slice renforce la voie `ViewerCanvasView` custom. Pas de réécriture de l’étude sans décision utilisateur.
- **009 D8** (« pas de zoom libre ») : **levée partiellement** par cette slice ; le README des slices doit mentionner l’extension bornée.