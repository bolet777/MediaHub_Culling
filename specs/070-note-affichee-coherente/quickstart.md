# Quickstart — slice 070

## Tests ciblés

```bash
swift test --filter 'DecisionPanelState|InspectorModels|InspectorNote|InspectorRating|NoteCompact|NoteBand|NoteFilter|Rating|FileWriteModel|FileWriteFreshness|NotesWriteActivation|CapturePair|StarGrid|CatalogNoteSources|NoteDisplayFlow|LocalizationLiteral|LocalizationCatalog'
```

## Contrôle manuel

Sur **copies** seulement (`./Scripts/run-app.sh --isolated`) :

1. Couple JPEG + DNG, JPEG noté 2 ★ hors de Culling, DNG sans note : vignette et inspecteur montrent 2 ★ ; l'inspecteur dit que le DNG diffère. Poser 4 ★ : les deux à 4, plus de ligne de différence.
2. JPEG seul, écriture des notes activée : poser une note différente de celle du fichier. Pendant l'écriture, la ligne dit « Écriture en cours » / « En attente », jamais « Notes différentes » ; puis « Écrite dans le fichier ».
3. Écriture désactivée : poser une note différente → « Notes différentes » comme avant.
