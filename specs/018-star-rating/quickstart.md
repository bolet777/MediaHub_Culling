# Quickstart: Notation par étoiles

Essai manuel de `specs/018-star-rating`. Il est distinct des tests automatisés. Il ne lit aucune bibliothèque réelle.

La commande d'ouverture reste :

```bash
./Scripts/run-app.sh
```

## 1. Préparer six photos

```bash
Scripts/demo-library.sh --stars
```

Cela crée `/tmp/culling-demo-stars` : `note-01.jpg` … `note-06.jpg`. `note-06.jpg` contient une étoile dans le fichier. Aucune note n'est préparée dans le catalogue. Le script refuse un dossier qui n'est pas temporaire, un lien, un dossier non vide et un dossier `.mediahub`. Il ne supprime rien.

Dans l'application : « Ajouter un dossier… », choisir `/tmp/culling-demo-stars`.

## 2. Cinq contrôles

1. **Une photo.** Sélectionner `note-01.jpg`. Cliquer la troisième étoile : le texte dit « 3 étoiles », la décision reste « Sans décision ». Presser 5, puis 0 : « 5 étoiles », puis « Sans note ». Cocher « Passer à la photo suivante après une décision », presser 4 : la même photo reste. Presser P : la photo suivante est sélectionnée, et `note-01.jpg` est à la fois conservée et notée 4.
2. **Fichier intact.** `note-06.jpg` affiche « Sans note » avant tout geste. Lui donner 2 étoiles. Quitter l'application, relancer avec `./Scripts/run-app.sh`, rouvrir le dossier : `note-01.jpg` est notée 4, `note-06.jpg` est notée 2, les autres sont « Sans note ». Les six fichiers sont toujours là.
3. **Grand et côte à côte.** Ouvrir `note-02.jpg` en grand, presser 1 : au retour, elle a 1 étoile. Comparer `note-02.jpg` et `note-03.jpg`, activer le second volet, presser 4 : seul `note-03.jpg` passe à 4. Aucun de ces gestes ne change la photo au titre de l'avance.
4. **Groupe.** Sélectionner `note-01.jpg` (4), `note-02.jpg` (1) et `note-04.jpg` (sans note). Le texte annonce un mélange et aucune étoile n'est le choix du groupe. Presser 3 : les trois sont à 3, et Annuler est proposé. Annuler : elles retrouvent 4, 1 et « Sans note ». Noter ensuite seulement `note-04.jpg` à 5, puis demander l'annulation du groupe : `note-04.jpg` reste à 5.
5. **Chiffre saisi.** Ouvrir la recherche, taper 1, 2 et 0 : le champ reçoit les chiffres, aucune note ne change. Fermer la recherche : 2 note de nouveau la photo sélectionnée. Sur un clavier français, la rangée du haut sans Maj (`& é " ' (`) ne note pas. Maj, ou le pavé numérique, doit produire `0` à `5`.

## 3. Ce que cet essai ne vérifie pas

VoiceOver, le rendu à l'écran, un vrai clavier autre que celui de la personne, une photothèque réelle, les étoiles sous les vignettes, un filtre et une collection intelligente. Le devenir d'une note lors d'un rapprochement est couvert par `RatingRelocationTests`, pas par ces cinq gestes.

## 4. Ranger

Supprimer `/tmp/culling-demo-stars` à la main. Le script ne le fait pas. Le catalogue d'essai peut rester : il ne contient que ce dossier temporaire.
