# Contrat : portée, éligibilité, classement et coupe

Applique [04](../../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) §§ 2 et 7 et [039 publication](../../039-couples-dng-jpeg/contracts/publication.md).

## Portée : filtrer d’abord

Le résultat de la recherche est calculé en quatre temps, dans cet ordre, dans `recomputeDisplayedPhotos()` :

1. **Vue** : bibliothèque, collection, personne, période, note ou règle (code existant, inchangé).
2. **Filtres** : décision, étoiles, mot-clé, nom, format, par ET entre catégories (code existant, inchangé).
3. **Entrées présentées** : `BrowsePublication.entries(orderedPhotos:pairs:)` (code existant, inchangé), en ordre de chemin croissant (le sens de tri enregistré n’intervient pas dans le classement).
4. **Classement** : seules les entrées éligibles reçoivent un rang.

Un fichier exclu aux temps 1 ou 2 n’est **jamais** réintroduit. Un fichier qui n’est pas une entrée (DNG d’un couple regroupé) n’a pas de ligne.

## Éligibilité d’une entrée

Une entrée est **éligible** si, pour `entry.identity` :

| Condition | Raison de non-éligibilité |
|---|---|
| la photo existe dans le catalogue courant, `state = present` | `missingPhoto` |
| sa bibliothèque est dans `visibleLibraryIDs` | `hiddenLibrary` |
| une ligne du corpus existe pour cet `assetID` | `notIndexed` (aucune ligne), ou `pending`/`inProgress`/`failed`/`unsupported` selon l’état connu |
| `binding.matches(photo:)` (bibliothèque, chemin relatif NFC, taille, date) | `stale` (« à réanalyser ») |
| la ligne appartient à l’espace actif | `otherSpace` |

C’est exactement la décision de `SemanticIndex.servedEmbeddingRecord` de la 041. Un test d’**équivalence** compare les deux sur un jeu mixte (valide, périmé par taille, périmé par date, autre bibliothèque, bibliothèque masquée, autre espace, `pending`, `failed`, `unsupported`, photo absente, vecteur invalide) : même décision pour chaque photo.

L’état « indisponible » d’une photo (fichier momentanément inaccessible) **n’est pas** une raison de non-éligibilité : si empreinte et espace concordent, l’entrée est classée et son état reste visible.

## Score, ordre, coupe

- Score : produit scalaire entre le vecteur de requête (norme 1) et le vecteur de l’entrée (norme 1, FP16 converti en `Float`). Jamais publié.
- Ordre : score décroissant ; à égalité de score `Float`, chemin croissant selon `LibraryPathOrder.comesBefore` ; puis identité croissante. L’ordre est donc total et déterministe.
- Coupe : les `SearchCut.limit = 200` premières entrées, ou toutes s’il y en a moins. Aucun fichier écarté par un filtre, par la péremption ou par l’absence de vecteur n’est ramené pour « compléter ».

## Les cinq situations de couple

| Situation | Classement | Comptage | Provenance |
|---|---|---|---|
| **Couple regroupé**, JPEG avec vecteur servi, les deux membres dans le résultat | Une entrée, score du JPEG | Une place sur 200 ; E +1 ; le DNG n’est pas une entrée | « calculée sur le JPEG » |
| **Couple affiché séparément** | Deux entrées présentées ; seule l’entrée JPEG est éligible ; l’entrée DNG n’est pas classée et ne copie pas le score | JPEG compte E +1 ; DNG est `coupleMemberWithoutOwnVector` | JPEG seul |
| **Filtre qui ne garde que le DNG** | Le JPEG est hors du résultat ; l’entrée seule du DNG n’a pas de vecteur propre : non classée | `coupleMemberWithoutOwnVector` | aucune |
| **JPEG indisponible, empreinte concordante** | L’entrée est classée ; l’état indisponible reste visible ; le DNG n’est pas analysé à sa place | JPEG compte comme analysé | « calculée sur le JPEG » |
| **JPEG non analysé** | Aucun score ; le DNG du couple n’en reçoit pas un | Les deux sont « sans vecteur servi » (JPEG : sa raison ; DNG : `coveredByJPEG`) | aucune |

Un DNG seul, hors couple, est une entrée sans vecteur dans cette slice (`unsupported`, contrat de la 041) : non classé, compté `unsupported`.

## Comptages (CoverageReport)

- `T` = nombre d’entrées présentées au temps 3.
- `E` = nombre d’entrées éligibles ; `k = min(E, 200)`.
- Invariant : `E + Σ non éligibles = T`. Un DNG masqué dans un couple regroupé n’est pas dans `T`.
- Le compteur existant « n photos sur N » / « n prises de vue · m fichiers » reste valable pour la vue ; l’en-tête du résultat ajoute la ligne de couverture ([interface.md](interface.md)).

## Corpus et fraîcheur

- Le corpus est construit pour la bibliothèque affichée et l’espace actif ; il lit uniquement `ai_embedding` (`state = valid`) et ses métadonnées de liaison.
- Avant chaque requête, le jeton d’invalidation est relu ; s’il a changé, le corpus est reconstruit **avant** le balayage lors d’une nouvelle requête ou d’un « Actualiser ». Un changement de jeton pendant l’affichage d’un résultat ne modifie pas ce résultat ; il alimente seulement la mention « Actualiser » (compte des vecteurs valides ajoutés).
- Plafond : `rows ≤ 130 000`. Dépassement → `tooLarge`, aucune matrice construite, message dédié.
- Le contrôle d’empreinte de l’éligibilité se fait au moment de la publication contre `photos` courant : une photo remplacée entre le début du balayage et la publication est écartée à la publication (génération identique ou non).

## Changement de vue ou de filtre

La session conserve `ContentQuery.vector`. Chaque recomputation de la grille (changement de vue, de filtre, actualisation du catalogue, décision qui change un filtre) rejoue les temps 3 et 4 avec le **même** vecteur. Aucune requête d’encodage n’est faite. La recomputation est synchrone si elle ne demande pas de reconstruire le corpus et coûte au plus un balayage (budget NFR-001) ; sinon elle est asynchrone avec publication gardée par génération.

## Sélection

La sélection suit `publishedSelection` : conservée si l’entrée est encore dans le résultat classé, vidée sinon, jamais remplacée. ⌘A cible l’union des fichiers des entrées du résultat classé ([039 publication](../../039-couples-dng-jpeg/contracts/publication.md)).

## Tri

Pendant une recherche active, `sortOrder` de session ∈ {`proximity`, `pathAscending`, `pathDescending`}. À l’ouverture : `proximity`. L’entrée « Proximité » **n’écrit pas** `librarySortDirection`. Quand la recherche s’arrête, `sortOrder` disparaît et le sens enregistré s’applique. Choisir « Croissant » ou « Décroissant » **ne change pas l’ensemble** des 200 entrées : seulement leur rangement.
