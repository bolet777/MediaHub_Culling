# Quickstart: Isoler la portée et la projection de la bibliothèque

Données synthétiques ou copies temporaires seulement. Aucun original.

## Essais automatiques

```sh
swift test --filter 'LibraryProjectionTests|ScopeTransitionTests|ScopeTransitionPeriodTests|SelectAllTests|FilterBarModelTests|ContentSearchModelTests|ContentSearchGridTests|SimilarPhotoSearchModeTests|StarKeepModelTests|SelectionGridTests|CapturePair'
```

## Clôture

```sh
swift build
./Scripts/test.sh full
```

Une seule passe, répétée seulement après échec ou modification.

## Contrôle manuel (parcours court)

Sur un dossier de copies, application lancée avec `./Scripts/run-app.sh --isolated` :

1. bibliothèque → sélectionner une photo ;
2. ouvrir une collection, puis une personne, puis une période : la principale reste si elle est visible, sinon la sélection est vide ;
3. poser un filtre de décision, puis inverser le sens du tri ;
4. lancer une recherche par contenu (si le modèle est disponible), retirer la pastille ;
5. revenir à la bibliothèque : grille, compte et sélection comme avant la slice.

Ce contrôle est distinct des tests automatisés.
