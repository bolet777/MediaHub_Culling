# Vérification : Zoom par pincement (slice 033)

**Date** : 2026-12-06  
**Statut** : **close le 2026-12-06**, avec réserves habituelles de la vue agrandie (Retina à la main, VoiceOver, comparaison en usage prolongé).

## Règles confirmées en implémentation

| Règle | Comportement |
|-------|----------------|
| Z depuis zoom intermédiaire | Passe à **100 %** (demande pleine résolution comme avant) |
| Z depuis 100 % | Revient au niveau **ajusté** (`displayZoom = fitZoom`, libère la pleine résolution) |
| Double-clic | Inchangé : bascule avec `aim` au point cliqué |
| Image plus petite que la zone | `fitZoom = max = 1` ; pas d'intervalle inversé ; `clampedZoom` fige à 1, pas d'agrandissement |
| Comparaison | `onCommitDisplayZoom` **non** branché : pas de zoom continu ; scroll/pan inchangés |
| Grille | Aucune modification de `PhotoGrid` / vignettes |

## Tests automatisés

Commande : `swift build` puis `swift test` (passe complète, 2026-12-06, avant clôture documentaire).

| Résultat | Détail |
|----------|--------|
| **0 échec** | **1 657** tests exécutés (dont **18** `ViewerLayoutTests`, **28** `ViewerControllerTests`), **55** ignorés par conception |
| **Nouveaux / étendus** | `ViewerGeometryTests` (+3) ; `ViewerControllerTests` (+2) ; `ViewerLayoutTests` (+4, dont anti-inertie ⌘-zoom) ; `ViewerTextTests` (niveau `.scaled`) |

Filtres ciblés utiles pour cette slice :

```bash
swift test --filter ViewerGeometryTests
swift test --filter ViewerControllerTests
swift test --filter ViewerLayoutTests
swift test --filter ViewerTextTests
```

## Ce que les tests prouvent

- Bornes `fitZoom…1` et image petite fixée à 100 % sans agrandissement.
- Conservation du point image sous l'ancre (géométrie pure).
- Niveau `.scaled` et libellé « n % » (sans « Ajusté »).
- Bascule Z depuis un zoom intermédiaire et retour ajusté.
- ⌘ + défilement simulé (`CGEvent`) modifie le zoom ; sans ⌘, déplacement à 100 %.
- Après ⌘-zoom : `momentumPhase` simulée n'ajoute ni zoom ni pan ; un `scrollPhase` « began » sans ⌘ reprend le pan.
- Dessin ajusté avec `displayZoom` explicite dans le plan.

## Essais manuels ([quickstart.md](quickstart.md))

**Validation manuelle de l'utilisateur le 2026-12-06** : le comportement essayé dans la fenêtre fonctionne (pincement, ⌘ + défilement, Z, navigation), **distincte** des tests automatisés ; aucun détail supplémentaire communiqué.

| # | Scénario | Matériel | Résultat |
|---|-----------|----------|----------|
| 1 | Pincement trackpad §1 | Trackpad disponible à l'essai | **Réussi** (retour utilisateur global) |
| 2 | ⌘ + défilement §2 | Trackpad / souris à l'essai | **Réussi** |
| 3 | Magic Mouse §2 | Magic Mouse | **Non essayé** — matériel non rapporté |
| 4 | Non-régression Z / navigation §3 | — | **Réussi** (inclus dans le retour global) |
| 5 | Grille inchangée §4 | — | **Réussi** (inclus dans le retour global) |

## Réserves maintenues

- VoiceOver, couleur, plein écran, échelles non entières : non revérifiés.
- Mesure pixel à pixel Retina : non faite (réserve slice 009).
- Magic Mouse : non essayée.
- Comparaison côte à côte en usage réel prolongé : hors périmètre ; pas de régression signalée.

## Fichiers touchés (implémentation)

- `Sources/CullingMedia/ViewerGeometry.swift`
- `Sources/MediaHubCulling/ViewerController.swift`
- `Sources/MediaHubCulling/ViewerCanvas.swift`
- `Sources/MediaHubCulling/ViewerText.swift`
- `Sources/MediaHubCulling/PhotoViewer.swift`
- Tests listés ci-dessus