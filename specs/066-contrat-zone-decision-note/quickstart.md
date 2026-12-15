# Quickstart: Stabiliser le contrat de la zone décision/note

Données synthétiques ou copies seulement.

## Essais automatiques

```sh
swift test --filter 'DecisionPanelStateTests|DecisionPresentationTests|DecisionCommandBronzeTests|DecisionAccessibilityTests|InspectorDecisionTests|InspectorRatingClickTests|InspectorNoteGroupTests|InspectorNoteMenuTests|InspectorNoteStatusTests|InspectorFocusTests|InspectorNoWriteTests|FileWriteFreshnessTests|InspectorTargetSizeTests|InspectorAccessibilityTests|InspectorSnapshotTests|InspectorHeightBudgetTests|InspectorLayoutTests|InspectorStatesTests'
```

## Clôture

```sh
swift build
./Scripts/test.sh full
```

## Contrôle manuel

Sur un dossier de copies, `./Scripts/run-app.sh --isolated` :

1. une photo : décider, gommer, noter, ouvrir le menu d'options de note ;
2. sélection mixte (décisions et notes différentes) : ligne « Décisions variées », phrase de notes mixtes ;
3. un couple JPEG/DNG : décision de la prise, bilan par fichier ;
4. clavier (Tab) dans le panneau, puis taille de texte accrue (Réglages > Accessibilité) : rendu et focus comme avant.
