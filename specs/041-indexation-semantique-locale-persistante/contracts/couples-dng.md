# Contrat : Couples DNG+JPEG (alignement slice 039)

## Unité d’indexation

| Situation catalogue | Asset encodé | Vecteur sur DNG ? |
|---|---|---|
| Couple groupé (`separated = 0`), JPEG présent | `Couple.jpegAssetId` | **Non** pour l’entrée groupée |
| Couple séparé | Chaque membre éligible séparément | Oui si DNG publié seul |
| JPEG seul | JPEG id | Non |
| DNG seul (pas de couple actif) | DNG id si format encodable | Oui |

## Propriété du vecteur

- Le vecteur est rattaché à l’**`asset_id` du fichier réellement encodé** (souvent le JPEG), pas à une « entrée groupée » abstraite.
- **Regrouper ou séparer** un couple (`cull_capture_pair.separated`) est un choix de **présentation** (slice 039) : il ne transforme pas un vecteur JPEG en analyse du DNG et **ne rend pas périmé** un vecteur JPEG dont le fichier et l’empreinte sont inchangés.
- Changer de membre **consulté** dans l’inspecteur n’invalide pas l’autre membre.

## Interdictions

- Ne pas encoder le DNG en lisant le JPEG pour le contenu raw.
- Ne pas copier le vecteur JPEG vers le DNG.
- Ne pas créer deux vecteurs pour la même entrée virtuelle groupée.
- Ne pas prétendre qu’un vecteur stocké sous l’`asset_id` JPEG décrit le contenu du DNG.

## Parcours / file d’indexation

- La file est dérivée des photos **à indexer** après application des mêmes règles de visibilité que la découverte (photos présentes, bibliothèque active).
- Pour un couple groupé : **exclure** `dngAssetId` de la file ; **inclure** `jpegAssetId` si JPEG présent et état `present`.

## Illisible / indisponible

- JPEG illisible, couple groupé : pas de vecteur valide pour l’entrée ; DNG non utilisé comme substitut d’image.
- DNG illisible seul : `failed` ou `unsupported` selon cause ; pas d’impact sur JPEG jumelé s’ils sont séparés.

## Filtres futurs (hors slice)

- La recherche contenu utilisera les mêmes identifiants que la grille ; ce contrat garantit qu’un couple groupé n’a qu’un vecteur aligné sur le JPEG de parcours.