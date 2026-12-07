# Contrat : regroupement

Une relation, deux photos. Rien n’est déplacé.

## Candidat

Tous les points suivants sont vrais :

1. Même bibliothèque.
2. Même `Couple.folderKey`.
3. Même `Couple.stemKey` (NFC, casse ignorée).
4. Exactement une photo JPEG (`jpg` ou `jpeg`) et exactement une photo DNG.
5. `CaptureFacts` ne contredit pas ([data-model.md](../data-model.md)).

Sinon, pas de couple actif. Un DNG seul et un JPEG seul restent des photos.

## Ce qui ne crée pas un couple

| Cas | Résultat |
|---|---|
| Même nom, dossiers différents | deux photos |
| `.jpg` et `.jpeg` avec un seul DNG | trois photos, pas de couple |
| Deux DNG et un JPEG | pas de couple |
| Instants connus écartés de plus de `CaptureFacts.tolerance` | pas de couple |
| `CaptureFacts.serial` des deux côtés, valeurs différentes | pas de couple |
| `CaptureFacts.uniqueID` des deux côtés, valeurs différentes | pas de couple |
| Même heure seule, noms ou dossiers différents | pas de couple |
| Heure de modification identique | ignorée |
| Champ absent d’un seul côté | pas une contradiction |

## Effets interdits au moment du lien

- Copier une note, une décision, un mot-clé ou une collection.
- Écrire un fichier, créer un sidecar, renommer ou supprimer.
- Modifier `Couple.separated` s’il valait déjà `1` : l’arrivée du second fichier ne réunit pas un couple que la personne a séparé.

## Sidecar

`nom.ext.xmp` suit le fichier dont le nom complet correspond.

`nom.xmp` : s’il y a exactement le JPEG et le DNG de ce couple, il reste retenu par le JPEG et n’est pas une source du DNG. Dans tout autre cas de plusieurs photos de même nom, il reste ambigu, comme aujourd’hui.

## Séparation

« Afficher séparément » met `Couple.separated` à 1. « Revenir au regroupement » le remet à 0 seulement si le candidat est encore éligible. Les deux commandes n’écrivent rien dans le dossier.
