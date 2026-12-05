# Vérification

**Date** : 2026-12-05. Implémentée, non validée à la main. Commit local, aucun push. Aucune installation dans `/Applications`. `./Scripts/run-app.sh` et `./Scripts/install-app.sh` inchangés.

## Tests automatisés exécutés

Compilation : `swift build --target MediaHubCulling`, réussie, puis les suites ci-dessous via `swift test --filter`.

| Suite | Résultat |
|---|---|
| `PhotoDragRulesTests` (5) | passé |
| `PhotoDragModelTests` (10) | passé |
| `PhotoDragGridTests` (3) | passé |
| `PhotoDragSidebarTests` (2) | passé |
| `SelectionGridTests` | passé (clic, ⌘-clic, ⇧-clic, ⌘A, double-clic, flèches) |
| `ManualCollectionLayoutTests`, `CollectionLayoutTests` | passé |
| `SidebarPresentationLayoutTests`, `SidebarPresentationTextTests` | passé |

Ces 20 tests nouveaux couvrent : une photo et plusieurs ; sélection hors écran ; filtre par nom et période ; photo non sélectionnée ; doublon (date et chemin inchangés) ; ajout depuis une autre collection ; collection intelligente et zone incompatible ; annulation ; échec d'écriture (déclencheur SQLite, rien ajouté, message d'échec) ; photo d'une autre bibliothèque qui annule toute la transaction ; persistance après un nouveau modèle sur le même catalogue temporaire ; surbrillance et refus dans la vraie barre ; défilement de la barre sans défilement de la grille ; fichiers et décisions inchangés.

`SelectionGridTests.testTheCollectionViewDoesNotPublishItsOwnDragWriter` garde l'assertion précédente (l'écrivain de la collection reste `nil`). Seul le nom du test change : il ne dit plus qu'il n'existe aucun glissement.

La passe complète du dépôt n'a pas été relancée.

## Non vérifié

- Glissement physique (bouton réellement enfoncé, image suivie à l'écran, Échap pendant la session AppKit). Les essais postent des événements ou appellent le dépôt.
- VoiceOver.
- Vue d'une personne en propre : le transport utilise la même liste affichée que le filtre et la période, sans un essai dédié.
- Grande bibliothèque réelle.
