# Quickstart : vérifier la slice 047 (après implémentation)

## A. Tests automatisés

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
swift test --filter 'ContentSearchStatusLinePresentationTests|ContentSearchStatusLineLayoutTests'
swift test --filter 'ContentSearchAnalysisPresentationTests|ContentSearchWeakMatch|ContentSearchChromeTests|ContentSearchTextTests'
```

Attendu : 0 échec ; nouvelles assertions hauteur ≤ 28 pt.

## B. Lancement app

```bash
./Scripts/run-app.sh
```

1. Bibliothèque de démo avec mode Contenu.
2. Valider une recherche ; vérifier **une ligne** sous les pastilles (ou fusion pastille+ligne).
3. Ouvrir ⓘ dans le champ → feuille Limites.
4. Détails → popover (pas feuille pleine).
5. Si > 200 résultats : « Afficher 200 de plus » en bas de grille seulement.

## C. Essai manuel

[checklists/essai-manuel.md](checklists/essai-manuel.md)

## D. Non-régression 046

Requête faible sur vue ≥ 20 % analysée → bandeau ; < 20 % → message couverture fusion, pas bandeau.