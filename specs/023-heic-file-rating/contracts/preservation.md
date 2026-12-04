# Contrat de préservation — HEIC

**Date** : 2026-12-04. Ce contrat décrit le futur essai. Il n'est pas exécuté par cette préparation.

Une classe est acceptée seulement si toutes les lignes ci-dessous sont vraies pour la pose, le remplacement et l'effacement. Une ligne invérifiable refuse la classe. La note dans Culling reste alors locale. Aucun sidecar n'est créé.

## Opérations

- **Attribution** : écrire 1, 2, 3, 4 ou 5.
- **Remplacement** : remplacer cette valeur par une autre de 1 à 5.
- **Effacement** : retirer l'étoile. La valeur écrite est l'absence d'étoile. Elle n'est pas un rejet, ni 0, ni −1.

L'absence d'intention de notation n'est pas un effacement. Un groupe n'est pas une de ces opérations.

## Deux lectures

Après chaque opération, la note est relue par le lecteur déjà livré de l'application et par ExifTool 13.36, déjà installé, sans mise à jour. Les deux lectures concordent, ou la classe est refusée.

Les champs Microsoft et ACDSee ne sont pas créés s'ils sont absents. S'ils sont déjà là et concordants, ils suivent la note. S'ils divergent, la classe, ou ce fichier, est refusée. Cette règle ne s'applique que si le reste du contrat passe.

## Ce qui doit rester

La comparaison porte sur le conteneur, avant et après l'écriture.

| Élément | Comparaison exigée | Insuffisant |
| --- | --- | --- |
| Image primaire compressée | Octets identiques | Pixels décodés identiques, vignette, bitmap d'analyse |
| Images auxiliaires compressées | Octets identiques, chacune, y compris une carte de gain | « Aucune carte demandée », dictionnaire sans le contenu |
| HDR | Les octets de la carte ou de l'image HDR identiques, si la classe en a | Une conversion SDR qui produit des indicateurs |
| Profondeur | La profondeur annoncée par le conteneur, avant et après | Un décodage qui rapporte 8, 10 ou 16 bits |
| Orientation | La valeur du conteneur | Une image décodée déjà tournée |
| Couleur | Le profil ou l'espace porté par le conteneur | Un bitmap converti pour l'affichage |
| Relations entre images | Nombre, index, rôle de chaque image, image principale | « Il y a plusieurs images » sans rôle |
| Mots-clés et personnes | Les structures présentes, hors la note | Un mot-clé plat relu pendant que les régions manquent |
| Autres métadonnées | Tout champ qui n'est pas la note | Le seul fait que la note, elle, se relit |

L'écriture qui obtient ce résultat ne décode pas l'image vers le SDR et ne la réencode pas.

## Classes

Le contrat est appliqué à part.

- **HEIC simple** : une image, 8 bits, aucun auxiliaire relevé. Non prise en charge tant que ses octets compressés n'ont pas été comparés. L'essai 019 ne suffit pas : le fichier a changé de taille.
- **HDR ou carte de gain** : non prise en charge. Si le contenu compressé de la carte ne peut pas être extrait, la classe est refusée.
- **Au-delà de 8 bits** : non prise en charge. La profondeur du conteneur doit être la même, pas seulement un bitmap.
- **Plusieurs images ou HEIF** : non prise en charge. Chaque image a un rôle nommé et des octets compressés comparés.

Une classe que l'encodeur ne fabrique pas reste refusée. Une copie d'appareil ne fait pas passer une classe que le fichier fabriqué n'a pas faite passer.

## Arrêts

1. Compte rendu des fichiers fabriqués. L'application, la constitution et les droits sont encore ceux d'avant.
2. Compte rendu des copies temporaires désignées, pour les seules classes acceptées au premier arrêt. Ces copies sont supprimées ensuite. Les originaux ne sont pas les fichiers de l'essai.
3. L'intégration n'est pas dans ce contrat. La file de la 022, son autorisation mémorisée, sa sauvegarde, sa reprise et sa restauration attendent une slice ultérieure, et seulement pour une classe dont les deux comptes rendus sont acceptés.
