# Quickstart : contrôle manuel de 074

Sur des **copies** seulement. Aucune photo de la librairie n'est ouverte en écriture ; la slice ne fait que lire.

## Préparation

1. Copier dans un dossier jetable (par exemple `~/Desktop/culling-074/`) une dizaine de photos qui ont un `.xmp` voisin, **avec leurs `.xmp`**. Le dossier `2025/04/` de la librairie en contient 59 (mots-clés « Monochrome », « Mur », « Plante »…).
2. Ajouter dans ce dossier un JPEG sans `.xmp`, pour comparer.
3. Lancer l'application isolée : `./Scripts/run-app.sh --isolated`.

## Les 5 étapes

1. **Image seule** : ajouter le dossier jetable comme bibliothèque. Une photo dont les mots-clés ne venaient que du `.xmp` affiche « Aucun mot-clé » (ou les seuls mots-clés de l'image). Aucune provenance « sidecar » n'apparaît.
2. **Pas d'avertissement** : aucune photo ne dit qu'un `.xmp` est illisible, ambigu ou écarté. La liste des mots-clés et le filtre ne proposent aucun mot-clé venu d'un `.xmp`.
3. **Un `.xmp` changé ne fait rien** : modifier un `.xmp` de la copie (ou le supprimer), puis « Actualiser ». Rien ne change pour la photo.
4. **Personnes** : la section « Personnes » ne montre que des noms écrits dans les images.
5. **`.xmp` intacts** : les `.xmp` de la copie ont la même taille et la même date qu'avant (Finder, « Lire les informations »).

## Hors contrôle (couvert par les tests)

La relecture unique d'une photo lue avant 074 avec un `.xmp` (`NoSidecarReadTests`, `KeywordCatalogTests.testAPhotoStillAttachedToAnXMPIsReadOnce`). Sur le catalogue de l'application principale, elle se produira à la prochaine lecture de la librairie : les 67 photos concernées perdront leurs mots-clés venus d'un `.xmp`, les photos elles-mêmes ne sont pas touchées.
