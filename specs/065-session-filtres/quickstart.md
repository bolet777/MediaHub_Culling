# Quickstart: Donner une frontière à la session de filtres

Données synthétiques ou copies seulement.

## Essais automatiques

```sh
swift test --filter 'Filter|ContentSearchHeaderLayoutTests|ContentSearchModelTests|ContentSearchModeTests|ContentSearchStatusLineLayoutTests|SemanticPauseResumeTests|SimilarPhotoSearchModeTests|LibraryPresentationModelTests|SmartCollection|ViewerLayoutTests|SelectAllTests|CollectionLayoutTests|KeywordFilter'
```

`Filter` couvre `FilterPanelSessionTests`, `FilterBarModelTests`, `FilterBarLayoutTests`, `FilterPanelInteractionTests`, `FilterCriteriaTests`, et les nouvelles `FilterPanelModelTests`, `FilterHeaderPresentationTests`, `FilterSessionFlowTests`.

## Clôture

```sh
swift build
./Scripts/test.sh full
```

## Contrôle manuel

Sur un dossier de copies, `./Scripts/run-app.sh --isolated` :

1. « Filtres » : cocher des décisions et des étoiles, puis Fermer (ou Échap, ou clic sur le voile) : rien d'appliqué, focus sur « Filtres » ;
2. rouvrir, cocher, « Enregistrer comme collection intelligente… », choisir « Appliquer puis enregistrer » puis annuler la feuille ; recommencer avec « Annuler » dans le dialogue : le panneau revient avec le même brouillon ;
3. mode Contenu, lancer une recherche, Trier › Proximité ; ouvrir « Filtres », cocher « Conservée », Appliquer : tri de proximité conservé, deux pastilles ;
4. retirer une pastille pendant que le panneau est ouvert : panneau fermé, clavier à la grille (flèches) ;
5. clic droit sur une vignette › « Photos semblables », puis ouvrir et fermer « Filtres » : le focus revient.
