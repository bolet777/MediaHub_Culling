# Recherche — 020 montrer les étoiles

Date : 2026-12-03. Aucune bibliothèque réelle. Aucune écriture.

## 1. Où prendre la note

- **Decision**: la bande reçoit l'entier déjà produit par `displayedRatingKey` pour toute la bibliothèque. -1 peint « À vérifier ». 0 peint cinq étoiles vides. 1 à 5 peignent ce nombre d'étoiles pleines. Une clé absente est 0, comme une photo sans note connue.
- **Rationale**: cette clé est déjà le résumé de la note affichée, utilisée pour le groupe. La cellule ne rappelle pas la règle de priorité, n'ouvre pas de fichier et n'ajoute pas d'observation du catalogue.
- **Alternatives considered**: appeler `displayedNote` dans chaque cellule. Écarté : ce serait un calcul par vignette. Une souscription par photo. Écartée : la bibliothèque est déjà observée une fois. Relire `xmp:Rating` à l'affichage. Écarté : la lecture existe.

## 2. Mettre à jour sans bouger la grille

- **Decision**: un changement de clé met à jour seulement les cellules visibles dont la clé a changé, sur le modèle de la pastille de décision. Les autres ne sont pas reconfigurées. Le défilement et la sélection restent.
- **Rationale**: noter, effacer ou reprendre la note du fichier publie déjà une nouvelle clé. Recharger la grille ferait clignoter les vignettes et pourrait perdre la position.
- **Alternatives considered**: `reloadData` à chaque note. Écarté : les tests de décision interdisent déjà ce rechargement pour une pastille.

## 3. Le bouton

- **Decision**: un menu à côté de « Mots-clés », dans la barre existante. Les sept libellés et les sept nombres viennent de `NoteFilterText` et de `noteFilterCounts`. Choisir appelle `applyNoteFilter`, qui ferme la liste des mots-clés. Le bouton fermé affiche « Étoiles » ou le nom du choix. Le retrait reste « Retirer le filtre ».
- **Rationale**: le filtre, la barre et l'exclusivité des vues existent. Le bouton ne crée pas un second filtre.
- **Alternatives considered**: une seconde section ou un second état. Écartés : la spécification exige les mêmes choix et un seul retrait. Un raccourci nouveau. Écarté.

## 4. Sous la photo, pas dessus

- **Decision**: la cellule grandit d'une bande de hauteur fixe, 18 points, séparée de l'image par 4 points. L'image garde sa proportion. La pastille, la coche de groupe et la marque d'état restent dans l'image. La bande ne reçoit pas les clics : ils restent ceux de la cellule. Elle ne prend pas le clavier.
- **Rationale**: couvrir le bas de la photo cacherait la pastille ou la coche. Une hauteur unique empêche les rangées de sauter entre étoiles et « À vérifier ».
- **Alternatives considered**: dessiner les étoiles dans l'image, comme le badge « Meilleur choix » de la maquette. Écarté : la spécification interdit d'encombrer la photo et de copier ce badge. Des étoiles cliquables. Écartées.

## 5. Couleur

- **Decision**: étoile pleine en pêche (`0xF6AE8F`), étoile vide en cuivre (`0xC8825F`), le même dessin non rempli. « À vérifier » est le texte déjà utilisé, en gris de texte, sans étoile. La pastille de décision garde ses teintes actuelles.
- **Rationale**: ce sont les accents de la référence visuelle. Le texte et les étoiles vides se distinguent sans la seule couleur.
- **Alternatives considered**: le vert de la coche de la maquette. Écarté : cette coche n'est pas la pastille livrée, et un score n'existe pas.

## 6. Ce qui ne change pas

Pas de table. Pas de sandbox. Pas de commande nouvelle. La vue agrandie et la comparaison ne reçoivent pas de bande. Aucune collection n'est créée depuis le bouton.
