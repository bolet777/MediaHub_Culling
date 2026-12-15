# Quickstart: Réduire le contrat et le couplage de la grille de photos

Données synthétiques ou copies seulement.

## Essais automatiques

```sh
swift test --filter 'CapturePairPublicationTests|CollectionLayoutTests|CompareCharacterizationTests|CompareModelTests|ContentSearchGridTests|ContentSearchHeaderLayoutTests|ContentSearchLimitsLayoutTests|DecisionAccessibilityTests|DecisionGridTests|DecisionMarkGridTests|DecisionMarkSnapshotTests|DecisionRejectCrossTests|DecisionSelectionChromeTests|DecisionShortcutTests|DecisionVeilTests|FilterBarLayoutTests|FilterPanelInteractionTests|Grid|GroupUndoTests|InspectorLayoutTests|InspectorVisibilityTests|KeywordLayoutTests|LibraryListTests|LibraryPresentationOptionsTests|ManualCollectionLayoutTests|PeopleLayoutTests|PeriodLayoutTests|PhotoDragSidebarTests|RatingShortcutTests|SelectAllTests|StarLayoutTests|ViewerCharacterizationTests|ViewerLayoutTests|ViewerModelTests|PhotoGridSnapshotTests'
```

Toutes les suites qui montent la grille ou ses cellules. `Grid` couvre `Grid*` et `*Grid*` (sélection, étoiles, décisions, menu, glissement, grilles par portée), dont `GridScrollKeeperTests` et `GridHostedUpdateTests`.

## Clôture

```sh
swift build
./Scripts/test.sh full
```

## Contrôle manuel

Sur un dossier de copies, `./Scripts/run-app.sh --isolated` :

1. sélectionner plusieurs photos (⌘-clic, ⇧-clic), puis redimensionner la fenêtre : sélection entière et principale conservées, principale à l'écran ;
2. passer vignettes → liste → vignettes : même sélection, principale à l'écran ;
3. faire défiler loin, puis décider (P/X) ou noter au clic d'étoile : défilement conservé, aucune vignette ne clignote ;
4. en liste, élargir la fenêtre, clic droit sur une ligne non sélectionnée → « Photos semblables » : la recherche part de cette ligne ;
5. glisser une photo vers une collection ; ⌘A puis Échap ; flèches.
