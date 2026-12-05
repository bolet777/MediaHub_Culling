# Essai — En-tête compact

Les tests automatisés et cet essai sont deux choses. Cet essai ne compile pas le produit et ne lance pas la suite : il dit quoi lancer, et quoi regarder ensuite.

Ne pas modifier `Scripts/run-app.sh` ni `Scripts/install-app.sh`. Ne pas committer. Ne pas installer dans `/Applications`.

## Avant de toucher à l’interface

Sur la barre actuelle, à fenêtre égale, capturer l’en-tête fermé sans filtre. La capture d’après devra montrer un bloc plus court ([spec.md](spec.md), SC-001).

## Automatique

Pendant le travail, les tests de la session et de la disposition. À la fin, une compilation et une passe complète.

```bash
swift test --filter FilterPanelSessionTests
swift test --filter FilterBarModelTests
swift test --filter FilterBarLayoutTests
swift build
swift test
```

Attendu des tests de session, sans fenêtre : appliquer, abandonner, Échap logique, clic extérieur logique, pastille et tout effacer pendant une session, recherche pendant une session, dialogue à trois issues, annulation de la feuille après chaque chemin, combinaison devenue non enregistrable, enregistrement réussi qui ne restaure pas le brouillon, échec de mot-clé sans écriture partielle.

Attendu de la disposition, fenêtre hors écran 1 020 × 640 et une fenêtre large : taille minimale inchangée, pastilles et badge absents sans critère, contrôles dans la fenêtre, grille au même cadre panneau fermé et panneau ouvert, titre long et nombreuses pastilles sans sortie de fenêtre. L’ancienne liste des mots-clés ne doit plus allonger la barre ni raccourcir la grille : les assertions qui mesuraient cet allongement sont réécrites pour le panneau, et la raison est notée dans la vérification.

Aucune mutation : pas de nouvelle transaction ni de nouvelle écriture de fichier.

## Essai visuel

Ouvrir avec `./Scripts/run-app.sh`. Bibliothèque de démonstration ou dossier déjà ajouté. Cocher seulement ce qui a été fait.

1. Sans filtre : deux lignes, pas de pastille, pas de badge, pas de Trier, pas de Affichage. Capture.
2. Plusieurs filtres appliqués : pastilles, badge égal au nombre de pastilles, compteur « n photos sur N ». Capture.
3. Ouvrir le panneau : la grille ne bouge pas. Changer un critère sans appliquer : photos, pastilles et badge identiques. Fermer, puis Échap, puis un clic sur la grille : à chaque réouverture, les valeurs appliquées. Capture panneau ouvert et refermé.
4. Appliquer : photos, pastilles, badge et compteur décrivent la même combinaison.
5. Rouvrir, modifier autre chose, retirer une pastille : la pastille part tout de suite, le reste du brouillon ne revient pas en appliquant de nouveau.
6. « Tout effacer » avec le panneau ouvert : les critères de la barre partent, la collection ou la personne affichée reste.
7. Fenêtre large et fenêtre à 1 020 pt, titre long, beaucoup de pastilles : rien ne se chevauche, recherche et Filtres restent utilisables. Le panneau défile s’il est trop haut.
8. Brouillon différent : les deux boutons montrent le même dialogue. Annuler revient au panneau. « Enregistrer les critères appliqués » puis annuler la feuille retrouve le brouillon. « Appliquer puis enregistrer » puis annuler la feuille garde les filtres appliqués et ne crée pas de collection.
9. Brouillon identique : la feuille de nom s’ouvre directement.
10. Décisions, étoiles, mot-clé et formats produisent les mêmes photos qu’avant pour une combinaison déjà connue.

## À séparer dans le compte rendu

- Ce que `swift test` et `swift build` ont donné.
- Ce qui a été regardé à l’écran, et par qui.
- Ce qui n’a pas été fait : VoiceOver, une vraie grande bibliothèque, les menus de tri et d’affichage (ils ne font pas partie de la slice).
