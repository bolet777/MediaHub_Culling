# Modèle de données : Rechercher des photos semblables

**Aucune table nouvelle, aucune migration, aucune préférence.** La fonction lit le catalogue et le fichier `ai_` existants. Tous les types ci-dessous sont éphémères et disparaissent à la fin de la session ou au changement de bibliothèque.

## SimilarPhotoReference

Référence immuable capturée depuis la vignette cliquée.

| Champ | Règle |
|---|---|
| `entryIdentity` | Identité de l’`BrowseEntry` cliquée ; JPEG pour un couple groupé. |
| `analyzedAssetID` | Identité du fichier dont le vecteur sert ; égale `entryIdentity` en V1. |
| `libraryID` | Bibliothèque active au déclenchement. |
| `displayFileName` | Nom figé pour la pastille ; jamais utilisé comme identité. |
| `vectorSpaceID` | Doit égaler l’espace mSigLIP actif pendant toute la session. |
| `sourceBinding` | Bibliothèque, chemin, taille et date du vecteur servi au déclenchement. |
| `vector` | Nombres finis, dimension de l’espace actif, issus du vecteur FP16 servi puis décodé ; jamais exposés à l’interface. |
| `provenance` | `own` ou `jpegOfCouple`. |

Validation initiale : `servedEmbeddingRecord` existe, son espace est actif, son vecteur est valide et sa liaison concorde avec la photo courante. Sinon la session passe à `referenceNeedsAnalysis`.

Validation avant publication : même bibliothèque, même espace actif et même liaison servie. Une réanalyse qui remplacerait le vecteur ne remplace jamais silencieusement le vecteur figé.

## SimilarPhotoSearchSession

| Champ | Règle |
|---|---|
| `reference` | `SimilarPhotoReference` immuable. |
| `generation` | Entier strictement croissant ; seule la génération courante peut publier. |
| `sessionSort` | `proximity` au démarrage ; éventuellement ordre de chemin existant si le menu de tri le permet. Ne modifie jamais la préférence de bibliothèque. |
| `state` | État observable ci-dessous. |
| `workScope` | Travail annulable de construction/lecture du corpus et de classement. |

La vue et les filtres ne sont pas copiés dans la référence : chaque recomputation produit un nouveau `SimilarPhotoCandidateSnapshot` avec la même référence.

## SimilarPhotoCandidateSnapshot

Instantané d’une recomputation.

| Champ | Règle |
|---|---|
| `libraryID` | Égale celle de la référence et de la bibliothèque affichée. |
| `generation` | Génération qui a demandé ce snapshot. |
| `entries` | Entrées publiables après vue, filtres et regroupement, **sans** l’entrée de référence si elle y figurait. |
| `photosByID` | Photos courantes nécessaires à la validation des liaisons. |
| `pairs` | Relations JPEG+DNG courantes utilisées par les règles existantes. |
| `serveContext` | Catalogue, bibliothèques visibles et espace actif au moment du classement. |

La recherche texte ne fait jamais partie de ce snapshot : elle est terminée avant sa construction.

## SimilarPhotoRankedEntry

Le calcul réutilise `RankedEntry`.

| Champ existant | Règle 059 |
|---|---|
| `entryIdentity` | Candidate, jamais l’identité de référence. |
| `analyzedFileID` | Fichier dont le vecteur a servi. |
| `rank` | Entier continu de 1 à `min(30, eligible)`. |
| `provenance` | `own` ou `jpegOfCouple`. |
| `score` | Interne au calcul ; jamais rendu ni journalisé comme donnée utilisateur. |

Ordre : produit scalaire décroissant ; égalités départagées par l’ordre stable existant de `ExactScan`.

## SimilarPhotoCoverage

Réutilise `CoverageReport`, avec un univers de candidates qui a déjà retiré la référence.

| Champ | Règle |
|---|---|
| `entriesInView` | Nombre d’entrées candidates après vue/filtres/regroupement et retrait de la référence. |
| `eligible` | Candidates ayant un vecteur servi dans l’espace actif. |
| `shown` | `min(eligible, 30)`. |
| `ineligible` | Raisons existantes : non analysée, en cours, échec, non prise en charge, périmée, autre espace, masquée, absente, DNG sans vecteur propre. |

Invariant : `eligible + somme(ineligible) = entriesInView`.

La couverture est partielle lorsque `eligible < entriesInView`. Aucun pourcentage de similarité n’en est déduit.

## SimilarPhotoSearchState

| État | Données | Présentation |
|---|---|---|
| `inactive` | aucune | aucune pastille |
| `resolvingReference` | identité et nom demandés, génération | progression brève, galerie précédente conservée |
| `searching` | référence valide, génération | pastille et indication de classement |
| `result` | référence, couverture, jusqu’à 30 rangs | galerie classée ; mention partielle si nécessaire |
| `referenceNeedsAnalysis` | identité, nom, raison structurée | message et action « ouvrir l’analyse » ; aucune analyse lancée |
| `noComparableCandidate` | référence et couverture à zéro éligible | message explicite, pas de galerie vide silencieuse |
| `failed` | code d’échec structuré | message localisé ; jamais une trace brute |

```mermaid
stateDiagram-v2
    [*] --> Inactive
    Inactive --> ResolvingReference: commande sur une vignette
    ResolvingReference --> Searching: vecteur servi
    ResolvingReference --> ReferenceNeedsAnalysis: vecteur absent ou non servi
    Searching --> Result: au moins une candidate éligible
    Searching --> NoComparableCandidate: zéro candidate éligible
    Searching --> Failed: erreur
    Result --> Searching: vue ou filtre change, même référence
    NoComparableCandidate --> Searching: vue ou filtre change, même référence
    Result --> ResolvingReference: nouvelle commande, nouvelle référence
    ReferenceNeedsAnalysis --> Inactive: fermeture ou ouverture du panneau d’analyse
    Result --> Inactive: pastille retirée, recherche texte, changement de bibliothèque
    Searching --> Inactive: annulation ou changement de bibliothèque
```

Toute transition vers `inactive` incrémente/invalide la génération et annule le travail. Une fin tardive d’une ancienne génération n’a aucune transition autorisée.

## Exclusion mutuelle des modes

| Mode demandé | État précédent | Transition |
|---|---|---|
| Recherche par photo | recherche texte active | terminer le texte, restaurer le snapshot de vue filtrée, puis résoudre la référence cliquée |
| Recherche texte | recherche photo active | invalider la session photo, retirer sa pastille, puis encoder le texte |
| Tout effacer | l’un ou l’autre actif | terminer la session active et effacer les autres filtres selon le comportement existant |
| Retrait de la pastille photo | photo active | terminer la session photo seulement ; conserver vue et autres filtres |

Les contrôleurs peuvent être deux objets techniques, mais le modèle observable ne permet jamais deux sessions de proximité actives.
