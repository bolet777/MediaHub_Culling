# Essai — Inspecteur latéral compact

Les tests automatisés et cet essai sont deux choses. Cet essai ne compile pas le produit à la place des tests : il dit quoi lancer, et quoi regarder ensuite.

Ne pas modifier `Scripts/run-app.sh` ni `Scripts/install-app.sh`. Ne pas committer. Ne pas installer dans `/Applications`. Ne pas ouvrir une bibliothèque personnelle dans les tests.

## Automatique

Pendant le travail, les tests de cette slice. À la fin, une compilation et une passe complète.

```bash
swift test --filter InspectorSummaryTests
swift test --filter InspectorFoldTests
swift test --filter InspectorLayoutTests
swift build
swift test
```

Attendu du résumé, sans fenêtre : une largeur qui ne contient que deux pastilles sur six donne `visibleCount` 2 et `hiddenCount` 4 ; tout tenir donne `hiddenCount` 0 ; un seul mot-clé trop long donne `visibleCount` 1 et `hiddenCount` 0 ; l’ordre n’est pas réarrangé. Les champs sont ceux de [data-model.md](data-model.md) : `ResumeMotsCles.visibleCount`, `ResumeMotsCles.hiddenCount`.

Attendu du dépliage, sans écrire de fichier : ouvrir deux sections les laisse ouvertes ; changer de photo les laisse ouvertes ; fermer Détails techniques laisse `calculationDetailsOpen` tel quel ; dix bascules laissent la décision, la note et les appartenances identiques. Une lecture incomplète sans nom ne publie pas `CompteurPersonnes.count` = 0. Une photo sans collection publie `CompteurCollections.count` = 0.

Attendu de la disposition, fenêtre hors écran 1 020 × 640 : les quatre en-têtes ont la même hauteur à un point près, la colonne reste 340 pt, `fittingSize` ne dépasse pas la limite déjà assertée, un mot-clé très long ne pousse pas le « + » des collections hors de la colonne, « +N » reste atteignable, activer « + » ou une pastille ne change pas l’état ouvert, activer « +N » l’ouvre. Pas de bouton « Ajouter un mot-clé » ni « Associer une personne ». Le libellé accessible du « + » est « Ajouter à une collection ».

Les tests de disposition déjà présents ne sont réécrits que si une assertion décrit l’ancienne carte ou l’ancienne phrase sur la ligne fermée. Le dire dans la vérification.

Aucune mutation : pas de nouvelle transaction ni de nouvelle écriture de fichier.

## Captures sur demande

Elles ne font pas partie de `swift test` sans variable. Avec un dossier vide existant :

```bash
CULLING_INSPECTOR_SNAPSHOT=<dossier> swift test --filter InspectorSnapshotTests
```

Écrire, dans ce dossier, des PNG de la vraie fenêtre hors écran :

| Fichier | Situation |
|---|---|
| `ferme-vide.png` | quatre sections fermées, aucun mot-clé, 0 collection, 0 personne |
| `ferme-rempli.png` | mots-clés qui tiennent, collections et personnes non nuls |
| `ferme-plus-n.png` | assez de mots-clés pour « +N » |
| `ouvert-vide.png` | quatre sections ouvertes et vides, phrases courtes dans le contenu |
| `ouvert-rempli.png` | contenu ouvert : indicateurs, mots-clés, collections, personnes |
| `etroit-long.png` | 1 020 × 640, mot-clé et nom très longs |
| `apres-changement.png` | mêmes sections ouvertes après un changement de photo |

Ces images ne prouvent pas VoiceOver ni le focus physique.

## Essai visuel

Ouvrir avec `./Scripts/run-app.sh`. Bibliothèque de démonstration ou dossier déjà ajouté. Cocher seulement ce qui a été fait. Les captures automatiques ne remplacent pas ces cases.

1. Une photo sans mot-clé, sans collection et sans personne, lecture terminée. Les quatre lignes sont alignées, sans encadré technique. Pas de « Aucun mot-clé », « Dans aucune collection. » ni « Aucune personne inscrite » sur les lignes fermées. Collections et Personnes montrent 0. Pas de « + » sur Mots-clés ni Personnes.
2. Ouvrir les quatre. Les phrases courtes sont dans le contenu. Les refermer les retire de la ligne.
3. Une photo à nombreux mots-clés. Pastilles sur une ligne, puis « +N ». « +N » ouvre la section et ne filtre pas. Une pastille filtre et ne déplie pas.
4. « + » des collections, section fermée : le sélecteur s’ouvre, la section reste fermée. Une collection intelligente n’y est pas. Une collection déjà contenante est inactive. « Nouvelle collection… » puis annuler ne crée rien. Ajouter puis retirer ne change pas la décision.
5. Ouvrir Détails techniques et Mots-clés, passer à trois photos : les deux restent ouvertes. Relancer l’application : les quatre sont fermées.
6. Fenêtre à 1 020 pt, mot-clé long, nom de personne long : chevron, « +N » et « + » restent cliquables. Tab atteint le repliage, « +N » et « + ». Le focus se voit. Espace ou Entrée sur « + » ne déplie pas.
7. Aucune photo : la colonne de droite et son séparateur sont absents, la grille prend leur place. Plusieurs photos : la colonne revient, le bloc de groupe et son ajout restent ; la ligne Collections d’une seule photo est absente.
8. Décision, étoiles, conflit de notes et passage à la photo suivante : mêmes gestes qu’avant, au même endroit.

VoiceOver, le rendu Retina et une photothèque réelle ne sont pas couverts par les tests. Les noter à part s’ils ne sont pas faits.
